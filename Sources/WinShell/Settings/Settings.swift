import AppKit

/// WinShell Settings — the Windows 11 Settings app, implemented natively. It replaces System
/// Settings in the taskbar, Start, Search and Quick Settings. Pages show live macOS state and
/// change it where a public API (or WinShell's own preference) allows; anything else opens the
/// matching macOS pane (marked with the "open externally" glyph).
final class SettingsManager {
    static let shared = SettingsManager()
    private(set) var controller: SettingsWindowController?

    var hasWindows: Bool { controller != nil }
    var isActive: Bool { NSApp.isActive && (controller?.window.isKeyWindow ?? false) }

    func open(_ page: String = "home") {
        let own = page == "winshell" || page.hasPrefix("ws-")
        if AppRole.isShell && !own && !WinPrefs.bool("replaceSettings") {
            openSettings(SettingsManager.macPanes[page] ?? ""); return
        }
        ShellMenu.install()
        if controller == nil {
            controller = SettingsWindowController()
            controller?.window.center(on: NSScreen.main)
        }
        guard let c = controller else { return }
        c.navigate(page)
        NSApp.activate(ignoringOtherApps: true)
        if c.window.isMiniaturized { c.window.deminiaturize(nil) }
        c.window.makeKeyAndOrderFront(nil)
        ExplorerManager.shared.changed()
    }
    func taskbarClick() {
        guard let c = controller else { open(); return }
        if isActive && !c.window.isMiniaturized { c.window.miniaturize(nil); return }
        open(c.page)
    }
    func closed() { controller = nil; ExplorerManager.shared.changed() }
    /// System Settings panes used when "Use Settings instead of System Settings" is off.
    static let macPanes = ["network": "com.apple.wifi-settings-extension", "bluetooth": "com.apple.BluetoothSettings",
                           "display": "com.apple.Displays-Settings.extension", "sound": "com.apple.Sound-Settings.extension",
                           "power": "com.apple.Battery-Settings.extension", "accounts": "com.apple.Users-Groups-Settings.extension"]
}

/// Opens a macOS Settings pane (for things WinShell can't change itself).
func macPane(_ id: String) -> () -> Void { { openSettings(id) } }

final class SettingsRoot: NSView {
    weak var controller: SettingsWindowController?
    override var isFlipped: Bool { true }
    override func layout() { super.layout(); controller?.layout() }
    override func draw(_ dirtyRect: NSRect) { Fluent.mica.setFill(); bounds.fill() }
}

final class SettingsWindowController: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    let window = Win11Window(size: NSSize(width: 1120, height: 740))
    private let root = SettingsRoot()
    private let drag = TitleDragView()
    private let backButton = FluentButton(glyph: 0xE72B, tip: "Back")
    private let appTitle = makeLabel(AppRole.isShell ? "Settings" : "WinShell", 12)
    private let appIcon = NSImageView()
    private var captions: [CaptionButton] = []
    private let account = AccountCard()
    private let search = SearchFieldView()
    private let navView = FlippedView()
    private var navRows: [SettingsNavRow] = []
    private let content = NSScrollView()
    private let doc = FlippedView()
    private(set) var page = "home"
    private var history: [String] = []
    private var resultsMenu: NSMenu?

    override init() {
        super.init()
        window.delegate = self
        window.appearance = Theme.appearance
        window.backgroundColor = Fluent.mica
        window.title = "Settings"
        window.contentView = root
        root.controller = self
        drag.onDoubleClick = { [weak self] in self?.window.toggleMaximize() }
        root.addSubview(drag)
        backButton.onClick = { [weak self] _ in self?.goBack() }
        appIcon.image = !AppRole.isShell ? NSApp.applicationIconImage : WindowsAssets.icon("SystemSettings/10") ?? IconTheme.icon(forAppAt: URL(fileURLWithPath: "/System/Applications/System Settings.app"))
        captions = [CaptionButton(.minimize) { [weak self] _ in self?.window.miniaturize(nil) },
                    CaptionButton(.maximize) { [weak self] _ in self?.window.toggleMaximize() },
                    CaptionButton(.close) { [weak self] _ in self?.window.performClose(nil) }]
        window.onMaximizeChange = { [weak self] in
            guard let self else { return }
            self.captions[1].glyph = self.window.isWinMaximized ? 0xE923 : 0xE922; self.captions[1].needsDisplay = true
        }
        for v in [backButton, appIcon, appTitle, account, search, navView, content] as [NSView] { root.addSubview(v) }
        captions.forEach(root.addSubview)
        search.setPlaceholder("Find a setting")
        search.onSearch = { [weak self] q in self?.runSearch(q, commit: true) }
        search.field.delegate = self
        content.drawsBackground = false; content.hasVerticalScroller = true; content.autohidesScrollers = true; content.scrollerStyle = .overlay
        content.documentView = doc
        buildNav()
        for n in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification, NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification] {
            NotificationCenter.default.addObserver(forName: n, object: window, queue: .main) { [weak self] _ in
                self?.captions.forEach { $0.needsDisplay = true }; ExplorerManager.shared.changed()
            }
        }
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                guard let self else { return }
                self.window.appearance = Theme.appearance; self.window.backgroundColor = Fluent.mica
                self.buildNav(); self.render(); self.root.needsDisplay = true; self.root.subviews.forEach { $0.needsDisplay = true }
            }
        }
    }

    func windowWillClose(_ notification: Notification) { SettingsManager.shared.closed() }

    // MARK: Layout

    func layout() {
        let b = root.bounds
        drag.frame = NSRect(x: 0, y: 0, width: b.width, height: 48)
        backButton.frame = NSRect(x: 8, y: 8, width: 40, height: 32)
        appIcon.frame = NSRect(x: 60, y: 16, width: 16, height: 16)
        appTitle.frame = NSRect(x: 88, y: 16, width: 200, height: 16)
        var x = b.width
        for c in captions.reversed() { x -= 46; c.frame = NSRect(x: x, y: 0, width: 46, height: 32) }
        let navW: CGFloat = b.width < 900 ? 240 : 300
        account.frame = NSRect(x: 16, y: 56, width: navW - 32, height: 80)
        search.frame = NSRect(x: 16, y: 152, width: navW - 32, height: 32)
        navView.frame = NSRect(x: 8, y: 196, width: navW - 16, height: b.height - 196)
        var y: CGFloat = 0
        let step = min(38, max(30, navView.frame.height / CGFloat(max(1, navRows.count))))
        for r in navRows { r.frame = NSRect(x: 0, y: y, width: navView.frame.width, height: step - 2); y += step }
        content.frame = NSRect(x: navW, y: 48, width: b.width - navW, height: b.height - 48)
        layoutPage()
    }

    // MARK: Navigation

    private func buildNav() {
        navRows.forEach { $0.removeFromSuperview() }
        navRows = SettingsPages.categories.map { c in
            let r = SettingsNavRow(id: c.id, title: c.title, icon: SettingsPages.navIcon(c.id))
            r.onClick = { [weak self] in self?.navigate(c.id) }
            navView.addSubview(r); return r
        }
        account.needsDisplay = true
        root.needsLayout = true
    }

    func navigate(_ id: String, record: Bool = true) {
        guard SettingsPages.page(id) != nil else { return }
        if record && id != page { history.append(page) }
        page = id
        render()
    }
    private func goBack() { if let p = history.popLast() { navigate(p, record: false) } }

    private var items: [NSView] = []
    private var itemHeights: [CGFloat] = []
    private func render() {
        guard let p = SettingsPages.page(page) else { return }
        let top = SettingsPages.category(of: page)
        navRows.forEach { $0.selected = $0.id == top }
        backButton.isEnabled = !history.isEmpty
        doc.subviews.forEach { $0.removeFromSuperview() }
        items = []; itemHeights = []; topPads = []
        // Title / breadcrumb
        let crumb = BreadcrumbTitle(parts: SettingsPages.trail(page)) { [weak self] id in self?.navigate(id) }
        add(crumb, 56)
        for el in p.build(self) {
            switch el {
            case .header(let s):
                let l = makeLabel(s, 14, .semibold, color: Fluent.text); add(l, 40, topPad: 14)
            case .card(let c): add(c, c.preferredHeight)
            case .view(let v, let h): add(v, h)
            case .gap(let h): add(NSView(), h)
            }
        }
        content.contentView.scroll(to: .zero)
        layoutPage()
        window.title = AppRole.isShell ? "Settings" : "WinShell"
    }
    private var topPads: [CGFloat] = []
    private func add(_ v: NSView, _ h: CGFloat, topPad: CGFloat = 0) {
        doc.addSubview(v); items.append(v); itemHeights.append(h); topPads.append(topPad)
    }
    private func layoutPage() {
        let w = min(1000, content.contentSize.width - 56 - 24)
        var y: CGFloat = 4
        for (i, v) in items.enumerated() {
            y += topPads[safe: i] ?? 0
            let h = itemHeights[i]
            v.frame = NSRect(x: 28, y: y, width: w, height: h)
            y += h + (v is SettingsCard ? 4 : 0)
        }
        doc.frame = NSRect(x: 0, y: 0, width: content.contentSize.width, height: max(y + 32, content.contentSize.height))
    }

    func rerender() { let off = content.contentView.bounds.origin; render(); content.contentView.scroll(to: off) }

    // MARK: Search ("Find a setting")

    func controlTextDidChange(_ obj: Notification) { runSearch(search.field.stringValue, commit: false) }
    private func runSearch(_ q: String, commit: Bool) {
        let hits = SettingsPages.search(q)
        if commit, let first = hits.first { navigate(first.id); return }
        resultsMenu?.cancelTracking()
        guard !q.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let m = NSMenu()
        if hits.isEmpty { let i = NSMenuItem(title: "No results", action: nil, keyEquivalent: ""); i.isEnabled = false; m.addItem(i) }
        for h in hits.prefix(10) {
            let i = ClosureItem(h.title) { [weak self] in self?.navigate(h.id) }
            i.image = WindowsAssets.icon("settings/\(SettingsPages.category(of: h.id))").map { let c = $0.copy() as! NSImage; c.size = NSSize(width: 16, height: 16); return c }
            m.addItem(i)
        }
        resultsMenu = themed(m)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            m.popUp(positioning: nil, at: NSPoint(x: 0, y: self.search.bounds.height + 4), in: self.search)
        }
    }
}

final class SettingsNavRow: NSView {
    let id: String, title: String, icon: NSImage?
    var selected = false { didSet { needsDisplay = true } }
    var onClick: (() -> Void)?
    private var hovered = false { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    init(id: String, title: String, icon: NSImage?) { self.id = id; self.title = title; self.icon = icon; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func mouseUp(with event: NSEvent) { if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() } }
    override func draw(_ dirtyRect: NSRect) {
        if selected || hovered {
            (selected ? Fluent.hover.blended(withFraction: 0.3, of: Fluent.dark ? .white : .black)!.withAlphaComponent(Fluent.dark ? 0.06 : 0.04) : Fluent.hover).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4).fill()
        }
        if selected { Theme.accent.setFill(); NSBezierPath(roundedRect: NSRect(x: 0, y: (bounds.height - 16) / 2, width: 3, height: 16), xRadius: 1.5, yRadius: 1.5).fill() }
        icon?.draw(in: NSRect(x: 14, y: (bounds.height - 20) / 2, width: 20, height: 20), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        let a: [NSAttributedString.Key: Any] = [.font: SFont.body, .foregroundColor: Fluent.text]
        let h = (title as NSString).size(withAttributes: a).height
        (title as NSString).draw(at: NSPoint(x: 48, y: (bounds.height - h) / 2), withAttributes: a)
    }
}

final class AccountCard: NSView {
    override var isFlipped: Bool { true }
    override func mouseUp(with event: NSEvent) { SettingsManager.shared.controller?.navigate("accounts") }
    override func draw(_ dirtyRect: NSRect) {
        let pic = NSRect(x: 0, y: 8, width: 64, height: 64)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(ovalIn: pic).addClip()
        Fluent.control.setFill(); pic.fill()
        if let u = WindowsAssets.icon("imageres/1029") { u.draw(in: pic.insetBy(dx: 10, dy: 10), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil) }
        NSGraphicsContext.restoreGraphicsState()
        (NSFullUserName() as NSString).draw(at: NSPoint(x: 80, y: 20), withAttributes: [.font: SFont.strong, .foregroundColor: Fluent.text])
        ("Local Account" as NSString).draw(at: NSPoint(x: 80, y: 42), withAttributes: [.font: SFont.caption, .foregroundColor: Fluent.secondary])
    }
}

/// Page title; for sub-pages "System  >  Display" with clickable ancestors.
final class BreadcrumbTitle: NSView {
    let parts: [(String, String)]
    let onClick: (String) -> Void
    private var rects: [(NSRect, String)] = []
    override var isFlipped: Bool { true }
    init(parts: [(String, String)], onClick: @escaping (String) -> Void) { self.parts = parts; self.onClick = onClick; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override func mouseUp(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if let hit = rects.first(where: { $0.0.contains(p) }) { onClick(hit.1) }
    }
    override func draw(_ dirtyRect: NSRect) {
        rects = []
        var x: CGFloat = 0
        for (i, part) in parts.enumerated() {
            let last = i == parts.count - 1
            let a: [NSAttributedString.Key: Any] = [.font: SFont.title, .foregroundColor: last ? Fluent.text : Fluent.secondary]
            let s = (part.0 as NSString).size(withAttributes: a)
            (part.0 as NSString).draw(at: NSPoint(x: x, y: 8), withAttributes: a)
            if !last { rects.append((NSRect(x: x, y: 8, width: s.width, height: s.height), part.1)) }
            x += s.width
            if !last { Fluent.drawGlyph(0xE76C, in: NSRect(x: x + 8, y: 8, width: 20, height: s.height), size: 16, color: Fluent.secondary); x += 36 }
        }
    }
}
