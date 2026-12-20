import AppKit

/// WinUI controls used by Settings (Windows 11 metrics).
enum SFont {
    static var body: NSFont { Theme.font(14) }
    static var caption: NSFont { Theme.font(12) }
    static var title: NSFont { Theme.font(28, .semibold) }
    static var subtitle: NSFont { Theme.font(20, .semibold) }
    static var strong: NSFont { Theme.font(14, .semibold) }
}

extension Fluent {
    /// Card / "layer" fill in Settings.
    static var card: NSColor { dark ? color(0xFFFFFF, 0.05) : color(0xFFFFFF, 0.7) }
    static var cardStroke: NSColor { dark ? color(0x000000, 0.1) : color(0x000000, 0.06) }
    static var mica: NSColor { dark ? color(0x202020) : color(0xF3F3F3) }
    static var control: NSColor { dark ? color(0xFFFFFF, 0.061) : color(0xFFFFFF, 0.7) }
    static var controlHover: NSColor { dark ? color(0xFFFFFF, 0.084) : color(0xF9F9F9, 0.5) }
    static var controlStroke: NSColor { dark ? color(0xFFFFFF, 0.093) : color(0x000000, 0.0578) }
    static var accentText: NSColor { dark ? color(0x99EBFF) : color(0x003E92) }
}

/// Windows 11 toggle switch with the "On"/"Off" label on its left.
final class ToggleSwitch: NSView {
    var isOn: Bool { didSet { needsDisplay = true } }
    var onChange: ((Bool) -> Void)?
    var showsLabel = true
    private var hovered = false { didSet { needsDisplay = true } }
    private var pressed = false { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    init(_ on: Bool, onChange: ((Bool) -> Void)? = nil) { isOn = on; self.onChange = onChange; super.init(frame: NSRect(x: 0, y: 0, width: 84, height: 20)) }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func mouseDown(with event: NSEvent) { pressed = true }
    override func mouseUp(with event: NSEvent) {
        pressed = false
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        isOn.toggle(); onChange?(isOn)
    }
    override func draw(_ dirtyRect: NSRect) {
        let track = NSRect(x: bounds.width - 40, y: (bounds.height - 20) / 2, width: 40, height: 20)
        if showsLabel {
            let s = isOn ? "On" : "Off"
            let a: [NSAttributedString.Key: Any] = [.font: SFont.body, .foregroundColor: Fluent.text]
            let sz = (s as NSString).size(withAttributes: a)
            (s as NSString).draw(at: NSPoint(x: track.minX - 12 - sz.width, y: (bounds.height - sz.height) / 2), withAttributes: a)
        }
        let p = NSBezierPath(roundedRect: track.insetBy(dx: 0.5, dy: 0.5), xRadius: 9.5, yRadius: 9.5)
        let knobD: CGFloat = pressed ? 14 : hovered ? 14 : 12
        let knobW: CGFloat = pressed ? 17 : knobD
        if isOn {
            (hovered ? Theme.accent.blended(withFraction: 0.1, of: .white)! : Theme.accent).setFill(); p.fill()
            (Fluent.dark ? NSColor.black : NSColor.white).setFill()
            NSBezierPath(roundedRect: NSRect(x: track.maxX - 4 - knobW, y: track.midY - knobD / 2, width: knobW, height: knobD), xRadius: knobD / 2, yRadius: knobD / 2).fill()
        } else {
            (hovered ? Fluent.controlHover : Fluent.control).setFill(); p.fill()
            Fluent.secondary.setStroke(); p.lineWidth = 1; p.stroke()
            Fluent.secondary.setFill()
            NSBezierPath(roundedRect: NSRect(x: track.minX + 4, y: track.midY - knobD / 2, width: knobW, height: knobD), xRadius: knobD / 2, yRadius: knobD / 2).fill()
        }
    }
}

/// Standard (or accent) WinUI button.
final class PushButton: FluentButton {
    var accent = false
    init(_ title: String, accent: Bool = false, action: @escaping () -> Void) {
        super.init(title: title, onClick: { _ in action() })
        self.accent = accent
    }
    required init?(coder: NSCoder) { fatalError() }
    override var fittingWidth: CGFloat { max(120, ceil(((title ?? "") as NSString).size(withAttributes: [.font: SFont.body]).width) + 24) }
    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 0.5, dy: 0.5)
        let p = NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4)
        (accent ? (fill() != nil ? Theme.accent.blended(withFraction: 0.1, of: .white)! : Theme.accent) : (fill() != nil ? Fluent.controlHover : Fluent.control)).setFill(); p.fill()
        if !accent { Fluent.controlStroke.setStroke(); p.lineWidth = 1; p.stroke() }
        let fg: NSColor = accent ? (Fluent.dark ? .black : .white) : Fluent.text
        let a: [NSAttributedString.Key: Any] = [.font: SFont.body, .foregroundColor: isEnabled ? fg : Fluent.disabled]
        let t = (title ?? "") as NSString, s = t.size(withAttributes: a)
        t.draw(at: NSPoint(x: (bounds.width - s.width) / 2, y: (bounds.height - s.height) / 2), withAttributes: a)
    }
}

/// WinUI ComboBox: shows the selection, opens a menu of options.
final class ComboBox: FluentButton {
    var options: [String]
    var selected: Int { didSet { title = options.indices.contains(selected) ? options[selected] : ""; needsDisplay = true } }
    var onSelect: ((Int) -> Void)?
    init(_ options: [String], selected: Int, onSelect: @escaping (Int) -> Void) {
        self.options = options; self.selected = selected; self.onSelect = onSelect
        super.init(title: options.indices.contains(selected) ? options[selected] : "")
        onClick = { [weak self] b in self?.popup(b) }
    }
    required init?(coder: NSCoder) { fatalError() }
    override var fittingWidth: CGFloat {
        max(160, (options.map { ($0 as NSString).size(withAttributes: [.font: SFont.body]).width }.max() ?? 0) + 52)
    }
    private func popup(_ b: NSView) {
        let m = NSMenu()
        for (i, o) in options.enumerated() {
            let it = ClosureItem(o) { [weak self] in self?.selected = i; self?.onSelect?(i) }
            it.state = i == selected ? .on : .off; m.addItem(it)
        }
        themed(m).popUp(positioning: m.items[safe: selected], at: NSPoint(x: 0, y: 2), in: self)
    }
    override func draw(_ dirtyRect: NSRect) {
        let p = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
        (fill() != nil ? Fluent.controlHover : Fluent.control).setFill(); p.fill()
        Fluent.controlStroke.setStroke(); p.lineWidth = 1; p.stroke()
        let a: [NSAttributedString.Key: Any] = [.font: SFont.body, .foregroundColor: Fluent.text]
        let t = (title ?? "") as NSString, s = t.size(withAttributes: a)
        t.draw(at: NSPoint(x: 12, y: (bounds.height - s.height) / 2), withAttributes: a)
        Fluent.drawGlyph(0xE70D, in: NSRect(x: bounds.width - 32, y: 0, width: 24, height: bounds.height), size: 12, color: Fluent.secondary)
    }
}

extension Array { subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil } }

/// One Settings card row: icon, title, description, trailing control; optionally clickable.
final class SettingsCard: NSView {
    let icon: NSImage?, glyph: UInt32?, title: String, subtitle: String?
    let trailing: NSView?
    var action: (() -> Void)?
    var chevron: UInt32? // E76C (navigate) or E8A7 (opens elsewhere)
    var topRadius = true, bottomRadius = true
    private var hovered = false { didSet { needsDisplay = true } }
    private var pressed = false { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }

    init(icon: NSImage? = nil, glyph: UInt32? = nil, title: String, subtitle: String? = nil, trailing: NSView? = nil, chevron: UInt32? = nil, action: (() -> Void)? = nil) {
        self.icon = icon; self.glyph = glyph; self.title = title; self.subtitle = subtitle
        self.trailing = trailing; self.chevron = chevron; self.action = action
        super.init(frame: .zero)
        if let t = trailing { addSubview(t) }
    }
    required init?(coder: NSCoder) { fatalError() }
    var preferredHeight: CGFloat { subtitle == nil ? 52 : 68 }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea)
        if action != nil { addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)) }
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false; pressed = false }
    override func mouseDown(with event: NSEvent) { if action != nil { pressed = true } }
    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        pressed = false
        if inside { action?() }
    }
    override func layout() {
        super.layout()
        guard let t = trailing else { return }
        let w = (t as? FluentButton)?.fittingWidth ?? t.frame.width
        let h = t is ToggleSwitch ? 20 : (t is FluentButton ? 32 : t.frame.height)
        let right = bounds.width - 16 - (chevron != nil ? 32 : 0)
        t.frame = NSRect(x: right - w, y: (bounds.height - h) / 2, width: w, height: h)
    }
    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 0.5, dy: 0.5)
        let p = NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4)
        (pressed ? Fluent.card.withAlphaComponent(Fluent.card.alphaComponent * 0.6) : hovered ? Fluent.controlHover : Fluent.card).setFill(); p.fill()
        Fluent.cardStroke.setStroke(); p.lineWidth = 1; p.stroke()
        var x: CGFloat = 16
        if let icon {
            icon.draw(in: NSRect(x: x, y: (bounds.height - 20) / 2, width: 20, height: 20), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
            x += 20 + 16
        } else if let glyph {
            Fluent.drawGlyph(glyph, in: NSRect(x: x, y: 0, width: 20, height: bounds.height), size: 18)
            x += 20 + 16
        }
        let tw = bounds.width - x - 16 - (trailing.map { (($0 as? FluentButton)?.fittingWidth ?? $0.frame.width) + 16 } ?? 0) - (chevron != nil ? 32 : 0)
        let para = NSMutableParagraphStyle(); para.lineBreakMode = .byTruncatingTail
        let ta: [NSAttributedString.Key: Any] = [.font: SFont.body, .foregroundColor: Fluent.text, .paragraphStyle: para]
        let th = (title as NSString).size(withAttributes: ta).height
        if let subtitle {
            let sa: [NSAttributedString.Key: Any] = [.font: SFont.caption, .foregroundColor: Fluent.secondary, .paragraphStyle: para]
            let sh = (subtitle as NSString).size(withAttributes: sa).height
            let top = (bounds.height - th - sh - 1) / 2
            (title as NSString).draw(in: NSRect(x: x, y: top, width: tw, height: th), withAttributes: ta)
            (subtitle as NSString).draw(in: NSRect(x: x, y: top + th + 1, width: tw, height: sh), withAttributes: sa)
        } else {
            (title as NSString).draw(in: NSRect(x: x, y: (bounds.height - th) / 2, width: tw, height: th), withAttributes: ta)
        }
        if let c = chevron { Fluent.drawGlyph(c, in: NSRect(x: bounds.width - 40, y: 0, width: 24, height: bounds.height), size: 12) }
    }
}

/// Plain label view (wrapping) for page text.
func settingsText(_ s: String, font: NSFont = SFont.body, color: NSColor = Fluent.text) -> NSTextField {
    let t = NSTextField(wrappingLabelWithString: s)
    t.font = font; t.textColor = color; t.isSelectable = false
    return t
}

/// Horizontal slider with a value label (Settings style).
final class SettingsSlider: NSView {
    let slider = WinSlider()
    override var isFlipped: Bool { true }
    init(value: Float, onChange: @escaping (Float) -> Void) {
        super.init(frame: NSRect(x: 0, y: 0, width: 240, height: 32))
        slider.value = value
        slider.onChange = { v in onChange(v) }
        addSubview(slider)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() { super.layout(); slider.frame = bounds }
}
