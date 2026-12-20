import AppKit

/// Windows 11 window frame for WinShell's own apps (File Explorer, …): caption buttons on the
/// right (46 px wide, Segoe Fluent chrome glyphs, red close hover), a custom title area that
/// drags/double-click-maximizes, and Windows maximize semantics (fill the work area above the
/// taskbar). macOS traffic lights are hidden.
enum Fluent {
    static func color(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
    }
    static var dark: Bool { Theme.isDark }
    // Explorer surfaces (Windows 11 24H2 measured values)
    static var titleStrip: NSColor { dark ? color(0x202020) : color(0xEEF4F9) }
    static var toolbar: NSColor { dark ? color(0x2C2C2C) : color(0xF9F9F9) }
    static var content: NSColor { dark ? color(0x191919) : color(0xFFFFFF) }
    static var divider: NSColor { dark ? color(0x1D1D1D) : color(0xE5E5E5) }
    static var field: NSColor { dark ? color(0xFFFFFF, 0.06) : color(0xFFFFFF) }
    static var fieldStroke: NSColor { dark ? color(0xFFFFFF, 0.08) : color(0x000000, 0.08) }
    static var hover: NSColor { dark ? color(0xFFFFFF, 0.06) : color(0x000000, 0.04) }
    static var pressed: NSColor { dark ? color(0xFFFFFF, 0.04) : color(0x000000, 0.025) }
    static var rowHover: NSColor { dark ? color(0xFFFFFF, 0.06) : color(0xE5F3FF) }
    static var rowSelected: NSColor { dark ? color(0xFFFFFF, 0.11) : color(0xCCE8FF) }
    static var rowSelectedHover: NSColor { dark ? color(0xFFFFFF, 0.14) : color(0xB8DFFF) }
    static var text: NSColor { dark ? .white : color(0x1A1A1A) }
    static var secondary: NSColor { dark ? color(0xFFFFFF, 0.62) : color(0x000000, 0.6) }
    static var disabled: NSColor { dark ? color(0xFFFFFF, 0.36) : color(0x000000, 0.36) }

    static func glyph(_ code: UInt32, _ size: CGFloat = 16, _ color: NSColor? = nil) -> NSImage? {
        WindowsAssets.glyph(code, size: size, color: color ?? text)
    }
    /// Draws a glyph centered in `r` (the text-based glyph image keeps its own metrics).
    static func drawGlyph(_ code: UInt32, in r: NSRect, size: CGFloat = 16, color: NSColor? = nil) {
        guard let g = glyph(code, size, color ?? text) else { return }
        g.draw(in: NSRect(x: r.midX - g.size.width / 2, y: r.midY - g.size.height / 2, width: g.size.width, height: g.size.height),
               from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

/// A flat, square-ish Windows button: optional glyph, optional text, optional dropdown chevron.
class FluentButton: NSView {
    var glyph: UInt32?
    var title: String?
    var chevron = false
    var isEnabled = true { didSet { needsDisplay = true } }
    var radius: CGFloat = 4
    var glyphSize: CGFloat = 16
    var onClick: ((FluentButton) -> Void)?
    private var hovered = false { didSet { needsDisplay = true } }
    private var pressed = false { didSet { needsDisplay = true } }

    init(glyph: UInt32? = nil, title: String? = nil, chevron: Bool = false, tip: String? = nil, onClick: ((FluentButton) -> Void)? = nil) {
        self.glyph = glyph; self.title = title; self.chevron = chevron; self.onClick = onClick
        super.init(frame: .zero)
        toolTip = tip ?? title
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect, .cursorUpdate], owner: self))
    }
    override func cursorUpdate(with event: NSEvent) { (WindowsAssets.arrowCursor ?? .arrow).set() }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false; pressed = false }
    override func mouseDown(with event: NSEvent) { if isEnabled { pressed = true } }
    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        pressed = false
        if inside && isEnabled { onClick?(self) }
    }

    var fittingWidth: CGFloat {
        var w: CGFloat = 0
        if glyph != nil { w += glyphSize }
        if let t = title { w += (w > 0 ? 8 : 0) + (t as NSString).size(withAttributes: [.font: Theme.font(12)]).width }
        if chevron { w += 8 + 12 }
        return title == nil && !chevron ? 40 : ceil(w + 24)
    }

    func fill() -> NSColor? { !isEnabled ? nil : pressed ? Fluent.pressed : hovered ? Fluent.hover : nil }

    override func draw(_ dirtyRect: NSRect) {
        if let f = fill() { f.setFill(); NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill() }
        let fg = isEnabled ? (pressed ? Fluent.secondary : Fluent.text) : Fluent.disabled
        let font = Theme.font(12)
        let tw = title.map { ($0 as NSString).size(withAttributes: [.font: font]).width } ?? 0
        var content: CGFloat = (glyph != nil ? glyphSize : 0) + (title != nil ? (glyph != nil ? 8 : 0) + tw : 0) + (chevron ? 20 : 0)
        if title == nil && !chevron { content = glyphSize }
        var x = (bounds.width - content) / 2
        if let g = glyph {
            Fluent.drawGlyph(g, in: NSRect(x: x, y: 0, width: glyphSize, height: bounds.height), size: glyphSize, color: fg)
            x += glyphSize + (title != nil ? 8 : 0)
        }
        if let t = title {
            let a: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: fg]
            let h = (t as NSString).size(withAttributes: a).height
            (t as NSString).draw(at: NSPoint(x: x, y: (bounds.height - h) / 2), withAttributes: a)
            x += tw
        }
        if chevron { Fluent.drawGlyph(0xE70D, in: NSRect(x: x + 8, y: 0, width: 12, height: bounds.height), size: 10, color: fg) }
    }
}

/// Caption button (minimize / maximize-restore / close).
final class CaptionButton: FluentButton {
    enum Kind { case minimize, maximize, close }
    let kind: Kind
    init(_ kind: Kind, onClick: @escaping (FluentButton) -> Void) {
        self.kind = kind
        super.init(glyph: kind == .minimize ? 0xE921 : kind == .maximize ? 0xE922 : 0xE8BB,
                   tip: kind == .minimize ? "Minimize" : kind == .maximize ? "Maximize" : "Close", onClick: onClick)
        radius = 0; glyphSize = 10
    }
    required init?(coder: NSCoder) { fatalError() }
    private var hot = false
    override func mouseEntered(with event: NSEvent) { hot = true; super.mouseEntered(with: event) }
    override func mouseExited(with event: NSEvent) { hot = false; super.mouseExited(with: event) }
    override func fill() -> NSColor? {
        guard kind == .close, hot else { return super.fill() }
        return Fluent.color(0xC42B1C) // Windows close-button red
    }
    override func draw(_ dirtyRect: NSRect) {
        if let f = fill() { f.setFill(); bounds.fill() }
        let fg: NSColor = (kind == .close && hot) ? .white : (window?.isKeyWindow ?? true) ? Fluent.text : Fluent.disabled
        Fluent.drawGlyph(glyph ?? 0, in: bounds, size: 10, color: fg)
    }
}

/// Empty title-bar space: drags the window, double-click toggles maximize.
final class TitleDragView: NSView {
    var onDoubleClick: (() -> Void)?
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { onDoubleClick?(); return }
        window?.performDrag(with: event)
    }
}

class Win11Window: NSWindow {
    private var restoreFrame: NSRect?
    var isWinMaximized: Bool { restoreFrame != nil }
    var onMaximizeChange: (() -> Void)?

    init(size: NSSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        isReleasedWhenClosed = false
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { standardWindowButton(b)?.isHidden = true }
        minSize = NSSize(width: 520, height: 360)
        collectionBehavior = [.managed, .fullScreenNone]
        backgroundColor = Fluent.titleStrip
    }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    /// Work area: the screen minus the WinShell taskbar (and the menu bar if it is shown).
    var workArea: NSRect {
        let s = screen ?? NSScreen.main!
        var r = s.frame
        r.origin.y += Theme.taskbarHeight; r.size.height -= Theme.taskbarHeight
        r.size.height = min(r.height, s.visibleFrame.maxY - r.minY)
        return r
    }
    func toggleMaximize() {
        if let r = restoreFrame { restoreFrame = nil; setFrame(r, display: true, animate: true) }
        else { restoreFrame = frame; setFrame(workArea, display: true, animate: true) }
        onMaximizeChange?()
    }
    override func performZoom(_ sender: Any?) { toggleMaximize() }

    func center(on screen: NSScreen?) {
        let s = screen ?? NSScreen.main!
        let wa = NSRect(x: s.frame.minX, y: s.frame.minY + Theme.taskbarHeight, width: s.frame.width, height: s.frame.height - Theme.taskbarHeight)
        var f = frame
        f.size.width = min(f.width, wa.width - 40); f.size.height = min(f.height, wa.height - 40)
        f.origin = NSPoint(x: wa.midX - f.width / 2, y: wa.midY - f.height / 2)
        setFrame(f, display: false)
    }
}
