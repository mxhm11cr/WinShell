import AppKit

extension Notification.Name {
    static let winShellModelChanged = Notification.Name("WinShellModelChanged")
}

/// One taskbar slot: a pinned app, a running app, or both. Windows are grouped per app
/// (Windows 11 "Combine taskbar buttons: Always").
struct TaskItem {
    let key: String
    let url: URL?
    let name: String
    let icon: NSImage
    let app: NSRunningApplication?
    let pinned: Bool
    var shell: String? = nil // WinShell's own app ("explorer")
    var isRunning: Bool {
        if shell == "explorer" { return ExplorerManager.shared.hasWindows }
        if shell == "settings" { return SettingsManager.shared.hasWindows }
        return app.map { !$0.isTerminated } ?? false
    }
}

final class AppModel {
    static let shared = AppModel()
    private(set) var items: [TaskItem] = []
    private(set) var windowCounts: [pid_t: Int] = [:]
    private let defaults = UserDefaults.standard
    private let pinnedKey = "taskbarPinned"

    var pinnedPaths: [String] {
        get {
            if let p = defaults.stringArray(forKey: pinnedKey) { return p }
            if let identifiers = defaults.stringArray(forKey: "bundledTaskbarPins") {
                return identifiers.compactMap { id in
                    id.hasPrefix("winshell:") ? id : NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.path
                }
            }
            let candidates = [AppModel.explorerKey, "/Applications/Safari.app",
                              "/System/Applications/Utilities/Terminal.app", "/Applications/Xcode.app",
                              "/System/Applications/System Settings.app"]
            return candidates.filter { $0 == AppModel.explorerKey || FileManager.default.fileExists(atPath: $0) }
        }
        set { defaults.set(newValue, forKey: pinnedKey); recompute() }
    }

    static let explorerKey = "winshell:explorer"
    static let settingsKey = "winshell:settings"
    static let settingsPath = "/System/Applications/System Settings.app"

    func start() {
        let nc = NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                  NSWorkspace.didActivateApplicationNotification, NSWorkspace.didHideApplicationNotification,
                  NSWorkspace.didUnhideApplicationNotification] {
            nc.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.recompute() }
        }
        // Minimize/restore and window open/close have no workspace notification; poll the
        // (cheap) CG window list. 1 s keeps CPU negligible.
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let c = WindowList.onScreenCounts()
            if c != self.windowCounts { self.windowCounts = c; self.notify() }
        }
        recompute()
    }

    func recompute() {
        windowCounts = WindowList.onScreenCounts()
        let me = ProcessInfo.processInfo.processIdentifier
        let running = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.processIdentifier != me && !$0.isTerminated
        }
        var out: [TaskItem] = []
        var used = Set<pid_t>()
        // File Explorer replaces Finder: a pinned Finder becomes Explorer, and Finder only
        // shows on the taskbar while it actually has windows open.
        let ownSettings = WinPrefs.bool("replaceSettings")
        var pins = pinnedPaths.map { p -> String in
            if p == AppModel.explorerKey && !WinPrefs.bool("replaceFinder") { return ShellOpen.finderPath }
            if p == AppModel.settingsKey && !ownSettings { return AppModel.settingsPath }
            return ShellOpen.isFinder(URL(fileURLWithPath: p)) ? AppModel.explorerKey : (p == AppModel.settingsPath && ownSettings) ? AppModel.settingsKey : p
        }
        pins = pins.enumerated().filter { pins.firstIndex(of: $0.element) == $0.offset }.map(\.element)
        for path in pins {
            if path == AppModel.explorerKey {
                out.append(TaskItem(key: path, url: URL(fileURLWithPath: ShellOpen.finderPath), name: "File Explorer",
                                    icon: IconTheme.icon(forAppAt: URL(fileURLWithPath: ShellOpen.finderPath)), app: nil, pinned: true, shell: "explorer"))
                continue
            }
            if path == AppModel.settingsKey {
                out.append(TaskItem(key: path, url: URL(fileURLWithPath: AppModel.settingsPath), name: "Settings",
                                    icon: IconTheme.icon(forAppAt: URL(fileURLWithPath: AppModel.settingsPath)), app: nil, pinned: true, shell: "settings"))
                continue
            }
            let url = URL(fileURLWithPath: path)
            let app = running.first { $0.bundleURL?.standardizedFileURL.path == url.standardizedFileURL.path }
            if let app { used.insert(app.processIdentifier) }
            out.append(TaskItem(key: path, url: url, name: WindowsAssets.displayName(Bundle(url: url)?.bundleIdentifier) ?? FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: ""),
                                icon: IconTheme.icon(forAppAt: url), app: app, pinned: true))
        }
        for app in running.sorted(by: { ($0.launchDate ?? .distantPast) < ($1.launchDate ?? .distantPast) })
        where !used.contains(app.processIdentifier)
            && !(app.bundleIdentifier == "com.apple.finder" && (windowCounts[app.processIdentifier] ?? 0) == 0) {
            if app.bundleIdentifier == "com.apple.systempreferences" && pins.contains(AppModel.settingsKey) { continue }
            out.append(TaskItem(key: app.bundleURL?.path ?? "pid:\(app.processIdentifier)", url: app.bundleURL,
                                name: app.bundleIdentifier == "com.apple.finder" ? "Finder" : WindowsAssets.displayName(app.bundleIdentifier) ?? app.localizedName ?? "App",
                                icon: app.bundleIdentifier == "com.apple.finder" ? (app.icon ?? NSImage()) : IconTheme.icon(forAppAt: app.bundleURL, fallback: app.icon), app: app, pinned: false))
        }
        items = out
        notify()
    }

    private func notify() { NotificationCenter.default.post(name: .winShellModelChanged, object: nil) }

    func isPinned(_ path: String) -> Bool { pinnedPaths.contains(path) }
    func pin(_ url: URL) {
        let key = ShellOpen.isFinder(url) ? AppModel.explorerKey : (url.path == AppModel.settingsPath && WinPrefs.bool("replaceSettings")) ? AppModel.settingsKey : url.path
        if !isPinned(key) { pinnedPaths += [key] }
    }
    func unpin(_ path: String) { pinnedPaths = pinnedPaths.filter { $0 != path } }
}

/// What taskbar clicks do to real applications.
enum TaskActions {
    static func launch(_ url: URL?) {
        guard let url else { return }
        if ShellOpen.isFinder(url) { ExplorerManager.shared.newWindow(); return }
        if url.standardizedFileURL.path == AppModel.settingsPath && WinPrefs.bool("replaceSettings") { SettingsManager.shared.open(); return }
        let cfg = NSWorkspace.OpenConfiguration(); cfg.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: cfg) { _, err in
            if let err { Log.info("launch \(url.path) failed: \(err.localizedDescription)") }
        }
    }

    /// Windows semantics: not running → launch; active with visible windows → minimize;
    /// otherwise restore + focus; running with no windows → reopen (creates a window).
    static func primaryClick(_ item: TaskItem) {
        if item.shell == "explorer" { ExplorerManager.shared.taskbarClick(); return }
        if item.shell == "settings" { SettingsManager.shared.taskbarClick(); return }
        guard let app = item.app, !app.isTerminated else { launch(item.url); return }
        let pid = app.processIdentifier
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
        let visible = AppModel.shared.windowCounts[pid] ?? 0
        if front && visible > 0 && !app.isHidden { minimizeAll(app); return }
        let wasHidden = app.isHidden
        if wasHidden { app.unhide() }
        let axw = AX.windows(pid: pid)
        if !axw.isEmpty && axw.allSatisfy(AX.isMinimized) { axw.forEach { AX.setMinimized($0, false) } }
        if visible == 0 && !wasHidden && axw.isEmpty {
            // No windows known (or no AX permission): a reopen event restores a minimized
            // window or creates a new one, like clicking the Dock icon.
            launch(item.url ?? app.bundleURL)
            return
        }
        app.activate()
    }

    static func minimizeAll(_ app: NSRunningApplication) {
        let wins = AX.windows(pid: app.processIdentifier)
        if wins.isEmpty { app.hide(); return } // no Accessibility permission: hide instead
        wins.filter { !AX.isMinimized($0) }.forEach { AX.setMinimized($0, true) }
    }

    static func focus(_ app: NSRunningApplication, window: AXUIElement) {
        if app.isHidden { app.unhide() }
        AX.raise(window)
        app.activate()
    }
}
