// This same probe is compiled against the unmodified source and the completed app.
// It exercises the real rendering APIs, including fonts, Fluent glyphs and icon decoding.
import AppKit

enum VisualResourceProbe {
    static func render(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for dark in [false, true] {
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1000, pixelsHigh: 520,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            let context = NSGraphicsContext(bitmapImageRep: bitmap)!
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = context
            (dark ? NSColor(white: 0.13, alpha: 1) : NSColor(white: 0.96, alpha: 1)).setFill()
            NSRect(x: 0, y: 0, width: 1000, height: 520).fill()
            let color: NSColor = dark ? .white : .black
            for (index, size) in [CGFloat(10), 14, 20, 28].enumerated() {
                ("WinShell · File Explorer · Start · Settings · Aa 012345" as NSString).draw(
                    at: NSPoint(x: 20, y: 470 - CGFloat(index) * 45),
                    withAttributes: [.font: Theme.font(size), .foregroundColor: color])
            }
            let images: [NSImage?] = [IconTheme.startGlyph(size: 32),
                IconTheme.taskViewGlyph(size: 32, color: color), WindowsAssets.arrowCursor?.image,
                WindowsAssets.linkCursor?.image] + ["explorer/ICO_MYCOMPUTER", "SystemSettings/10", "web/Terminal",
                "web/Calculator", "imageres/4", "imageres/109", "settings/home", "settings/system",
                "settings/network", "settings/bluetooth", "settings/dev-laptop"].map { WindowsAssets.icon($0) }
            for (index, image) in images.enumerated() {
                image?.draw(in: NSRect(x: 20 + CGFloat(index % 10) * 94, y: 235 - CGFloat(index / 10) * 65, width: 40, height: 40))
            }
            let glyphs: [WindowsAssets.Glyph] = [.search, .wifi, .ethernet, .volume0, .volume1, .volume2, .volume3,
                .mute, .power, .settings, .bluetooth, .brightness, .moon, .accessibility, .bell, .battery0, .batteryCharging0]
            for (index, glyph) in glyphs.enumerated() {
                WindowsAssets.glyph(glyph, size: 24, color: color)?.draw(in:
                    NSRect(x: 20 + CGFloat(index) * 55, y: 100, width: 24, height: 24))
            }
            for (index, isDark) in [false, true].enumerated() {
                if let wallpaper = WindowsAssets.wallpaper(dark: isDark), let image = NSImage(contentsOf: wallpaper) {
                    image.draw(in: NSRect(x: 20 + CGFloat(index) * 180, y: 10, width: 160, height: 80))
                }
            }
            NSGraphicsContext.restoreGraphicsState()
            let png = bitmap.representation(using: .png, properties: [:])!
            try png.write(to: directory.appendingPathComponent(dark ? "resources-dark.png" : "resources-light.png"))
        }
    }
}
