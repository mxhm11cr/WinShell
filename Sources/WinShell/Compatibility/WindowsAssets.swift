import AppKit
import CoreText
import UniformTypeIdentifiers

/// Original Windows 11 resources imported locally by `winshell import` (never bundled).
/// Everything here degrades gracefully: if a file is missing the shell falls back to its
/// built-in rendering.
enum WindowsAssets {
    static let root = Paths.state.appendingPathComponent("WindowsAssets")
    static var available: Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent("manifest.txt").path) }
    private static var raw: URL { root.appendingPathComponent("raw/Windows") }
    private static var iconCache: [String: NSImage?] = [:]

    // MARK: Fonts

    /// Registers Segoe UI Variable, Segoe UI, Segoe Fluent Icons, etc. for this process only
    /// (nothing is installed system-wide).
    static func registerFonts() {
        let dir = raw.appendingPathComponent("Fonts")
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
        let fonts = files.filter { ["ttf", "otf", "ttc"].contains($0.pathExtension.lowercased()) }
        var errors: Unmanaged<CFArray>?
        CTFontManagerRegisterFontsForURLs(fonts as CFArray, .process, &errors)
        Log.info("registered \(fonts.count) Windows fonts; fluent icons=\(NSFont(name: "Segoe Fluent Icons", size: 12) != nil)")
    }

    // MARK: Segoe Fluent Icons glyphs

    enum Glyph: UInt32 {
        case search = 0xE721, taskView = 0xE7C4, wifi = 0xE701, wifiOff = 0xEB55, ethernet = 0xE839
        case volume0 = 0xE992, volume1 = 0xE993, volume2 = 0xE994, volume3 = 0xE995, mute = 0xE74F
        case power = 0xE7E8, settings = 0xE713, chevronUp = 0xE70E, chevronDown = 0xE70D
        case chevronRight = 0xE76C, chevronLeft = 0xE76B, more = 0xE712, bluetooth = 0xE702
        case airplane = 0xE709, brightness = 0xE706, moon = 0xE708, accessibility = 0xE776
        case battery0 = 0xE850, batteryCharging0 = 0xE85B, plug = 0xE83E, bell = 0xEA8F
        case display = 0xE7F4, speaker = 0xE767, user = 0xE77B, edit = 0xE70F
    }
    static var fluentFont: Bool { NSFont(name: "Segoe Fluent Icons", size: 12) != nil }

    static func glyph(_ code: UInt32, size: CGFloat, color: NSColor) -> NSImage? {
        guard let f = NSFont(name: "Segoe Fluent Icons", size: size), let s = UnicodeScalar(code) else { return nil }
        let str = String(Character(s)) as NSString
        let attrs: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: color]
        let sz = NSSize(width: ceil(size * 1.0), height: ceil(size * 1.0))
        return NSImage(size: sz, flipped: false) { r in
            let b = str.size(withAttributes: attrs)
            str.draw(at: NSPoint(x: (r.width - b.width) / 2, y: (r.height - b.height) / 2), withAttributes: attrs)
            return true
        }
    }
    static func glyph(_ g: Glyph, size: CGFloat, color: NSColor) -> NSImage? { glyph(g.rawValue, size: size, color: color) }

    static func batteryGlyph(percent: Int, charging: Bool) -> UInt32 {
        let step = UInt32(max(0, min(10, Int((Double(percent) / 10).rounded()))))
        return (charging ? Glyph.batteryCharging0.rawValue : Glyph.battery0.rawValue) + step
    }

    // MARK: Icons

    static func icon(_ rel: String) -> NSImage? {
        if let c = iconCache[rel] { return c }
        let base = root.appendingPathComponent("icons").appendingPathComponent(rel)
        let u = ["ico", "png"].map { base.appendingPathExtension($0) }.first { FileManager.default.fileExists(atPath: $0.path) }
        let img = u.flatMap { NSImage(contentsOf: $0) }
        iconCache[rel] = img
        return img
    }

    /// macOS app → the original Windows 11 icon of its Windows counterpart, where the
    /// imported image contains one. Apps with no counterpart keep their own icon.
    static let appIcons: [String: String] = [
        "com.apple.finder": "explorer/ICO_MYCOMPUTER",
        "com.apple.Safari": "msedge/101",
        "com.apple.systempreferences": "SystemSettings/10",
        "com.apple.Terminal": "web/Terminal", // official Windows Terminal icon (microsoft/terminal)
        "com.apple.TextEdit": "notepad/2", "com.apple.Notes": "notepad/2", "com.apple.Stickies": "notepad/2",
        "com.apple.ActivityMonitor": "Taskmgr/30651",
        "com.apple.calculator": "web/Calculator", // official Windows Calculator icon (microsoft/calculator)
        "com.apple.Console": "eventvwr/101",
        "com.apple.SystemProfiler": "msinfo32/10002",
        "com.apple.DiskUtility": "imageres/32",
        "com.apple.Preview": "imageres/1003", "com.apple.Photos": "imageres/1003", "com.apple.Image_Capture": "imageres/1003",
        "com.apple.Music": "imageres/1004", "com.apple.QuickTimePlayerX": "imageres/1005", "com.apple.TV": "imageres/1005",
        "com.apple.mail": "imageres/20",
        "com.apple.iCal": "imageres/5333",
        "com.apple.keychainaccess": "imageres/82",
        "com.apple.print.PrintCenter": "imageres/51",
        "com.apple.FontBook": "imageres/77",
        "com.apple.archiveutility": "zipfldr/101",
    ]

    /// Windows names for the macOS apps WinShell presents as their Windows counterparts.
    static func displayName(_ bundleID: String?) -> String? {
        guard available, let id = bundleID else { return nil }
        return [
            "com.apple.finder": "File Explorer", "com.apple.systempreferences": "Settings",
            "com.apple.ActivityMonitor": "Task Manager", "com.apple.TextEdit": "Notepad",
            "com.apple.Console": "Event Viewer", "com.apple.SystemProfiler": "System Information",
            "com.apple.calculator": "Calculator", "com.apple.Terminal": "Terminal",
        ][id]
    }

    /// Windows file-type icons (imageres) for Start/Recommended and the desktop.
    static func fileIcon(for url: URL) -> NSImage? {
        let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
        if url.pathExtension == "app" { return nil }
        if isDir { return icon("imageres/4") }
        guard let t = UTType(filenameExtension: url.pathExtension.lowercased()) else { return icon("imageres/2") }
        let map: [(UTType, String)] = [
            (.pdf, "msedge/129"), (.image, "imageres/1003"), (.audio, "imageres/1004"), (.movie, "imageres/1005"),
            (.archive, "zipfldr/101"), (.html, "msedge/101"), (.shellScript, "imageres/5323"),
            (.sourceCode, "imageres/102"), (.plainText, "imageres/102"), (.font, "imageres/77"),
            (.executable, "imageres/15"), (.diskImage, "imageres/30"),
        ]
        for (type, rel) in map where t.conforms(to: type) { return icon(rel) }
        switch url.pathExtension.lowercased() {
        case "doc", "docx": return icon("imageres/8302")
        case "xls", "xlsx", "csv": return icon("imageres/8301")
        case "ppt", "pptx": return icon("imageres/8312")
        default: return icon("imageres/2")
        }
    }

    // MARK: Start logo (original Windows 11 logo from basebrd.dll branding)

    static let startLogo: NSImage? = {
        let dir = root.appendingPathComponent("embedded/basebrd")
        // the largest "Windows 11" branding strip; the logo is its leftmost block of columns
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return nil }
        let best = files.compactMap { f -> (NSBitmapImageRep, Int)? in
            guard let d = try? Data(contentsOf: dir.appendingPathComponent(f)), let r = NSBitmapImageRep(data: d) else { return nil }
            return (r, r.pixelsWide * r.pixelsHigh)
        }.filter { $0.0.hasAlpha && $0.0.pixelsWide > 4 * $0.0.pixelsHigh }.max { $0.1 < $1.1 }?.0
        guard let rep = best else { return nil }
        func colOpaque(_ x: Int) -> Bool { (0..<rep.pixelsHigh).contains { (rep.colorAt(x: x, y: $0)?.alphaComponent ?? 0) > 0.2 } }
        func rowOpaque(_ y: Int, _ x0: Int, _ x1: Int) -> Bool { (x0..<x1).contains { (rep.colorAt(x: $0, y: y)?.alphaComponent ?? 0) > 0.2 } }
        // Runs of opaque columns: [left panes] gap [right panes] wide gap ["Windows 11" text].
        // The logo is the first two runs (the gap between the panes is part of the logo).
        var runs: [(Int, Int)] = []
        var x = 0
        while x < rep.pixelsWide && runs.count < 3 {
            if colOpaque(x) { let s = x; while x < rep.pixelsWide && colOpaque(x) { x += 1 }; runs.append((s, x)) } else { x += 1 }
        }
        guard runs.count >= 2 else { return nil }
        let x0 = runs[0].0, x1 = runs[1].1
        guard let y0 = (0..<rep.pixelsHigh).first(where: { rowOpaque($0, x0, x1) }),
              let y1 = (0..<rep.pixelsHigh).last(where: { rowOpaque($0, x0, x1) }) else { return nil }
        guard let cg = rep.cgImage?.cropping(to: CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0 + 1)) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }()

    // MARK: Wallpaper, sounds, cursors

    static func wallpaper(dark: Bool) -> URL? {
        let u = raw.appendingPathComponent("Web/Wallpaper/Windows/\(dark ? "img19" : "img0").jpg")
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    /// All original wallpapers (Windows, ThemeA–D, Spotlight, 4K…), img0/img19 first.
    static let wallpapers: [URL] = {
        let base = raw.appendingPathComponent("Web/Wallpaper")
        guard let e = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil) else { return [] }
        let all = e.compactMap { $0 as? URL }.filter { ["jpg", "jpeg", "png"].contains($0.pathExtension.lowercased()) }
        return all.sorted { a, b in
            let pa = ["img0.jpg", "img19.jpg"].firstIndex(of: a.lastPathComponent) ?? 9, pb = ["img0.jpg", "img19.jpg"].firstIndex(of: b.lastPathComponent) ?? 9
            return pa != pb ? pa < pb : a.path < b.path
        }
    }()
    static func currentWallpaper() -> URL? {
        if let p = UserDefaults.standard.string(forKey: "wallpaper"), FileManager.default.fileExists(atPath: p) { return URL(fileURLWithPath: p) }
        return wallpaper(dark: Theme.isDark)
    }

    static func sound(_ name: String) -> NSSound? {
        let u = raw.appendingPathComponent("Media/\(name).wav")
        return FileManager.default.fileExists(atPath: u.path) ? NSSound(contentsOf: u, byReference: true) : nil
    }

    /// Windows .cur files are ICO containers whose header type is 2 and whose entry
    /// planes/bpp fields hold the hotspot.
    static func cursor(_ name: String) -> NSCursor? {
        let u = raw.appendingPathComponent("Cursors/\(name).cur")
        guard var d = try? Data(contentsOf: u), d.count > 22 else { return nil }
        let hx = Int(d[10]) | Int(d[11]) << 8, hy = Int(d[12]) | Int(d[13]) << 8
        let w = Int(d[6]) == 0 ? 256 : Int(d[6])
        d[2] = 1 // present it as an .ico so ImageIO decodes it
        guard let img = NSImage(data: d) else { return nil }
        let pts = CGFloat(w) / 1 // cursor art is authored at 32 px = 32 pt at 100%
        img.size = NSSize(width: pts, height: pts)
        return NSCursor(image: img, hotSpot: NSPoint(x: CGFloat(hx), y: CGFloat(hy)))
    }
    static let arrowCursor = cursor("aero_arrow")
    static let linkCursor = cursor("aero_link")
}
