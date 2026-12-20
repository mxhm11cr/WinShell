import AppKit
import Carbon

// MARK: - Paths & logging

enum Paths {
    static let state: URL = {
        if let s = ProcessInfo.processInfo.environment["WINSHELL_STATE"] { return URL(fileURLWithPath: s) }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/WinShell")
    }()
    static var heartbeat: URL { state.appendingPathComponent("heartbeat") }
    static var log: URL { state.appendingPathComponent("shell.log") }
    static var emergencyScript: URL { state.appendingPathComponent("emergency-restore.sh") }
    static var cli: URL { state.appendingPathComponent("bin/winshell") }
}

enum Log {
    private static let q = DispatchQueue(label: "winshell.log")
    static func info(_ msg: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date()))\t\(msg)\n"
        q.async {
            try? FileManager.default.createDirectory(at: Paths.state, withIntermediateDirectories: true)
            if let h = try? FileHandle(forWritingTo: Paths.log) {
                h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
            } else {
                try? line.write(to: Paths.log, atomically: true, encoding: .utf8)
            }
        }
    }
}

/// Writes a heartbeat file the watchdog uses as its health check. It is written from the
/// main run loop on purpose: if the UI thread hangs, the heartbeat stops.
final class Heartbeat {
    private var timer: Timer?
    func start() {
        beat()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.beat() }
    }
    private func beat() {
        try? FileManager.default.createDirectory(at: Paths.state, withIntermediateDirectories: true)
        try? "\(Date().timeIntervalSince1970)".write(to: Paths.heartbeat, atomically: true, encoding: .utf8)
    }
}

// MARK: - Global hotkeys (Carbon; needs no Accessibility permission)

final class HotKeys {
    static let shared = HotKeys()
    private var handlers: [UInt32: () -> Void] = [:]
    private var refs: [EventHotKeyRef] = []
    private var installed = false

    func register(id: UInt32, keyCode: Int, modifiers: Int, _ handler: @escaping () -> Void) {
        if !installed { install() }
        handlers[id] = handler
        var ref: EventHotKeyRef?
        let hk = EventHotKeyID(signature: OSType(0x5753_484C), id: id) // 'WSHL'
        let st = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), hk, GetApplicationEventTarget(), 0, &ref)
        if st == noErr, let ref { refs.append(ref) } else { Log.info("hotkey \(id) registration failed: \(st)") }
    }

    private func install() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            DispatchQueue.main.async { HotKeys.shared.handlers[id]?() }
            return noErr
        }, 1, &spec, nil, nil)
        installed = true
    }
}

// MARK: - Session actions

enum Session {
    /// Emergency path: hands off to the standalone script, which kills this process.
    static func emergencyRestore(reason: String) {
        Log.info("emergency restore requested: \(reason)")
        run("/bin/bash", [Paths.emergencyScript.path, reason])
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { exit(0) }
    }
    static func disable() {
        Log.info("disable requested from UI")
        run("/bin/bash", [Paths.cli.path, "disable"])
    }
    @discardableResult
    static func run(_ exe: String, _ args: [String]) -> Process? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        do { try p.run(); return p } catch { Log.info("run \(exe) failed: \(error)"); return nil }
    }
    static func sleep() { run("/usr/bin/pmset", ["sleepnow"]) }
    /// Restart/shut down/log out go through loginwindow, which shows its own confirmation.
    static func loginwindow(_ code: String) {
        let src = "tell application \"loginwindow\" to «event aevt\(code)»"
        var err: NSDictionary?
        NSAppleScript(source: src)?.executeAndReturnError(&err)
        if let err { Log.info("loginwindow \(code) failed: \(err)") }
    }
    static func restart() { loginwindow("rrst") }
    static func shutdown() { loginwindow("rsdn") }
    static func logout() { loginwindow("rlgo") }
}
