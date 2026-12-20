import AppKit

/// One app, two roles. The watchdog starts WinShell.app as the desktop shell
/// (WINSHELL_ROLE=shell). Opened any other way — Finder, Launchpad, Spotlight — it is the
/// WinShell app: a control center to install, turn on/off and configure everything.
enum AppRole {
    static let isShell = ProcessInfo.processInfo.environment["WINSHELL_ROLE"] == "shell"
    /// First shell start since sign-in (or since WinShell was turned on).
    static let isFirstLaunch = ProcessInfo.processInfo.environment["WINSHELL_LAUNCH"] == "1"
}

/// Talks to the bundled `winshell` CLI, the single place that changes system settings
/// (backups, transaction log, recovery all live there).
enum WinShellCtl {
    static var bundledCLI: URL { ResourcePaths.support.appendingPathComponent("scripts/winshell") }
    static var isEnabled: Bool { FileManager.default.fileExists(atPath: Paths.state.appendingPathComponent("enabled").path) }
    static var heartbeatAge: TimeInterval? {
        guard let d = (try? FileManager.default.attributesOfItem(atPath: Paths.heartbeat.path))?[.modificationDate] as? Date else { return nil }
        return Date().timeIntervalSince(d)
    }
    static var shellRunning: Bool { isEnabled && (heartbeatAge ?? 99) < 12 }
    static var busy = false

    /// Runs `winshell <args>` in the background; output goes to the transaction log as well.
    static func run(_ args: [String], done: ((Int32, String) -> Void)? = nil) {
        busy = true
        DispatchQueue.global().async {
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/bash")
            p.arguments = [bundledCLI.path] + args
            let pipe = Pipe(); p.standardOutput = pipe; p.standardError = pipe
            var out = ""
            if (try? p.run()) != nil {
                out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                p.waitUntilExit()
            }
            let code = p.isRunning ? -1 : p.terminationStatus
            DispatchQueue.main.async { busy = false; done?(code, out) }
        }
    }
    /// Applies the "what to hide" options right away when WinShell is on.
    static func applyOptions() { if isEnabled { run(["apply"]) } }

    /// Turn WinShell on from the app: enable, wait for the shell's health check, then hand
    /// this window over to the shell (the same page opens there) and quit.
    static var pendingCommand: URL { Paths.state.appendingPathComponent("pending-command") }
    static func turnOn(_ done: @escaping (String?) -> Void) {
        // The new shell opens this page once it is ready (a notification could arrive too early).
        try? FileManager.default.createDirectory(at: Paths.state, withIntermediateDirectories: true)
        if !AppRole.isShell { try? "manager:winshell".write(to: pendingCommand, atomically: true, encoding: .utf8) }
        run(["enable"]) { code, out in
            guard code == 0 else { done(out.split(separator: "\n").last.map(String.init) ?? "WinShell could not be turned on"); return }
            var tries = 0
            Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { t in
                tries += 1
                if shellRunning {
                    t.invalidate(); done(nil)
                    if !AppRole.isShell { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NSApp.terminate(nil) } }
                } else if tries > 50 { t.invalidate(); done("WinShell did not start; see Recovery > Logs") }
            }
        }
    }
    /// Turn WinShell off. From the shell this ends the shell itself, so the restore runs in a
    /// detached shell that then reopens this app (now on the standard macOS desktop).
    static func turnOff() {
        let app = Bundle.main.bundlePath
        let cmd = "bash \"\(bundledCLI.path)\" disable; sleep 1; env -u WINSHELL_ROLE -u WINSHELL_LAUNCH open -a \"\(app)\""
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/bash"); p.arguments = ["-c", cmd]
        try? p.run()
    }
    static func post(_ cmd: String) {
        DistributedNotificationCenter.default().postNotificationName(Notification.Name("com.winshell.command"), object: cmd, userInfo: nil, deliverImmediately: true)
    }
}

/// macOS wallpaper = WinShell wallpaper, so the moments before the shell appears after sign-in
/// (and the login screen) look like the WinShell desktop. Only done while the CLI's backup of
/// the macOS wallpaper store exists, so turning WinShell off always restores the original.
enum MacWallpaper {
    static var backedUp: Bool { FileManager.default.fileExists(atPath: Paths.state.appendingPathComponent("backups/wallpaper-Index.plist").path) }
    static func sync() {
        guard AppRole.isShell, WinPrefs.bool("matchWallpaper"), backedUp, let url = WindowsAssets.currentWallpaper() else { return }
        for s in NSScreen.screens where NSWorkspace.shared.desktopImageURL(for: s)?.standardizedFileURL != url.standardizedFileURL {
            try? NSWorkspace.shared.setDesktopImageURL(url, for: s, options: [.imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue, .allowClipping: true])
        }
    }
}

/// The app role (not the shell).
final class ManagerDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ note: Notification) {
        if WinShellCtl.shellRunning {
            // The shell is up: show the control center inside it instead of a second process.
            WinShellCtl.post("manager:winshell")
            NSApp.terminate(nil); return
        }
        NSApp.setActivationPolicy(.regular)
        if WindowsAssets.available { WindowsAssets.registerFonts() }
        buildMenu()
        SettingsManager.shared.open("winshell")
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsManager.shared.open(SettingsManager.shared.controller?.page ?? "winshell"); return false
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let m = NSMenu()
        m.addItem(ClosureItem("About WinShell") { SettingsManager.shared.open("ws-about") })
        m.addItem(.separator())
        m.addItem(withTitle: "Hide WinShell", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        m.addItem(withTitle: "Quit WinShell", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = m
        NSApp.mainMenu = main
        ShellMenu.install()
        let w = NSMenuItem(); let wm = NSMenu(title: "Window"); w.submenu = wm; main.addItem(w)
        wm.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        wm.addItem(withTitle: "Minimize", action: #selector(NSWindow.miniaturize(_:)), keyEquivalent: "m")
    }
}

// MARK: - Pages

extension SettingsPages {
    static let managerCategories: [Category] = [
        .init(id: "winshell", title: "WinShell"), .init(id: "ws-startup", title: "Startup & desktop"),
        .init(id: "ws-taskbar", title: "Taskbar & Start"), .init(id: "ws-look", title: "Appearance"),
        .init(id: "ws-apps", title: "Apps & icons"), .init(id: "ws-resources", title: "Windows resources"),
        .init(id: "ws-recovery", title: "Recovery"), .init(id: "ws-about", title: "About"),
    ]
    static func navIcon(_ id: String) -> NSImage? {
        if id == "winshell" { return NSApp.applicationIconImage }
        if let i = WindowsAssets.icon("settings/\(id)") { return i }
        let map: [String: (UInt32, String)] = [
            "ws-startup": (0xE7E8, "power"), "ws-taskbar": (0xE7F7, "menubar.dock.rectangle"), "ws-look": (0xE790, "paintpalette"),
            "ws-apps": (0xE71D, "square.grid.2x2"), "ws-resources": (0xE8B7, "externaldrive"), "ws-recovery": (0xE777, "arrow.uturn.backward"),
            "ws-about": (0xE946, "info.circle"),
        ]
        guard let (g, sf) = map[id] else { return nil }
        return WindowsAssets.glyph(g, size: 20, color: Theme.accent)
            ?? NSImage(systemSymbolName: sf, accessibilityDescription: nil)?.withSymbolConfiguration(.init(paletteColors: [Theme.accent]))
    }

    private static func sub(_ id: String) -> String? { AppRole.isShell ? "winshell" : nil }
    /// Toggle for a WinShell option that changes what is hidden; applied immediately while on.
    private static func hideToggle(_ g: UInt32, _ title: String, _ subtitle: String, _ key: String) -> PageElement {
        toggle(g, title, subtitle, WinPrefs.bool(key)) { WinPrefs.set(key, $0); WinShellCtl.applyOptions() }
    }

    static let managerPages: [SettingsPage] = [
        SettingsPage(id: "winshell", title: "WinShell", parent: nil, keywords: "enable disable turn on off shell status") { c in
            let on = WinShellCtl.isEnabled
            var out: [PageElement] = [.view(StatusHero(), 120)]
            let sw = ToggleSwitch(on) { [weak c] v in
                guard let c else { return }
                if v {
                    StatusHero.message = "Turning on…"; c.rerender()
                    WinShellCtl.turnOn { err in StatusHero.message = err; c.rerender() }
                } else {
                    let a = NSAlert(); a.messageText = "Turn off WinShell?"
                    a.informativeText = "The Dock, menu bar, desktop icons and your macOS wallpaper come back exactly as they were."
                    a.addButton(withTitle: "Turn off"); a.addButton(withTitle: "Cancel")
                    if a.runModal() == .alertFirstButtonReturn { WinShellCtl.turnOff() } else { c.rerender() }
                }
            }
            if on && !AX.trusted { out.append(SettingsPages.windowControlCard(c)) }
            out.append(.card(SettingsCard(icon: NSApp.applicationIconImage, title: "WinShell desktop",
                                          subtitle: "Use the Windows 11 desktop instead of the Dock and menu bar. Starts by itself every time you sign in.", trailing: sw)))
            if !WindowsAssets.available {
                out.append(.card(SettingsCard(glyph: 0xE7BA, title: "Windows resources are not imported",
                                              subtitle: "Import them from your Windows 11 installation media for the original icons, fonts, wallpapers and sounds",
                                              chevron: 0xE76C) { [weak c] in c?.navigate("ws-resources") }))
            }
            out.append(.header("Settings"))
            for cat in managerCategories.dropFirst() {
                out.append(.card(SettingsCard(icon: navIcon(cat.id), title: cat.title, subtitle: page(cat.id)?.keywords.capitalizedFirst, chevron: 0xE76C) { [weak c] in c?.navigate(cat.id) }))
            }
            return out
        },
        SettingsPage(id: "ws-startup", title: "Startup & desktop", parent: sub("ws-startup"), keywords: "Dock, menu bar, desktop icons, wallpaper, sign-in, window control, permissions") { c in
            [.header("While WinShell is on"),
             hideToggle(0xE7F7, "Hide the Dock", "The taskbar replaces it", "hideDock"),
             hideToggle(0xE700, "Hide the menu bar", "App menus open from the window (Alt / right-click title bar)", "hideMenuBar"),
             hideToggle(0xE8FC, "Hide macOS desktop icons", "WinShell shows its own desktop", "hideDesktopIcons"),
             hideToggle(0xEB9F, "Use the WinShell wallpaper for macOS too",
                        "Nothing of macOS shows while WinShell starts after you sign in. Your macOS wallpaper is backed up and restored when WinShell is turned off.", "matchWallpaper"),
             .header("Optional permissions"),
             SettingsPages.windowControlCard(c),
             .header("Sign-in"),
             toggle(0xE767, "Play the Windows logon sound when you sign in", nil, WinPrefs.bool("logonSound")) { WinPrefs.set("logonSound", $0) },
             info(0xE7E8, "Start automatically", "Every sign-in while WinShell is on"),
             info(0xE72E, "Sign-in screen", "macOS login window (not replaced)")]
        },
        SettingsPage(id: "ws-taskbar", title: "Taskbar & Start", parent: sub("ws-taskbar"), keywords: "Alignment, search, Task View, pins, recent items") { c in
            [.header("Taskbar"),
             combo(0xE7F7, "Taskbar alignment", nil, ["Center", "Left"], WinPrefs.taskbarLeft ? 1 : 0) { WinPrefs.taskbarLeft = $0 == 1 },
             combo(0xE721, "Search", nil, ["Search box", "Hide"], WinPrefs.taskbarSearch ? 0 : 1) { WinPrefs.taskbarSearch = $0 == 0 },
             toggle(0xE7C4, "Task view", nil, WinPrefs.taskbarTaskView) { WinPrefs.taskbarTaskView = $0 },
             button(0xE718, "Pinned apps", "Restore the default taskbar pins", "Reset") {
                UserDefaults.standard.removeObject(forKey: "taskbarPinned"); WinPrefs.changed(); c.rerender()
             },
             .header("Start"),
             toggle(0xE81C, "Show recently opened items in Start", nil, WinPrefs.startRecent) { WinPrefs.startRecent = $0 }]
        },
        SettingsPage(id: "ws-look", title: "Appearance", parent: sub("ws-look"), keywords: "Light or dark mode, accent color, wallpaper, icons") { c in
            [combo(0xE790, "Mode", "Light or dark, for WinShell and your apps", ["Light", "Dark"], Theme.isDark ? 1 : 0) { Appearance.setDark($0 == 1) },
             nav(c, 0xE790, "Accent color", "Taskbar highlights, toggles, selection", "colors"),
             nav(c, 0xEB9F, "Background", "Original Windows wallpapers or your own photo", "background"),
             toggle(0xE71D, "Windows icons for apps", "Apps with a Windows counterpart show the Windows icon", IconTheme.enabled) {
                WinPrefs.set("windowsIcons", $0); IconTheme.clearCache(); WinPrefs.changed()
             }]
        },
        SettingsPage(id: "ws-apps", title: "Apps & icons", parent: sub("ws-apps"), keywords: "File Explorer, Settings, Finder replacement") { _ in
            [toggle(0xEC50, "Use File Explorer instead of Finder", "Folders, the taskbar and Start open File Explorer", WinPrefs.bool("replaceFinder")) { WinPrefs.set("replaceFinder", $0); WinPrefs.changed() },
             toggle(0xE713, "Use Settings instead of System Settings", "The taskbar, Start, Search and Quick Settings open Windows Settings", WinPrefs.bool("replaceSettings")) { WinPrefs.set("replaceSettings", $0); WinPrefs.changed() }]
        },
        SettingsPage(id: "ws-resources", title: "Windows resources", parent: sub("ws-resources"), keywords: "Import icons, fonts, wallpapers, sounds from Windows media") { c in
            var out: [PageElement] = []
            let m = WinResources.manifest
            if WindowsAssets.available {
                out += [info(0xE7F8, "Source", m["source"] ?? "—"), info(0xE946, "Windows edition", [m["edition"], m["build"]].compactMap { $0 }.joined(separator: " · "))]
            } else {
                out.append(info(0xE7BA, "Status", "Not imported — WinShell uses built-in fallbacks"))
            }
            if let status = WinResources.status { out.append(info(0xE895, "Import", status)) }
            if !WindowsAssets.available && WinResources.toolsMissing {
                out.append(button(0xE756, "Import tools are missing", "Install them once with Homebrew: brew install wimlib python", "Copy command") {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString("brew install wimlib python", forType: .string)
                })
            }
            out.append(button(0xE896, WindowsAssets.available ? "Import again" : "Import from Windows 11 media",
                              "Choose a Windows 11 ISO, install USB, or install.wim / install.esd. Files stay on this Mac.", "Choose…", accent: !WindowsAssets.available) {
                WinResources.chooseAndImport { c.rerender() }
            })
            out.append(button(0xE8B7, "Resource folder", WindowsAssets.root.path, "Open") { NSWorkspace.shared.open(WindowsAssets.root.deletingLastPathComponent()) })
            return out
        },
        SettingsPage(id: "ws-recovery", title: "Recovery", parent: sub("ws-recovery"), keywords: "Restore macOS, emergency shortcut, logs, uninstall") { _ in
            [button(0xE777, "Restore the standard macOS desktop", "Turns WinShell off and restores everything it changed", "Restore now", accent: true) {
                if AppRole.isShell { Session.emergencyRestore(reason: "app") } else { WinShellCtl.run(["disable"]) { _, _ in SettingsManager.shared.controller?.rerender() } }
             },
             info(0xE765, "Emergency shortcut", "Ctrl + Option + Cmd + Esc"),
             info(0xE9D9, "Crash protection", "macOS is restored after 3 failed starts"),
             info(0xE8B7, "Standalone recovery script", "bash ~/Library/Application\\ Support/WinShell/emergency-restore.sh"),
             button(0xE9F9, "Logs", "Transaction log, watchdog log, shell log", "Open folder") { NSWorkspace.shared.open(Paths.state) },
             .header("Remove"),
             button(0xE74D, "Uninstall WinShell", "Restores macOS, then removes the app, its settings and the imported Windows resources", "Uninstall") {
                let a = NSAlert(); a.messageText = "Uninstall WinShell?"; a.alertStyle = .warning
                a.informativeText = "macOS is restored first. Then WinShell.app, its runtime files and the imported Windows resources (\(WinResources.sizeText)) are deleted. Logs are kept in ~/Library/Logs/WinShell."
                a.addButton(withTitle: "Uninstall"); a.addButton(withTitle: "Cancel")
                guard a.runModal() == .alertFirstButtonReturn else { return }
                let cmd = "bash \"\(WinShellCtl.bundledCLI.path)\" uninstall"
                let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/bash"); p.arguments = ["-c", cmd]; try? p.run()
                if !AppRole.isShell { p.waitUntilExit(); NSApp.terminate(nil) }
             }]
        },
        SettingsPage(id: "ws-about", title: "About", parent: sub("ws-about"), keywords: "Version, paths, command line") { _ in
            let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
            return [.view(StatusHero(), 120),
                    info(nil, "Version", v),
                    info(nil, "App", Bundle.main.bundlePath),
                    info(nil, "Settings and backups", Paths.state.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")),
                    info(nil, "Command line", "~/Library/Application Support/WinShell/bin/winshell status"),
                    info(nil, "System", "macOS \(ProcessInfo.processInfo.operatingSystemVersionString) · \(SysInfo.cpu)")]
        },
    ]
}

extension SettingsPages {
    /// Accessibility is optional. It is requested only when the user turns this on, after reading
    /// what it is for — never as a surprise system prompt at startup.
    static func windowControlCard(_ c: SettingsWindowController) -> PageElement {
        let on = AX.trusted
        let trailing: NSView = on ? makeLabel("On", 14, color: Fluent.secondary)
            : PushButton("Turn on", accent: false) {
                let a = NSAlert()
                a.messageText = "Turn on window control?"
                a.informativeText = "This lets the taskbar minimize, restore and switch between the separate windows of your apps, like Windows does.\n\nmacOS will ask you to allow WinShell under Privacy & Security > Accessibility. WinShell only moves and switches windows; it does not read what you type or what is on screen. You can turn it off there at any time."
                a.addButton(withTitle: "Continue"); a.addButton(withTitle: "Not now")
                guard a.runModal() == .alertFirstButtonReturn else { return }
                AX.requestTrust()
                openSettings("com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility")
                var n = 0
                Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { t in
                    n += 1; if AX.trusted || n > 120 { t.invalidate(); c.rerender() }
                }
            }
        if let l = trailing as? NSTextField { l.alignment = .right; l.frame.size = NSSize(width: 40, height: 20) }
        return .card(SettingsCard(glyph: 0xE7C4, title: "Window control",
                                  subtitle: on ? "The taskbar can minimize and switch individual app windows"
                                               : "Optional. Lets the taskbar minimize and switch individual app windows",
                                  trailing: trailing))
    }
}

extension String { var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() } }

/// App icon, name and on/off state.
final class StatusHero: NSView {
    static var message: String?
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSApp.applicationIconImage?.draw(in: NSRect(x: 0, y: 8, width: 104, height: 104), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        ("WinShell" as NSString).draw(at: NSPoint(x: 124, y: 26), withAttributes: [.font: Theme.font(28, .semibold), .foregroundColor: Fluent.text])
        let on = WinShellCtl.isEnabled
        let line = StatusHero.message ?? (on ? (WinShellCtl.shellRunning || AppRole.isShell ? "On — the Windows 11 desktop is active" : "On — starting…") : "Off — standard macOS desktop")
        let dot = NSRect(x: 124, y: 74, width: 10, height: 10)
        (on ? Fluent.color(0x6CCB5F) : Fluent.secondary).setFill(); NSBezierPath(ovalIn: dot).fill()
        (line as NSString).draw(at: NSPoint(x: 142, y: 70), withAttributes: [.font: SFont.body, .foregroundColor: Fluent.secondary])
    }
}

/// Windows resources import (the bundled import-windows.sh), run in the background.
enum WinResources {
    static var status: String?
    static var manifest: [String: String] {
        guard let s = try? String(contentsOf: WindowsAssets.root.appendingPathComponent("manifest.txt"), encoding: .utf8) else { return [:] }
        var d: [String: String] = [:]
        for l in s.split(separator: "\n") { let p = l.split(separator: ":", maxSplits: 1); if p.count == 2 { d[p[0].trimmingCharacters(in: .whitespaces).lowercased()] = p[1].trimmingCharacters(in: .whitespaces) } }
        return d
    }
    static var toolsMissing: Bool {
        !["/opt/homebrew/bin/wimlib-imagex", "/usr/local/bin/wimlib-imagex"].contains { FileManager.default.fileExists(atPath: $0) }
    }
    static var sizeText: String {
        let e = FileManager.default.enumerator(at: WindowsAssets.root, includingPropertiesForKeys: [.fileSizeKey])
        var n: Int64 = 0
        while let u = e?.nextObject() as? URL { n += Int64((try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        return ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
    }
    static func chooseAndImport(_ refresh: @escaping () -> Void) {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = true
        p.message = "Choose a Windows 11 ISO, the install USB, or install.wim / install.esd"
        p.directoryURL = URL(fileURLWithPath: "/Volumes")
        guard p.runModal() == .OK, let src = p.url else { return }
        status = "Importing… this takes a few minutes"; refresh()
        let log = Paths.state.appendingPathComponent("import.log")
        let script = ResourcePaths.support.appendingPathComponent("scripts/import-windows.sh").path
        DispatchQueue.global().async {
            try? FileManager.default.createDirectory(at: Paths.state, withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: log.path, contents: nil)
            let output = try? FileHandle(forWritingTo: log)
            defer { try? output?.close() }
            let pr = Process(); pr.executableURL = URL(fileURLWithPath: "/bin/bash"); pr.arguments = [script, src.path]
            pr.standardOutput = output; pr.standardError = output
            var ok = false
            do { try pr.run(); pr.waitUntilExit(); ok = pr.terminationStatus == 0 }
            catch { Log.info("Windows import could not start: \(error)") }
            let last = (try? String(contentsOf: log, encoding: .utf8))?.split(separator: "\n").last.map(String.init) ?? ""
            DispatchQueue.main.async {
                status = ok ? "Done. Restart WinShell to use everything." : "Failed: \(last)"
                if ok, WindowsAssets.available { WindowsAssets.registerFonts() }
                refresh()
            }
        }
    }
}
