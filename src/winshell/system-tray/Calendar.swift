import AppKit

/// Clock flyout: Windows 11 calendar month view.
final class CalendarController {
    private let panel = FlyoutPanel(size: NSSize(width: 334, height: 392))
    private let grid = MonthGrid()
    private let header = makeLabel("", 14, .semibold)
    private let title = makeLabel("", 13, .semibold)

    init() {
        let c = panel.content
        header.frame = NSRect(x: 16, y: 14, width: 300, height: 20)
        let sep = NSView(frame: NSRect(x: 0, y: 48, width: 334, height: 1)); sep.wantsLayer = true
        sep.layer?.backgroundColor = Theme.stroke.cgColor
        title.frame = NSRect(x: 20, y: 62, width: 200, height: 20)
        let up = HoverGlyph(symbol: "chevron.up", size: 11), down = HoverGlyph(symbol: "chevron.down", size: 11)
        up.frame = NSRect(x: 334 - 82, y: 56, width: 32, height: 32)
        down.frame = NSRect(x: 334 - 46, y: 56, width: 32, height: 32)
        up.onClick = { [weak self] in self?.shift(-1) }
        down.onClick = { [weak self] in self?.shift(1) }
        grid.frame = NSRect(x: 12, y: 96, width: 310, height: 284)
        [header, sep, title, up, down, grid].forEach(c.addSubview)
    }

    private func shift(_ m: Int) {
        grid.month = Calendar.current.date(byAdding: .month, value: m, to: grid.month)!
        refreshTitle()
    }
    private func refreshTitle() {
        let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        title.stringValue = f.string(from: grid.month); title.textColor = Theme.text
    }

    func toggle(on screen: NSScreen, rightEdge: CGFloat) {
        if panel.isVisible { panel.dismiss(); return }
        if panel.recentlyDismissed { return }
        Shell.dismissFlyouts(except: panel)
        let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("EEEE d MMMM")
        header.stringValue = f.string(from: Date()); header.textColor = Theme.text
        grid.month = Date()
        refreshTitle()
        panel.present(on: screen, x: rightEdge - 334 - 12)
    }
    var flyout: FlyoutPanel { panel }
}

final class MonthGrid: NSView {
    var month = Date() { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let cal = Calendar.current
        let cw = bounds.width / 7, ch: CGFloat = 40
        let ps = NSMutableParagraphStyle(); ps.alignment = .center
        let syms = cal.veryShortStandaloneWeekdaySymbols
        for i in 0..<7 {
            let s = syms[(i + cal.firstWeekday - 1) % 7]
            (s as NSString).draw(in: NSRect(x: CGFloat(i) * cw, y: 8, width: cw, height: 18),
                                 withAttributes: [.font: Theme.font(12, .medium), .foregroundColor: Theme.text, .paragraphStyle: ps])
        }
        let comps = cal.dateComponents([.year, .month], from: month)
        let first = cal.date(from: comps)!
        let lead = (cal.component(.weekday, from: first) - cal.firstWeekday + 7) % 7
        let start = cal.date(byAdding: .day, value: -lead, to: first)!
        for i in 0..<42 {
            let d = cal.date(byAdding: .day, value: i, to: start)!
            let r = NSRect(x: CGFloat(i % 7) * cw, y: 34 + CGFloat(i / 7) * ch, width: cw, height: ch)
            let inMonth = cal.component(.month, from: d) == comps.month
            let today = cal.isDateInToday(d)
            var color = inMonth ? Theme.text : Theme.secondaryText.withAlphaComponent(0.45)
            if today {
                Theme.accent.setFill()
                NSBezierPath(ovalIn: NSRect(x: r.midX - 17, y: r.midY - 17, width: 34, height: 34)).fill()
                color = Theme.isDark ? .black : .white
            }
            ("\(cal.component(.day, from: d))" as NSString).draw(in: NSRect(x: r.minX, y: r.midY - 9, width: r.width, height: 18),
                                withAttributes: [.font: Theme.font(13, today ? .semibold : .regular), .foregroundColor: color, .paragraphStyle: ps])
        }
    }
}
