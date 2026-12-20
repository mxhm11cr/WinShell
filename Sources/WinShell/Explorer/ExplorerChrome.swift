import AppKit

// MARK: - Tab strip (title bar with tabs, new-tab button and caption buttons)

final class TabStripView: NSView {
    struct Tab { let title: String; let icon: NSImage? }
    var tabs: [Tab] = [] { didSet { rebuild() } }
    var selected = 0 { didSet { needsDisplay = true; layoutTabs() } }
    var onSelect: ((Int) -> Void)?
    var onClose: ((Int) -> Void)?
    var onNewTab: (() -> Void)?
    var captions: [CaptionButton] = []
    let drag = TitleDragView()
    private var tabViews: [TabItemView] = []
    private let plus = FluentButton(glyph: 0xE710, tip: "Add new tab (⌘T)")
    static let height: CGFloat = 42

    override var isFlipped: Bool { true }
    init() {
        super.init(frame: .zero)
        addSubview(drag)
        plus.glyphSize = 12
        plus.onClick = { [weak self] _ in self?.onNewTab?() }
        addSubview(plus)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func rebuild() {
        tabViews.forEach { $0.removeFromSuperview() }
        tabViews = tabs.enumerated().map { i, t in
            let v = TabItemView(title: t.title, icon: t.icon)
            v.onClick = { [weak self] in self?.onSelect?(i) }
            v.onClose = { [weak self] in self?.onClose?(i) }
            addSubview(v)
            return v
        }
        needsLayout = true; needsDisplay = true
    }

    private var tabWidth: CGFloat {
        let avail = bounds.width - 12 - 40 - CGFloat(captions.count) * 46 - 60
        return max(80, min(240, avail / CGFloat(max(1, tabs.count))))
    }
    private func tabRect(_ i: Int) -> NSRect { NSRect(x: 12 + CGFloat(i) * tabWidth, y: 8, width: tabWidth, height: bounds.height - 8) }

    private func layoutTabs() { for (i, v) in tabViews.enumerated() { v.frame = tabRect(i); v.isSelected = i == selected } }

    override func layout() {
        super.layout()
        drag.frame = bounds
        layoutTabs()
        let afterTabs = tabRect(tabs.count).minX
        plus.frame = NSRect(x: afterTabs + 4, y: 10, width: 32, height: 28)
        var x = bounds.width
        for c in captions.reversed() { x -= 46; c.frame = NSRect(x: x, y: 0, width: 46, height: 32) }
    }

    override func draw(_ dirtyRect: NSRect) {
        Fluent.titleStrip.setFill(); bounds.fill()
        guard tabs.indices.contains(selected) else { return }
        // Selected tab: the toolbar surface rising into the strip, 8 px top radius and the
        // concave bottom "flares" Windows 11 Explorer draws.
        let r = tabRect(selected)
        let p = NSBezierPath()
        p.move(to: NSPoint(x: r.minX - 8, y: r.maxY))
        p.curve(to: NSPoint(x: r.minX, y: r.maxY - 8), controlPoint1: NSPoint(x: r.minX - 2, y: r.maxY), controlPoint2: NSPoint(x: r.minX, y: r.maxY - 2))
        p.line(to: NSPoint(x: r.minX, y: r.minY + 8))
        p.curve(to: NSPoint(x: r.minX + 8, y: r.minY), controlPoint1: NSPoint(x: r.minX, y: r.minY + 2), controlPoint2: NSPoint(x: r.minX + 2, y: r.minY))
        p.line(to: NSPoint(x: r.maxX - 8, y: r.minY))
        p.curve(to: NSPoint(x: r.maxX, y: r.minY + 8), controlPoint1: NSPoint(x: r.maxX - 2, y: r.minY), controlPoint2: NSPoint(x: r.maxX, y: r.minY + 2))
        p.line(to: NSPoint(x: r.maxX, y: r.maxY - 8))
        p.curve(to: NSPoint(x: r.maxX + 8, y: r.maxY), controlPoint1: NSPoint(x: r.maxX, y: r.maxY - 2), controlPoint2: NSPoint(x: r.maxX + 2, y: r.maxY))
        p.close()
        Fluent.toolbar.setFill(); p.fill()
        // separators between unselected tabs
        Fluent.fieldStroke.setFill()
        for i in 1..<max(1, tabs.count) where i != selected && i != selected + 1 {
            NSRect(x: tabRect(i).minX, y: 16, width: 1, height: 16).fill()
        }
    }
}

final class TabItemView: NSView {
    let title: String, icon: NSImage?
    var isSelected = false { didSet { needsDisplay = true } }
    var onClick: (() -> Void)?
    var onClose: (() -> Void)?
    private let close = FluentButton(glyph: 0xE711, tip: "Close tab (⌘W)")
    private var hovered = false { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    init(title: String, icon: NSImage?) {
        self.title = title; self.icon = icon
        super.init(frame: .zero)
        toolTip = title
        close.glyphSize = 10
        close.onClick = { [weak self] _ in self?.onClose?() }
        addSubview(close)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func otherMouseUp(with event: NSEvent) { if event.buttonNumber == 2 { onClose?() } }
    override func layout() { super.layout(); close.frame = NSRect(x: bounds.width - 32, y: (bounds.height - 24) / 2, width: 24, height: 24) }
    override func draw(_ dirtyRect: NSRect) {
        if hovered && !isSelected {
            Fluent.hover.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2).offsetBy(dx: 0, dy: -1), xRadius: 6, yRadius: 6).fill()
        }
        icon?.draw(in: NSRect(x: 12, y: (bounds.height - 16) / 2, width: 16, height: 16), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        let a: [NSAttributedString.Key: Any] = [.font: Theme.font(12), .foregroundColor: Fluent.text,
                                                .paragraphStyle: { let p = NSMutableParagraphStyle(); p.lineBreakMode = .byTruncatingTail; return p }()]
        let h = (title as NSString).size(withAttributes: a).height
        (title as NSString).draw(in: NSRect(x: 36, y: (bounds.height - h) / 2, width: bounds.width - 36 - 36, height: h), withAttributes: a)
    }
}

// MARK: - Address bar: back / forward / up / refresh, breadcrumb, search

final class AddressBarView: NSView, NSTextFieldDelegate {
    let back = FluentButton(glyph: 0xE72B, tip: "Back (⌘[)")
    let forward = FluentButton(glyph: 0xE72A, tip: "Forward (⌘])")
    let up = FluentButton(glyph: 0xE74A, tip: "Up to parent folder (⌘↑)")
    let refresh = FluentButton(glyph: 0xE72C, tip: "Refresh (⌘R)")
    let crumbs = BreadcrumbView()
    let search = SearchFieldView()
    override var isFlipped: Bool { true }
    init() {
        super.init(frame: .zero)
        [back, forward, up, refresh, crumbs, search].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        var x: CGFloat = 8
        for b in [back, forward, up, refresh] { b.frame = NSRect(x: x, y: 8, width: 36, height: 32); x += 38 }
        let sw = min(280, max(160, bounds.width * 0.22))
        search.frame = NSRect(x: bounds.width - 12 - sw, y: 8, width: sw, height: 32)
        crumbs.frame = NSRect(x: x + 4, y: 8, width: search.frame.minX - 8 - x - 4, height: 32)
    }
    override func draw(_ dirtyRect: NSRect) { Fluent.toolbar.setFill(); bounds.fill() }
}

final class BreadcrumbView: NSView, NSTextFieldDelegate {
    var onNavigate: ((Location) -> Void)?
    var onTypedPath: ((String) -> Void)?
    private var segments: [(String, Location)] = []
    private var icon: NSImage?
    private var views: [NSView] = []
    private let editor = NSTextField()
    private var editing = false
    override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        editor.isBordered = false; editor.drawsBackground = false; editor.focusRingType = .none
        editor.font = Theme.font(12); editor.isHidden = true; editor.delegate = self
        editor.cell?.isScrollable = true; editor.cell?.wraps = false
        addSubview(editor)
    }
    required init?(coder: NSCoder) { fatalError() }

    func set(_ loc: Location) {
        icon = loc.icon
        switch loc {
        case .home: segments = [("Home", .home)]
        case .thisPC: segments = [("This PC", .thisPC)]
        case .folder(let u): segments = KnownFolders.breadcrumb(u)
        case .search(_, let q): segments = [("Search Results", loc)]; _ = q
        }
        editor.stringValue = loc.folderURL?.path ?? loc.title
        endEditing()
        rebuild()
    }

    private func rebuild() {
        views.forEach { $0.removeFromSuperview() }; views = []
        for (i, s) in segments.enumerated() {
            let chev = FluentButton(glyph: 0xE76C, tip: "Show subfolders"); chev.glyphSize = 8
            let loc = s.1
            chev.onClick = { [weak self] b in self?.subfolderMenu(of: loc, from: b) }
            let b = FluentButton(title: s.0); b.onClick = { [weak self] _ in self?.onNavigate?(loc) }
            if i == segments.count - 1 { b.toolTip = nil }
            views += [chev, b]
        }
        views.forEach(addSubview)
        needsLayout = true; needsDisplay = true
    }

    override func layout() {
        super.layout()
        editor.frame = NSRect(x: 36, y: (bounds.height - 18) / 2, width: bounds.width - 44, height: 18)
        // Lay out from the end, hiding leading segments that don't fit (Windows collapses them).
        let maxX = bounds.width - 8
        var widths: [CGFloat] = views.map { ($0 as? FluentButton)?.title != nil ? ($0 as! FluentButton).fittingWidth - 8 : 16 }
        var start = 0
        while start < views.count - 2 && 32 + widths[start...].reduce(0, +) > maxX { start += 2 }
        var x: CGFloat = 32
        for (i, v) in views.enumerated() {
            v.isHidden = i < start || editing
            guard i >= start else { continue }
            widths[i] = min(widths[i], maxX - x)
            v.frame = NSRect(x: x, y: 4, width: max(0, widths[i]), height: bounds.height - 8); x += widths[i]
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 0.5, dy: 0.5)
        let p = NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4)
        Fluent.field.setFill(); p.fill()
        Fluent.fieldStroke.setStroke(); p.lineWidth = 1; p.stroke()
        if editing { // focused text field: accent underline (2 px)
            Theme.accent.setFill(); NSBezierPath(roundedRect: NSRect(x: 1, y: bounds.height - 2, width: bounds.width - 2, height: 2), xRadius: 1, yRadius: 1).fill()
        }
        icon?.draw(in: NSRect(x: 10, y: (bounds.height - 16) / 2, width: 16, height: 16), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    override func mouseDown(with event: NSEvent) { beginEditing() }

    func beginEditing() {
        editing = true; editor.isHidden = false
        views.forEach { $0.isHidden = true }
        window?.makeFirstResponder(editor)
        editor.currentEditor()?.selectAll(nil)
        needsDisplay = true
    }
    private func endEditing() {
        guard editing else { return }
        editing = false; editor.isHidden = true
        needsLayout = true; needsDisplay = true
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.insertNewline(_:)) { let t = editor.stringValue; endEditing(); onTypedPath?(t); return true }
        if sel == #selector(NSResponder.cancelOperation(_:)) { endEditing(); window?.makeFirstResponder(nil); return true }
        return false
    }
    func controlTextDidEndEditing(_ obj: Notification) { endEditing() }

    private func subfolderMenu(of loc: Location, from b: NSView) {
        let menu = NSMenu(); menu.appearance = Theme.appearance
        var dirs: [(String, Location, NSImage?)] = []
        switch loc {
        case .thisPC: dirs = KnownFolders.volumes.map { (KnownFolders.driveName(for: $0), .folder($0), KnownFolders.icon(for: $0)) }
        case .folder(let u):
            let items = (try? FileOps.list(u, showHidden: false)) ?? []
            dirs = FileOps.sort(items.filter(\.isDir), by: .name, ascending: true).map { ($0.name, .folder($0.url), $0.icon) }
        default: break
        }
        if dirs.isEmpty { let e = NSMenuItem(title: "No subfolders", action: nil, keyEquivalent: ""); e.isEnabled = false; menu.addItem(e) }
        for d in dirs.prefix(60) {
            let mi = ClosureItem(d.0) { [weak self] in self?.onNavigate?(d.1) }
            mi.image = d.2.map { let i = $0.copy() as! NSImage; i.size = NSSize(width: 16, height: 16); return i }
            menu.addItem(mi)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: b.bounds.height + 4), in: b)
    }
}

final class SearchFieldView: NSView, NSTextFieldDelegate {
    let field = NSTextField()
    var onSearch: ((String) -> Void)?
    var onClear: (() -> Void)?
    private var focused = false { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    init() {
        super.init(frame: .zero)
        field.isBordered = false; field.drawsBackground = false; field.focusRingType = .none
        field.font = Theme.font(12); field.delegate = self
        field.cell?.isScrollable = true; field.cell?.wraps = false
        addSubview(field)
    }
    required init?(coder: NSCoder) { fatalError() }
    func setPlaceholder(_ s: String) {
        field.placeholderAttributedString = NSAttributedString(string: s, attributes: [.font: Theme.font(12), .foregroundColor: Fluent.secondary])
    }
    override func layout() { super.layout(); field.frame = NSRect(x: 10, y: (bounds.height - 18) / 2, width: bounds.width - 44, height: 18) }
    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(field) }
    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 0.5, dy: 0.5)
        let p = NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4)
        (focused ? (Fluent.dark ? Fluent.color(0x1F1F1F) : .white) : Fluent.field).setFill(); p.fill()
        Fluent.fieldStroke.setStroke(); p.lineWidth = 1; p.stroke()
        if focused { Theme.accent.setFill(); NSBezierPath(roundedRect: NSRect(x: 1, y: bounds.height - 2, width: bounds.width - 2, height: 2), xRadius: 1, yRadius: 1).fill() }
        Fluent.drawGlyph(0xE721, in: NSRect(x: bounds.width - 32, y: 0, width: 28, height: bounds.height), size: 13, color: Fluent.secondary)
    }
    func controlTextDidBeginEditing(_ obj: Notification) { focused = true }
    func controlTextDidEndEditing(_ obj: Notification) { focused = false }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        if sel == #selector(NSResponder.insertNewline(_:)) {
            let t = field.stringValue.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { onClear?() } else { onSearch?(t) }
            return true
        }
        if sel == #selector(NSResponder.cancelOperation(_:)) { field.stringValue = ""; onClear?(); window?.makeFirstResponder(nil); return true }
        return false
    }
    func focus() { window?.makeFirstResponder(field) }
}

// MARK: - Command bar

final class CommandBarView: NSView {
    let new = FluentButton(glyph: 0xE710, title: "New", chevron: true)
    let cut = FluentButton(glyph: 0xE8C6, tip: "Cut (⌘X)")
    let copy = FluentButton(glyph: 0xE8C8, tip: "Copy (⌘C)")
    let paste = FluentButton(glyph: 0xE77F, tip: "Paste (⌘V)")
    let rename = FluentButton(glyph: 0xE8AC, tip: "Rename (F2)")
    let share = FluentButton(glyph: 0xE72D, tip: "Share")
    let delete = FluentButton(glyph: 0xE74D, tip: "Delete (⌘⌫)")
    let sort = FluentButton(glyph: 0xE8CB, title: "Sort", chevron: true)
    let view = FluentButton(glyph: 0xE8A9, title: "View", chevron: true)
    let more = FluentButton(glyph: 0xE712, tip: "See more")
    let details = FluentButton(glyph: 0xE946, title: "Details", tip: "Show the details pane")
    private var groups: [[FluentButton]] { [[new], [cut, copy, paste, rename, share, delete], [sort, view], [more]] }
    override var isFlipped: Bool { true }
    init() {
        super.init(frame: .zero)
        groups.flatMap { $0 }.forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        var x: CGFloat = 12
        seps = []
        for (gi, g) in groups.enumerated() {
            if gi > 0 { seps.append(x + 4); x += 9 }
            for b in g { let w = b.fittingWidth; b.frame = NSRect(x: x, y: 8, width: w, height: 32); x += w + 2 }
        }
        needsDisplay = true
    }
    private var seps: [CGFloat] = []
    override func draw(_ dirtyRect: NSRect) {
        Fluent.toolbar.setFill(); bounds.fill()
        Fluent.fieldStroke.setFill()
        for s in seps { NSRect(x: s, y: 14, width: 1, height: 20).fill() }
        Fluent.divider.setFill(); NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }
}

// MARK: - Status bar

final class StatusBarView: NSView {
    var left = "" { didSet { needsDisplay = true } }
    let detailsButton = FluentButton(glyph: 0xE8FD, tip: "Display information about each item in the window.")
    let iconsButton = FluentButton(glyph: 0xE8A9, tip: "Display items by using large thumbnails.")
    var iconMode = false { didSet { needsDisplay = true; detailsButton.needsDisplay = true } }
    override var isFlipped: Bool { true }
    init() {
        super.init(frame: .zero)
        for b in [detailsButton, iconsButton] { b.glyphSize = 12; addSubview(b) }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        iconsButton.frame = NSRect(x: bounds.width - 12 - 28, y: 2, width: 28, height: bounds.height - 4)
        detailsButton.frame = NSRect(x: iconsButton.frame.minX - 30, y: 2, width: 28, height: bounds.height - 4)
    }
    override func draw(_ dirtyRect: NSRect) {
        Fluent.content.setFill(); bounds.fill()
        let sel = iconMode ? iconsButton.frame : detailsButton.frame
        Fluent.rowSelected.setFill(); NSBezierPath(roundedRect: sel, xRadius: 4, yRadius: 4).fill()
        let a: [NSAttributedString.Key: Any] = [.font: Theme.font(12), .foregroundColor: Fluent.text]
        let h = (left as NSString).size(withAttributes: a).height
        (left as NSString).draw(at: NSPoint(x: 14, y: (bounds.height - h) / 2), withAttributes: a)
    }
}

// MARK: - Navigation pane

final class NavPaneView: NSView {
    struct Entry { let title: String; let icon: NSImage?; let loc: Location; let pinned: Bool; let indent: Int }
    var entries: [Entry?] = [] { didSet { rebuild() } } // nil = separator
    var selected: Location? { didSet { rows.forEach { $0.needsDisplay = true } } }
    var onSelect: ((Location, Bool) -> Void)?
    var onDrop: (([URL], URL, Bool) -> Bool)?
    private var rows: [NavRow] = []
    private var sepYs: [CGFloat] = []
    override var isFlipped: Bool { true }

    private func rebuild() {
        rows.forEach { $0.removeFromSuperview() }; rows = []; sepYs = []
        var y: CGFloat = 6
        for e in entries {
            guard let e else { sepYs.append(y + 6); y += 13; continue }
            let r = NavRow(entry: e, pane: self)
            r.frame = NSRect(x: 4, y: y, width: 0, height: 30)
            addSubview(r); rows.append(r); y += 30
        }
        frame.size.height = y + 8
        needsLayout = true; needsDisplay = true
    }
    override func layout() { super.layout(); for r in rows { r.frame.size.width = bounds.width - 8 } }
    override func draw(_ dirtyRect: NSRect) {
        Fluent.content.setFill(); bounds.fill()
        Fluent.fieldStroke.setFill()
        for y in sepYs { NSRect(x: 12, y: y, width: bounds.width - 24, height: 1).fill() }
    }
}

final class NavRow: NSView {
    let entry: NavPaneView.Entry
    weak var pane: NavPaneView?
    private var hovered = false { didSet { needsDisplay = true } }
    private var dropTarget = false { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    init(entry: NavPaneView.Entry, pane: NavPaneView) {
        self.entry = entry; self.pane = pane
        super.init(frame: .zero)
        if entry.loc.folderURL != nil { registerForDraggedTypes([.fileURL]) }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func mouseDown(with event: NSEvent) { pane?.onSelect?(entry.loc, false) }
    override func otherMouseUp(with event: NSEvent) { pane?.onSelect?(entry.loc, true) }
    override func menu(for event: NSEvent) -> NSMenu? {
        let m = NSMenu(); m.appearance = Theme.appearance
        m.addItem(ClosureItem("Open") { [weak self] in guard let s = self else { return }; s.pane?.onSelect?(s.entry.loc, false) })
        m.addItem(ClosureItem("Open in new tab") { [weak self] in guard let s = self else { return }; s.pane?.onSelect?(s.entry.loc, true) })
        m.addItem(ClosureItem("Open in new window") { [weak self] in guard let s = self else { return }; ExplorerManager.shared.newWindow(s.entry.loc) })
        return m
    }
    override func draw(_ dirtyRect: NSRect) {
        let isSel = pane?.selected == entry.loc
        if isSel || hovered || dropTarget {
            (isSel ? Fluent.rowSelected : Fluent.rowHover).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 1), xRadius: 4, yRadius: 4).fill()
        }
        let x = 12 + CGFloat(entry.indent) * 16
        entry.icon?.draw(in: NSRect(x: x, y: (bounds.height - 16) / 2, width: 16, height: 16), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        let a: [NSAttributedString.Key: Any] = [.font: Theme.font(12), .foregroundColor: Fluent.text,
                                                .paragraphStyle: { let p = NSMutableParagraphStyle(); p.lineBreakMode = .byTruncatingTail; return p }()]
        let h = (entry.title as NSString).size(withAttributes: a).height
        (entry.title as NSString).draw(in: NSRect(x: x + 26, y: (bounds.height - h) / 2, width: bounds.width - x - 26 - 28, height: h), withAttributes: a)
        if entry.pinned { Fluent.drawGlyph(0xE718, in: NSRect(x: bounds.width - 26, y: 0, width: 20, height: bounds.height), size: 12, color: Fluent.secondary) }
    }
    // Drop files on a folder in the navigation pane (move; ⌥ copies; other volumes copy).
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { dropTarget = true; return op(sender) }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { op(sender) }
    override func draggingExited(_ sender: NSDraggingInfo?) { dropTarget = false }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        dropTarget = false
        guard let dir = entry.loc.folderURL, let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL] else { return false }
        return pane?.onDrop?(urls, dir, op(sender) == .copy) ?? false
    }
    private func op(_ s: NSDraggingInfo) -> NSDragOperation {
        guard let dir = entry.loc.folderURL, let urls = s.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL], let first = urls.first else { return [] }
        return ExplorerDrag.operation(sources: first, dest: dir, mask: s.draggingSourceOperationMask)
    }
}

enum ExplorerDrag {
    /// Windows rules: same drive → move, other drive → copy; ⌥ (Ctrl on Windows) forces copy.
    static func operation(sources first: URL, dest: URL, mask: NSDragOperation) -> NSDragOperation {
        if NSEvent.modifierFlags.contains(.option) || !mask.contains(.move) { return .copy }
        let v1 = try? first.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier as? NSObject
        let v2 = try? dest.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier as? NSObject
        return (v1 != nil && v1 == v2) ? .move : .copy
    }
}
