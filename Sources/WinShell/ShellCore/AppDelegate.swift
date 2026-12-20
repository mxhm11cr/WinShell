import AppKit
import Carbon

/// Global access to shell singletons.
enum Shell {
    static let startMenu = StartMenuController()
    static let quickSettings = QuickSettingsController()
    static let calendar = CalendarController()
    static func dismissFlyouts(except keep: FlyoutPanel? = nil) {
        for f in [startMenu.flyout, quickSettings.flyout, calendar.flyout] where f !== keep { f.dismiss() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var taskbars: [TaskbarController] = []
    private let heartbeat = Heartbeat()

    func applicationDidFinishLaunching(_ note: Notification) {
        Log.info("WinShell starting pid=\(ProcessInfo.processInfo.processIdentifier) macOS=\(ProcessInfo.processInfo.operatingSystemVersionString) ax=\(AX.trusted)")
        // Health check first: the watchdog restores macOS if this never appears.
        heartbeat.start()
        if WindowsAssets.available { WindowsAssets.registerFonts() }
        // No permission prompt at startup: window control is optional and is turned on by the
        // user in the WinShell app (Startup & desktop > Window control), with an explanation first.

        AppCatalog.shared.scan()
        AppModel.shared.start()
        rebuildTaskbars()
        // If WinShell.app is moved to the Trash or deleted while on, restore macOS right away:
        // the login agent starts this app, so nothing could restore it at the next sign-in.
        let installed = Bundle.main.executablePath ?? ""
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { t in
            if !FileManager.default.fileExists(atPath: installed) {
                t.invalidate(); Log.info("WinShell.app was removed; restoring macOS")
                Session.emergencyRestore(reason: "app removed")
            }
        }
        WiFiScan.startMonitoring(); AudioDevices.startMonitoring(); PowerMonitor.start()
        playLogonSound()
        MacWallpaper.sync()

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.rebuildTaskbars(); MacWallpaper.sync()
        }
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self?.taskbars.forEach { $0.view.refreshTheme() }; self?.desktops.forEach { $0.refresh() } }
        }

        NotificationCenter.default.addObserver(forName: .winShellPrefsChanged, object: nil, queue: .main) { [weak self] _ in
            self?.desktops.forEach { $0.refresh() }
            self?.taskbars.forEach { $0.view.refreshTheme(); $0.view.needsLayout = true }
            MacWallpaper.sync()
        }
        // Automation/test channel: `winshell open start|quicksettings|calendar`.
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.winshell.command"), object: nil, queue: .main) { n in
            guard let screen = NSScreen.main else { return }
            switch n.object as? String {
            case "start": Shell.startMenu.toggle(on: screen)
            case "explorer": ExplorerManager.shared.newWindow()
            case let s? where s.hasPrefix("settings"): SettingsManager.shared.open(s.hasPrefix("settings:") ? String(s.dropFirst(9)) : "home")
            case let s? where s.hasPrefix("manager"): SettingsManager.shared.open(s.hasPrefix("manager:") ? String(s.dropFirst(8)) : "winshell")
            case "settings-close": SettingsManager.shared.controller?.window.close()
            case let s? where s.hasPrefix("explorer:"): ExplorerManager.shared.newWindow(.folder(URL(fileURLWithPath: String(s.dropFirst(9)))))
            case "explorer-close": ExplorerManager.shared.windows.forEach { $0.window.close() }
            case let q? where q.hasPrefix("quicksettings:"):
                if !Shell.quickSettings.flyout.isVisible { Shell.quickSettings.toggle(on: screen, rightEdge: screen.frame.maxX) }
                Shell.quickSettings.openPage(String(q.dropFirst(14)))
            case "quicksettings": Shell.quickSettings.toggle(on: screen, rightEdge: screen.frame.maxX)
            case "calendar": Shell.calendar.toggle(on: screen, rightEdge: screen.frame.maxX)
            case "dismiss": Shell.dismissFlyouts()
            default: break
            }
        }
        // Ctrl+Esc opens Start (the same chord Windows uses).
        HotKeys.shared.register(id: 1, keyCode: kVK_Escape, modifiers: controlKey) {
            guard let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) ?? NSScreen.main else { return }
            Shell.startMenu.toggle(on: screen)
        }
        // Ctrl+Option+Cmd+Esc: emergency restore of the standard macOS desktop.
        HotKeys.shared.register(id: 99, keyCode: kVK_Escape, modifiers: controlKey | optionKey | cmdKey) {
            Session.emergencyRestore(reason: "hotkey")
        }
        if let cmd = try? String(contentsOf: WinShellCtl.pendingCommand, encoding: .utf8) {
            try? FileManager.default.removeItem(at: WinShellCtl.pendingCommand)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { WinShellCtl.post(cmd) }
        }
        Log.info("WinShell ready: \(taskbars.count) taskbar(s), \(AppCatalog.shared.apps.count) apps")
    }

    private var desktops: [DesktopWindow] = []
    private func rebuildTaskbars() {
        taskbars.forEach { $0.close() }
        desktops.forEach { $0.close() }
        desktops = WindowsAssets.available ? NSScreen.screens.map { DesktopWindow(screen: $0) } : []
        taskbars = NSScreen.screens.map { TaskbarController(screen: $0) }
    }

    /// Windows 11 plays its logon sound at every sign-in — the first shell start the watchdog
    /// makes after login (or after WinShell is turned on), never on a relaunch after a crash.
    private func playLogonSound() {
        guard AppRole.isFirstLaunch, WinPrefs.bool("logonSound"),
              let s = WindowsAssets.sound("Windows Logon") ?? WindowsAssets.sound("Windows Startup") else { return }
        s.play()
    }

    /// Opening WinShell.app while the shell runs shows the WinShell app (control center).
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsManager.shared.open("winshell"); return false
    }

    func applicationWillTerminate(_ note: Notification) { Log.info("WinShell terminating") }
}
