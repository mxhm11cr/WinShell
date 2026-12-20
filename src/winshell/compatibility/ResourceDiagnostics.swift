import AppKit

/// Read-only packaging diagnostics. Does not install runtime files, enable the shell,
/// change macOS preferences, request permissions, or play sounds.
enum ResourceDiagnostics {
    static func run() -> Int32 {
        var report: [String: Any] = [:]
        report["support"] = ResourcePaths.support.path
        report["windowsRoot"] = WindowsAssets.root.path
        report["available"] = WindowsAssets.available
        report["font"] = Theme.font(14).fontName
        report["fluentFont"] = WindowsAssets.fluentFont
        report["startLogo"] = WindowsAssets.startLogo != nil
        report["arrowCursor"] = WindowsAssets.arrowCursor != nil
        report["linkCursor"] = WindowsAssets.linkCursor != nil
        report["wallpaperLight"] = WindowsAssets.wallpaper(dark: false)?.path ?? ""
        report["wallpaperDark"] = WindowsAssets.wallpaper(dark: true)?.path ?? ""
        report["selectedWallpaper"] = WindowsAssets.currentWallpaper()?.path ?? ""
        report["wallpaperCount"] = WindowsAssets.wallpapers.count
        report["logonSound"] = WindowsAssets.sound("Windows Logon") != nil || WindowsAssets.sound("Windows Startup") != nil
        let required = ["scripts/winshell", "scripts/import-windows.sh", "scripts/peicons.py", "scripts/embedded_images.py",
                        "recovery/emergency-restore.sh", "watchdog/winshell-watchdog.sh"]
        let supportMissing = required.filter { !FileManager.default.fileExists(atPath: ResourcePaths.support.appendingPathComponent($0).path) }
        report["missingSupport"] = supportMissing
        var icons = Set(WindowsAssets.appIcons.values)
        if let data = try? Data(contentsOf: ResourcePaths.support.appendingPathComponent("ResourceInventory.json")),
           let index = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           let refs = index["iconReferences"] as? [String] { icons.formUnion(refs) }
        let missing = icons.sorted().filter { WindowsAssets.icon($0) == nil }
        report["iconsChecked"] = icons.count
        report["iconsMissingOrUndecodable"] = missing
        let passed = WindowsAssets.available && WindowsAssets.fluentFont && WindowsAssets.startLogo != nil
            && WindowsAssets.arrowCursor != nil && WindowsAssets.linkCursor != nil
            && WindowsAssets.currentWallpaper() != nil && WindowsAssets.sound("Windows Logon") != nil
            && supportMissing.isEmpty && missing.isEmpty
        report["passed"] = passed
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            FileHandle.standardOutput.write(data); FileHandle.standardOutput.write(Data("\n".utf8))
        }
        return passed ? 0 : 1
    }
}
