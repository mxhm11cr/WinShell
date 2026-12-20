import AppKit

/// Windows 11 design tokens (measured in effective pixels at 100% scale; 1 epx = 1 pt here).
enum Theme {
    static var isDark: Bool {
        NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }
    static var appearance: NSAppearance { NSAppearance(named: isDark ? .darkAqua : .aqua)! }

    // Metrics
    static let taskbarHeight: CGFloat = 48
    static let taskButton = NSSize(width: 44, height: 40)
    static let taskIcon: CGFloat = 24
    static let controlRadius: CGFloat = 4
    static let overlayRadius: CGFloat = 8
    static let flyoutGap: CGFloat = 12

    // Colors
    static var accent: NSColor {
        if let h = UserDefaults.standard.string(forKey: "accentColor"), let v = UInt32(h, radix: 16) {
            let c = NSColor(srgbRed: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
            return isDark ? c.blended(withFraction: 0.35, of: .white)! : c // Windows uses a lighter accent shade in dark mode
        }
        return accentDefault
    }
    static var accentDefault: NSColor { isDark ? NSColor(srgbRed: 0.30, green: 0.69, blue: 1.0, alpha: 1) : NSColor(srgbRed: 0.0, green: 0.37, blue: 0.72, alpha: 1) }
    static var taskbarTint: NSColor { isDark ? NSColor(srgbRed: 0.11, green: 0.11, blue: 0.11, alpha: 0.84) : NSColor(srgbRed: 0.93, green: 0.94, blue: 0.95, alpha: 0.84) }
    static var flyoutTint: NSColor { isDark ? NSColor(srgbRed: 0.17, green: 0.17, blue: 0.17, alpha: 0.88) : NSColor(srgbRed: 0.95, green: 0.95, blue: 0.95, alpha: 0.90) }
    static var flyoutFooter: NSColor { isDark ? NSColor(white: 0, alpha: 0.18) : NSColor(white: 0, alpha: 0.035) }
    static var hover: NSColor { isDark ? NSColor(white: 1, alpha: 0.065) : NSColor(white: 0, alpha: 0.045) }
    static var pressed: NSColor { isDark ? NSColor(white: 1, alpha: 0.04) : NSColor(white: 0, alpha: 0.025) }
    static var activeFill: NSColor { isDark ? NSColor(white: 1, alpha: 0.085) : NSColor(white: 1, alpha: 0.7) }
    static var stroke: NSColor { isDark ? NSColor(white: 1, alpha: 0.08) : NSColor(white: 0, alpha: 0.07) }
    static var text: NSColor { isDark ? .white : NSColor(white: 0.1, alpha: 1) }
    static var secondaryText: NSColor { isDark ? NSColor(white: 1, alpha: 0.62) : NSColor(white: 0, alpha: 0.6) }
    static var indicatorIdle: NSColor { isDark ? NSColor(white: 1, alpha: 0.55) : NSColor(white: 0, alpha: 0.45) }
    static var fieldFill: NSColor { isDark ? NSColor(white: 1, alpha: 0.06) : NSColor(white: 1, alpha: 0.75) }

    /// Uses Segoe UI Variable / Segoe UI if the user has installed it (e.g. from their own
    /// Windows copy into ~/Library/Fonts); otherwise the system font. Nothing is bundled.
    static let windowsFontFamily: String? = {
        let families = NSFontManager.shared.availableFontFamilies
        return ["Segoe UI Variable", "Segoe UI Variable Text", "Segoe UI"].first(where: families.contains)
    }()
    static func font(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        // Original Segoe UI Variable: Windows uses the Small optical size below 11 epx,
        // Text for body copy and Display from 20 epx.
        let opt = size < 11 ? "Small" : size >= 20 ? "Display" : "Text"
        let w = weight.rawValue >= NSFont.Weight.bold.rawValue ? "Bold"
            : weight.rawValue >= NSFont.Weight.medium.rawValue ? "Semibold"
            : weight.rawValue <= NSFont.Weight.light.rawValue ? "Light" : "Regular"
        let name = (w == "Regular" && opt == "Text") ? "SegoeUIVariable" : "SegoeUIVariable_\(w)-\(opt)"
        if let f = NSFont(name: name, size: size) { return f }
        if let fam = windowsFontFamily {
            let traits: [NSFontDescriptor.TraitKey: Any] = [.weight: weight]
            let d = NSFontDescriptor(fontAttributes: [.family: fam, .traits: traits])
            if let f = NSFont(descriptor: d, size: size) { return f }
        }
        return NSFont.systemFont(ofSize: size, weight: weight)
    }
    /// SF Symbol names used by the shell, mapped to the original Segoe Fluent Icons glyph
    /// Windows 11 uses for the same control.
    static let fluentMap: [String: UInt32] = [
        "magnifyingglass": 0xE721, "wifi": 0xE701, "wifi.slash": 0xEB55, "wifi.exclamationmark": 0xE871,
        "speaker.slash": 0xE74F, "speaker.wave.1": 0xE993, "speaker.wave.2": 0xE994, "speaker.wave.3": 0xE995,
        "powerplug": 0xE83E, "power": 0xE7E8, "gearshape": 0xE713, "ellipsis": 0xE712,
        "chevron.up": 0xE70E, "chevron.down": 0xE70D, "chevron.left": 0xE76B, "chevron.right": 0xE76C,
        "sun.max": 0xE706, "moon": 0xE708, "accessibility": 0xE776, "display": 0xE7F4,
        "dot.radiowaves.left.and.right": 0xE702, "arrow.clockwise": 0xE777, "arrow.uturn.backward": 0xE7A7,
        "rectangle.portrait.and.arrow.right": 0xF3B1, "square.grid.2x2.fill": 0xE8A9,
    ]
    static func symbol(_ name: String, _ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSImage? {
        if WindowsAssets.fluentFont {
            let gsize = (size * 1.2).rounded()
            if name.hasPrefix("battery") {
                let b = Battery.status()
                return WindowsAssets.glyph(WindowsAssets.batteryGlyph(percent: b.percent, charging: b.charging || name.contains("bolt")), size: gsize, color: .black)
            }
            if let code = fluentMap[name], let g = WindowsAssets.glyph(code, size: gsize, color: .black) { return g }
        }
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: weight))
    }
}

/// Acrylic/Mica-like material: a behind-window blur plus a tint layer and a 1px stroke.
final class MaterialView: NSView {
    private let fx = NSVisualEffectView()
    private let tint = CALayer()
    var radius: CGFloat { didSet { refresh() } }
    var tintColor: () -> NSColor
    var drawsStroke: Bool

    init(frame: NSRect, radius: CGFloat, stroke: Bool = true, tint: @escaping () -> NSColor) {
        self.radius = radius; self.tintColor = tint; self.drawsStroke = stroke
        super.init(frame: frame)
        wantsLayer = true
        fx.blendingMode = .behindWindow
        fx.state = .active
        fx.autoresizingMask = [.width, .height]
        fx.frame = bounds
        addSubview(fx)
        layer?.addSublayer(self.tint)
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.cursorUpdate, .activeAlways, .inVisibleRect], owner: self))
    }
    override func cursorUpdate(with event: NSEvent) { (WindowsAssets.arrowCursor ?? .arrow).set() }

    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        tint.frame = bounds
        CATransaction.commit()
        fx.maskImage = radius > 0 ? MaterialView.mask(radius) : nil
    }

    func refresh() {
        fx.appearance = Theme.appearance
        fx.material = .hudWindow
        layer?.cornerRadius = radius
        layer?.masksToBounds = radius > 0
        tint.backgroundColor = tintColor().cgColor
        tint.cornerRadius = radius
        layer?.borderWidth = drawsStroke ? 1 : 0
        layer?.borderColor = Theme.stroke.cgColor
        fx.maskImage = radius > 0 ? MaterialView.mask(radius) : nil
        needsLayout = true
    }

    static func mask(_ r: CGFloat) -> NSImage {
        let s = NSSize(width: r * 2 + 1, height: r * 2 + 1)
        let img = NSImage(size: s, flipped: false) { rect in
            NSColor.black.setFill(); NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill(); return true
        }
        img.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        img.resizingMode = .stretch
        return img
    }
}

/// Base for every Windows-style control: hover/pressed fills, click and right-click handlers.
class HoverControl: NSView {
    var onClick: (() -> Void)?
    var onRightClick: ((NSEvent) -> Void)?
    var cornerRadius: CGFloat = Theme.controlRadius
    var isHovered = false { didSet { if oldValue != isHovered { needsDisplay = true; hoverChanged() } } }
    var isPressed = false { didSet { if oldValue != isPressed { needsDisplay = true } } }
    var isSelected = false { didSet { needsDisplay = true } }
    var fillInset = NSEdgeInsets()

    override var isFlipped: Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect, .cursorUpdate], owner: self))
    }
    override func cursorUpdate(with event: NSEvent) { (WindowsAssets.arrowCursor ?? .arrow).set() }
    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false; isPressed = false }
    override func mouseDown(with event: NSEvent) { isPressed = true }
    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        isPressed = false
        if inside { onClick?() }
    }
    override func rightMouseDown(with event: NSEvent) { onRightClick?(event) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    func hoverChanged() {}

    func backgroundFill() -> NSColor? {
        if isPressed { return Theme.pressed }
        if isHovered || isSelected { return Theme.hover }
        return nil
    }
    override func draw(_ dirtyRect: NSRect) {
        if let c = backgroundFill() {
            c.setFill()
            let r = NSRect(x: fillInset.left, y: fillInset.top,
                           width: bounds.width - fillInset.left - fillInset.right,
                           height: bounds.height - fillInset.top - fillInset.bottom)
            NSBezierPath(roundedRect: r, xRadius: cornerRadius, yRadius: cornerRadius).fill()
        }
    }
}

extension NSImage {
    func tinted(_ color: NSColor) -> NSImage {
        let img = self.copy() as! NSImage
        img.lockFocus(); color.set()
        NSRect(origin: .zero, size: img.size).fill(using: .sourceAtop)
        img.unlockFocus(); img.isTemplate = false
        return img
    }
}
