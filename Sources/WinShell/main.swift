import AppKit

// Login agent entry: macOS lists the background item as "WinShell" (this app) instead of
// "bash". The process then becomes the standalone bash watchdog, which needs nothing from here.
if CommandLine.arguments.count >= 3 && CommandLine.arguments[1] == "--watchdog" {
    let script = CommandLine.arguments[2]
    var argv: [UnsafeMutablePointer<CChar>?] = [strdup("bash"), strdup(script), nil]
    execv("/bin/bash", &argv)
    perror("winshell: exec watchdog failed"); exit(1)
}

// Test hook for the watchdog: WINSHELL_CRASH_TEST=1 makes the shell crash at startup.
if ProcessInfo.processInfo.environment["WINSHELL_CRASH_TEST"] == "1" { fatalError("crash test") }

// Apps WinShell launches must not inherit the shell role.
_ = (AppRole.isShell, AppRole.isFirstLaunch)   // read the role first
unsetenv("WINSHELL_ROLE"); unsetenv("WINSHELL_LAUNCH")
let app = NSApplication.shared
ResourcePaths.registerDefaults()
if WindowsAssets.available { WindowsAssets.registerFonts() }
if CommandLine.arguments.contains("--resource-report") { exit(ResourceDiagnostics.run()) }
// The watchdog starts the desktop shell; any other launch opens the WinShell app.
let delegate: NSApplicationDelegate = AppRole.isShell ? AppDelegate() : ManagerDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
