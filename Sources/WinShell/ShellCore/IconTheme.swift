import AppKit

/// Windows 11–style (Fluent) icons for macOS system apps, drawn in code.
/// These are ORIGINAL vector drawings in the Fluent style (gradients, soft depth, rounded
/// geometry) — no Microsoft artwork is copied or bundled. Third-party apps keep their own icons
/// (they look the same on Windows). Turn off with: defaults write com.winshell.shell windowsIcons -bool false
enum IconTheme {
    private static var cache: [String: NSImage] = [:]
    static func clearCache() { cache = [:] }
    private static var bundleIDs: [String: String] = [:]

    static var enabled: Bool { UserDefaults.standard.object(forKey: "windowsIcons") as? Bool ?? true }

    // MARK: User-supplied assets
    // WinShell bundles no Microsoft artwork. Files the user copies from their own licensed
    // Windows installation into ~/Library/Application Support/WinShell/Assets override the
    // built-in drawings. Lookup order per app: icons/<bundle id>.*, then icons/<role>.*.
    static let assetsDir = Paths.state.appendingPathComponent("Assets")
    private static let exts = ["png", "ico", "icns", "svg", "pdf"]
    private static var assetCache: [String: NSImage?] = [:]
    static func asset(_ sub: String, _ name: String) -> NSImage? {
        let key = sub + "/" + name
        if let c = assetCache[key] { return c }
        var img: NSImage?
        for e in exts {
            let u = assetsDir.appendingPathComponent(sub).appendingPathComponent(name).appendingPathExtension(e)
            if FileManager.default.fileExists(atPath: u.path), let i = NSImage(contentsOf: u) { img = i; break }
        }
        assetCache[key] = img
        return img
    }
    static func reloadAssets() { assetCache = [:]; cache = [:] }

    static func icon(forAppAt url: URL?, fallback: NSImage? = nil) -> NSImage {
        guard let url else { return fallback ?? NSImage() }
        let id = bundleID(url)
        if let id, let a = asset("icons", id) { return a }
        if WindowsAssets.available {
            if let id, let rel = WindowsAssets.appIcons[id], let w = WindowsAssets.icon(rel) { return w }
            return fallback ?? NSWorkspace.shared.icon(forFile: url.path) // authentic app icon, no substitutes
        }
        if enabled, let id, let kind = mapping[id], let a = asset("icons", kind) { return a }
        if enabled, let id, let kind = mapping[id] {
            if let c = cache[kind] { return c }
            let img = make(kind); cache[kind] = img; return img
        }
        return fallback ?? NSWorkspace.shared.icon(forFile: url.path)
    }

    private static func bundleID(_ url: URL) -> String? {
        if let c = bundleIDs[url.path] { return c }
        let id = Bundle(url: url)?.bundleIdentifier
        bundleIDs[url.path] = id ?? ""
        return id
    }

    static let mapping: [String: String] = [
        "com.apple.finder": "explorer",
        "com.apple.Terminal": "terminal",
        "com.apple.systempreferences": "settings",
        "com.apple.Safari": "browser",
        "com.apple.mail": "mail",
        "com.apple.iCal": "calendar",
        "com.apple.Photos": "photos", "com.apple.Preview": "photos", "com.apple.Image_Capture": "photos",
        "com.apple.Notes": "notepad", "com.apple.TextEdit": "notepad", "com.apple.Stickies": "notepad",
        "com.apple.AppStore": "store",
        "com.apple.calculator": "calculator",
        "com.apple.ActivityMonitor": "taskmanager",
        "com.apple.Music": "media", "com.apple.QuickTimePlayerX": "media", "com.apple.TV": "media",
        "com.apple.MobileSMS": "messages", "com.apple.FaceTime": "camera", "com.apple.PhotoBooth": "camera",
        "com.apple.Maps": "maps",
        "com.apple.DiskUtility": "disk",
        "com.apple.Console": "eventlog",
        "com.apple.ScreenSharing": "remote",
        "com.apple.reminders": "todo",
        "com.apple.weather": "weather",
        "com.apple.clock": "clock",
    ]

    // MARK: - Drawing (48×48 design grid, top-left origin)

    static func make(_ kind: String) -> NSImage {
        NSImage(size: NSSize(width: 48, height: 48), flipped: true) { _ in
            NSGraphicsContext.current?.imageInterpolation = .high
            let sh = NSShadow(); sh.shadowColor = NSColor(white: 0, alpha: 0.28); sh.shadowBlurRadius = 1.6
            sh.shadowOffset = NSSize(width: 0, height: -0.8)
            NSGraphicsContext.saveGraphicsState(); sh.set()
            draw(kind)
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
    }

    private static func c(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
    }
    /// Vertical gradient fill (top → bottom in the flipped design grid).
    private static func fill(_ p: NSBezierPath, _ top: UInt32, _ bottom: UInt32) {
        NSGradient(starting: c(top), ending: c(bottom))?.draw(in: p, angle: 90)
    }
    private static func rr(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
    }
    private static func stroke(_ p: NSBezierPath, _ color: NSColor, _ w: CGFloat) {
        p.lineWidth = w; p.lineCapStyle = .round; p.lineJoinStyle = .round; color.setStroke(); p.stroke()
    }
    private static func line(_ pts: [(CGFloat, CGFloat)]) -> NSBezierPath {
        let p = NSBezierPath(); p.move(to: NSPoint(x: pts[0].0, y: pts[0].1))
        pts.dropFirst().forEach { p.line(to: NSPoint(x: $0.0, y: $0.1)) }
        return p
    }
    /// Removes the drop shadow for inner details.
    private static func flat(_ body: () -> Void) {
        NSGraphicsContext.saveGraphicsState(); NSShadow().set(); body(); NSGraphicsContext.restoreGraphicsState()
    }

    private static func draw(_ kind: String) {
        switch kind {
        case "explorer":
            // back of folder with tab
            let back = NSBezierPath()
            back.move(to: NSPoint(x: 4, y: 12)); back.appendArc(from: NSPoint(x: 4, y: 8), to: NSPoint(x: 8, y: 8), radius: 3)
            back.line(to: NSPoint(x: 17, y: 8)); back.line(to: NSPoint(x: 21, y: 12)); back.line(to: NSPoint(x: 41, y: 12))
            back.appendArc(from: NSPoint(x: 44, y: 12), to: NSPoint(x: 44, y: 16), radius: 3)
            back.line(to: NSPoint(x: 44, y: 36)); back.line(to: NSPoint(x: 4, y: 36)); back.close()
            fill(back, 0xE9A43A, 0xD48A1E)
            flat {
                fill(rr(4, 16, 40, 25, 3.5), 0xFFD86A, 0xF6BC36)
                let band = rr(4, 33, 40, 8, 3.5); fill(band, 0x3AA0F0, 0x1A6FD0)
                c(0xFFD86A).setFill(); NSRect(x: 4, y: 33, width: 40, height: 3).fill()
            }
        case "terminal":
            fill(rr(4, 8, 40, 32, 5), 0x3A3A3A, 0x1B1B1B)
            flat {
                c(0x4A4A4A).setFill(); rr(4, 8, 40, 7, 5).fill(); NSRect(x: 4, y: 12, width: 40, height: 3).fill()
                stroke(line([(12, 21), (18, 26), (12, 31)]), .white, 2.8)
                stroke(line([(21, 31), (30, 31)]), c(0x9AD0FF), 2.8)
            }
        case "settings":
            let g = NSBezierPath()
            for i in 0..<8 {
                let a = CGFloat(i) * .pi / 4
                let t = NSAffineTransform(); t.translateX(by: 24, yBy: 24); t.rotate(byRadians: a)
                let tooth = rr(-4, -20, 8, 10, 2); tooth.transform(using: t as AffineTransform); g.append(tooth)
            }
            g.appendOval(in: NSRect(x: 9, y: 9, width: 30, height: 30))
            fill(g, 0x9AA3AE, 0x5D6672)
            flat {
                fill(NSBezierPath(ovalIn: NSRect(x: 16, y: 16, width: 16, height: 16)), 0x46B4F5, 0x0F6CBD)
                c(0xF3F3F3).setFill(); NSBezierPath(ovalIn: NSRect(x: 20, y: 20, width: 8, height: 8)).fill()
            }
        case "browser":
            fill(NSBezierPath(ovalIn: NSRect(x: 5, y: 5, width: 38, height: 38)), 0x3FD3F5, 0x0F63BD)
            flat {
                let w = NSColor(white: 1, alpha: 0.85)
                stroke(NSBezierPath(ovalIn: NSRect(x: 16, y: 6, width: 16, height: 36)), w, 2)
                stroke(line([(24, 6), (24, 42)]), w, 2)
                stroke(line([(7, 18), (41, 18)]), w, 2)
                stroke(line([(7, 30), (41, 30)]), w, 2)
                fill(NSBezierPath(ovalIn: NSRect(x: 26, y: 26, width: 16, height: 16)), 0x6CE07A, 0x1E9E4A)
            }
        case "mail":
            fill(rr(4, 11, 40, 27, 4), 0x48CEF7, 0x1478D4)
            flat {
                stroke(line([(7, 15), (24, 28), (41, 15)]), NSColor(white: 1, alpha: 0.95), 2.6)
                stroke(line([(7, 35), (19, 25)]), NSColor(white: 1, alpha: 0.4), 1.6)
                stroke(line([(41, 35), (29, 25)]), NSColor(white: 1, alpha: 0.4), 1.6)
            }
        case "calendar":
            fill(rr(6, 8, 36, 34, 5), 0xFFFFFF, 0xE8E8E8)
            flat {
                c(0x0F6CBD).setFill(); rr(6, 8, 36, 10, 5).fill(); NSRect(x: 6, y: 13, width: 36, height: 5).fill()
                c(0x6B6B6B).setFill()
                for r in 0..<3 { for col in 0..<4 { rr(11 + CGFloat(col) * 7.5, 22 + CGFloat(r) * 6.2, 4.5, 3.8, 1).fill() } }
                c(0x0F6CBD).setFill(); rr(26, 34.4, 4.5, 3.8, 1).fill()
            }
        case "photos":
            fill(rr(5, 9, 38, 30, 6), 0x5CE1FF, 0x0A6ED1)
            flat {
                NSColor(white: 1, alpha: 0.92).setFill()
                let m = line([(9, 35), (20, 22), (30, 35)]); m.close(); m.fill()
                let m2 = line([(23, 35), (31, 26), (40, 35)]); m2.close(); NSColor(white: 1, alpha: 0.7).setFill(); m2.fill()
                c(0xFFD35C).setFill(); NSBezierPath(ovalIn: NSRect(x: 31, y: 13, width: 7, height: 7)).fill()
            }
        case "notepad":
            fill(rr(10, 6, 28, 37, 4), 0xFFFFFF, 0xE4E4E4)
            flat {
                c(0x2D8DE0).setFill(); rr(10, 6, 28, 8, 4).fill(); NSRect(x: 10, y: 10, width: 28, height: 4).fill()
                for i in 0..<4 { c(0x9A9A9A).setFill(); NSRect(x: 15, y: 20 + CGFloat(i) * 5.5, width: i == 3 ? 10 : 18, height: 1.8).fill() }
            }
        case "store":
            fill(rr(8, 16, 32, 26, 4), 0x48CEF7, 0x0F63BD)
            flat {
                let h = NSBezierPath(); h.move(to: NSPoint(x: 17, y: 17))
                h.curve(to: NSPoint(x: 31, y: 17), controlPoint1: NSPoint(x: 17, y: 6), controlPoint2: NSPoint(x: 31, y: 6))
                stroke(h, c(0x0F63BD), 2.6)
                NSColor(white: 1, alpha: 0.9).setFill(); NSBezierPath(ovalIn: NSRect(x: 20, y: 25, width: 8, height: 8)).fill()
            }
        case "calculator":
            fill(rr(10, 5, 28, 38, 5), 0x4D4D4D, 0x262626)
            flat {
                c(0xE6E6E6).setFill(); rr(13.5, 9, 21, 8, 2).fill()
                for r in 0..<3 { for col in 0..<3 {
                    (r == 2 && col == 2 ? c(0x2D8DE0) : c(0x7A7A7A)).setFill()
                    rr(13.5 + CGFloat(col) * 7.3, 20.5 + CGFloat(r) * 7.2, 5.6, 5.4, 1.4).fill()
                } }
            }
        case "taskmanager", "eventlog":
            fill(rr(5, 8, 38, 32, 5), 0x3A3A3A, 0x1E1E1E)
            flat {
                let col = kind == "taskmanager" ? c(0x6CCB5F) : c(0xF7B23B)
                stroke(line([(10, 32), (17, 24), (23, 28), (30, 16), (38, 22)]), col, 2.8)
            }
        case "media":
            fill(NSBezierPath(ovalIn: NSRect(x: 5, y: 5, width: 38, height: 38)), 0xFF9A3C, 0xE3108C)
            flat { NSColor.white.setFill(); let p = line([(19, 15), (34, 24), (19, 33)]); p.close(); p.fill() }
        case "messages":
            let b = rr(5, 8, 38, 27, 9)
            let tail = line([(12, 32), (10, 41), (21, 34)]); tail.close(); b.append(tail)
            fill(b, 0x48CEF7, 0x0F63BD)
            flat { NSColor.white.setFill(); for i in 0..<3 { NSBezierPath(ovalIn: NSRect(x: 15.5 + CGFloat(i) * 7, y: 19.5, width: 4.5, height: 4.5)).fill() } }
        case "camera":
            fill(rr(4, 13, 30, 23, 5), 0x48CEF7, 0x0F63BD)
            let lens = line([(36, 20), (44, 15), (44, 34), (36, 29)]); lens.close(); fill(lens, 0x48CEF7, 0x0F63BD)
        case "maps":
            fill(rr(5, 7, 38, 34, 6), 0x7FD46F, 0x138A2B)
            flat {
                stroke(line([(5, 30), (22, 22), (43, 27)]), NSColor(white: 1, alpha: 0.65), 3)
                let pin = NSBezierPath(); pin.move(to: NSPoint(x: 26, y: 33))
                pin.curve(to: NSPoint(x: 26, y: 11), controlPoint1: NSPoint(x: 16, y: 22), controlPoint2: NSPoint(x: 17, y: 11))
                pin.curve(to: NSPoint(x: 26, y: 33), controlPoint1: NSPoint(x: 35, y: 11), controlPoint2: NSPoint(x: 36, y: 22))
                c(0xE8453C).setFill(); pin.fill()
                NSColor.white.setFill(); NSBezierPath(ovalIn: NSRect(x: 23, y: 16, width: 6, height: 6)).fill()
            }
        case "disk":
            fill(rr(5, 15, 38, 19, 4), 0xA8B0BA, 0x5D6672)
            flat {
                c(0x6CCB5F).setFill(); NSBezierPath(ovalIn: NSRect(x: 35, y: 26, width: 4, height: 4)).fill()
                NSColor(white: 1, alpha: 0.35).setFill(); NSRect(x: 9, y: 19, width: 22, height: 1.5).fill()
            }
        case "remote":
            fill(rr(5, 8, 38, 26, 4), 0x48CEF7, 0x0F63BD)
            flat { c(0x5D6672).setFill(); NSRect(x: 20, y: 34, width: 8, height: 5).fill(); rr(14, 38, 20, 3, 1.5).fill() }
        case "todo":
            fill(NSBezierPath(ovalIn: NSRect(x: 5, y: 5, width: 38, height: 38)), 0x5FB3FF, 0x2B5FD9)
            flat { stroke(line([(15, 24), (21, 30), (33, 17)]), .white, 3.4) }
        case "weather":
            fill(NSBezierPath(ovalIn: NSRect(x: 8, y: 8, width: 20, height: 20)), 0xFFD76A, 0xF7A928)
            fill(rr(14, 22, 30, 16, 8), 0xFFFFFF, 0xD8E4F0)
        case "clock":
            fill(NSBezierPath(ovalIn: NSRect(x: 5, y: 5, width: 38, height: 38)), 0x48CEF7, 0x0F63BD)
            flat {
                NSColor.white.setFill(); NSBezierPath(ovalIn: NSRect(x: 9, y: 9, width: 30, height: 30)).fill()
                stroke(line([(24, 14), (24, 24), (31, 28)]), c(0x1F1F1F), 2.4)
            }
        default:
            fill(rr(6, 6, 36, 36, 8), 0x9AA3AE, 0x5D6672)
        }
    }

    // MARK: - Shell glyphs

    /// Start button: four rounded tiles with a Fluent blue gradient (generic app-grid motif).
    static func startGlyph(size: CGFloat) -> NSImage {
        if let a = asset("shell", "start") { return a }
        if let logo = WindowsAssets.startLogo {
            // Original Windows 11 logo geometry, filled with the taskbar Start button gradient.
            return NSImage(size: NSSize(width: size, height: size), flipped: false) { r in
                // gradient, then keep it only where the original logo is opaque (alpha mask)
                let inset = r.insetBy(dx: size * 0.05, dy: size * 0.05)
                NSGradient(starting: c(0x2FB6F9), ending: c(0x0A67C9))?.draw(in: inset, angle: -55)
                logo.draw(in: inset, from: .zero, operation: .destinationIn, fraction: 1)
                return true
            }
        }
        return NSImage(size: NSSize(width: size, height: size), flipped: true) { r in
            let gap = size * 0.08, t = (size - gap) / 2, rad = size * 0.09
            let p = NSBezierPath()
            for (x, y) in [(0, 0), (1, 0), (0, 1), (1, 1)] {
                p.append(NSBezierPath(roundedRect: NSRect(x: CGFloat(x) * (t + gap), y: CGFloat(y) * (t + gap), width: t, height: t), xRadius: rad, yRadius: rad))
            }
            NSGradient(starting: c(0x4FD3FF), ending: c(0x0A6CD8))?.draw(in: p, angle: 60)
            _ = r; return true
        }
    }

    /// Task View: a filled window in front of an outlined one.
    static func taskViewGlyph(size: CGFloat, color: NSColor) -> NSImage {
        if let a = asset("shell", Theme.isDark ? "taskview-dark" : "taskview") ?? asset("shell", "taskview") { return a }
        if let g = WindowsAssets.glyph(.taskView, size: size, color: color) { return g }
        return NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
            let s = size / 20
            let back = NSBezierPath(roundedRect: NSRect(x: 2 * s, y: 3 * s, width: 12 * s, height: 10 * s), xRadius: 2 * s, yRadius: 2 * s)
            back.lineWidth = 1.4 * s; color.setStroke(); back.stroke()
            let front = NSBezierPath(roundedRect: NSRect(x: 6 * s, y: 7 * s, width: 12 * s, height: 10 * s), xRadius: 2 * s, yRadius: 2 * s)
            (Theme.isDark ? NSColor(white: 0.13, alpha: 1) : NSColor(white: 0.95, alpha: 1)).setFill(); front.fill()
            front.lineWidth = 1.4 * s; color.setStroke(); front.stroke()
            return true
        }
    }
}
