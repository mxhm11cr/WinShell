import AppKit

/// Windows 11 Start: search box, Pinned grid, Recommended, All apps, results, user + power.
final class StartMenuController: NSObject, NSTextFieldDelegate {
    static let size = NSSize(width: 642, height: 726)
    private let panel = FlyoutPanel(size: StartMenuController.size)
    private let field = NSTextField()
    private let fieldBox = NSView()
    private let home = FlippedView()
    private let allApps = NSScrollView()
    private let results = NSScrollView()
    private var resultRows: [HoverControl] = []
    private var selection = 0 { didSet { resultRows.enumerated().forEach { $0.element.isSelected = $0.offset == selection } } }
    private var fileQuery: SpotlightQuery?
    private var recentQuery: SpotlightQuery?
    private let pinnedKey = "startPinned"
    private let W = StartMenuController.size.width
    private var H: CGFloat = StartMenuController.size.height

    override init() {
        super.init()
        let c = panel.content
        fieldBox.frame = NSRect(x: 32, y: 32, width: W - 64, height: 36)
        fieldBox.wantsLayer = true
        fieldBox.layer?.cornerRadius = 18
        fieldBox.layer?.borderWidth = 1
        c.addSubview(fieldBox)
        let glass = NSImageView(frame: NSRect(x: 14, y: 9, width: 18, height: 18))
        glass.image = Theme.symbol("magnifyingglass", 14)
        fieldBox.addSubview(glass)
        field.frame = NSRect(x: 40, y: 8, width: W - 64 - 56, height: 20)
        field.isBordered = false; field.drawsBackground = false; field.focusRingType = .none
        field.font = Theme.font(14)
        field.placeholderString = "Search for apps, settings, and documents"
        field.delegate = self
        fieldBox.addSubview(field)

        let contentFrame = NSRect(x: 0, y: 80, width: W, height: H - 80 - 64)
        home.frame = contentFrame
        for s in [allApps, results] {
            s.frame = contentFrame; s.drawsBackground = false; s.hasVerticalScroller = true
            s.scrollerStyle = .overlay; s.autohidesScrollers = true; s.isHidden = true
            s.documentView = FlippedView(frame: NSRect(x: 0, y: 0, width: W, height: 10))
        }
        for v in [home, allApps, results] as [NSView] { v.autoresizingMask = [.height] }
        [home, allApps, results].forEach(c.addSubview)
        buildFooter(c)
        panel.onDismiss = { [weak self] in self?.fileQuery?.cancel(); self?.recentQuery?.cancel() }
    }

    // MARK: presenting

    var isVisible: Bool { panel.isVisible }
    func dismiss() { panel.dismiss() }
    var flyout: FlyoutPanel { panel }

    func toggle(on screen: NSScreen, anchorX: CGFloat? = nil, searchFocus: Bool = false) {
        if panel.isVisible { panel.dismiss(); return }
        if panel.recentlyDismissed { return }
        Shell.dismissFlyouts(except: panel)
        AppCatalog.shared.refreshIfStale()
        applyTheme()
        field.stringValue = ""
        showHome()
        // Fit small displays: Start never exceeds the space above the taskbar.
        let h = min(StartMenuController.size.height, screen.frame.height - Theme.taskbarHeight - 2 * Theme.flyoutGap)
        panel.setContentSize(NSSize(width: W, height: h)); H = h
        let x = screen.frame.midX - W / 2 // Windows 11 centers Start over the centered taskbar
        panel.present(on: screen, x: anchorX.map { min($0, x) } ?? x)
        panel.makeFirstResponder(field)
    }

    private func applyTheme() {
        fieldBox.layer?.backgroundColor = Theme.fieldFill.cgColor
        fieldBox.layer?.borderColor = Theme.stroke.cgColor
        field.textColor = Theme.text
        panel.appearance = Theme.appearance
    }

    // MARK: home

    private var pinnedPaths: [String] {
        if let p = UserDefaults.standard.stringArray(forKey: pinnedKey) { return p }
        let wanted = ["Safari", "Mail", "Calendar", "Photos", "Messages", "Music", "Notes", "Maps", "Terminal",
                      "Xcode", "System Settings", "App Store", "Calculator", "Visual Studio Code", "Firefox",
                      "Spotify", "Telegram", "Figma", "Preview", "TextEdit", "Activity Monitor"]
        let byName = Dictionary(AppCatalog.shared.apps.map { ($0.name, $0.url.path) }, uniquingKeysWith: { a, _ in a })
        return Array(wanted.compactMap { byName[$0] }.prefix(18))
    }
    private func setPinned(_ p: [String]) { UserDefaults.standard.set(p, forKey: pinnedKey) }

    private func showHome() {
        home.isHidden = false; allApps.isHidden = true; results.isHidden = true
        home.subviews.forEach { $0.removeFromSuperview() }
        let pinnedLabel = makeLabel("Pinned", 14, .semibold); pinnedLabel.frame = NSRect(x: 52, y: 10, width: 200, height: 20)
        let more = PillButton(title: "All apps", chevron: true)
        more.frame = NSRect(x: W - 52 - 92, y: 6, width: 92, height: 26)
        more.onClick = { [weak self] in self?.showAllApps() }
        home.addSubview(pinnedLabel); home.addSubview(more)

        let paths = pinnedPaths.filter { FileManager.default.fileExists(atPath: $0) }
        let cw: CGFloat = 96, ch: CGFloat = 84, gx = (W - cw * 6) / 2
        for (i, p) in paths.prefix(18).enumerated() {
            let url = URL(fileURLWithPath: p)
            let t = StartTile(url: url)
            t.frame = NSRect(x: gx + CGFloat(i % 6) * cw, y: 42 + CGFloat(i / 6) * ch, width: cw, height: ch)
            t.onClick = { [weak self] in self?.launch(url) }
            t.onRightClick = { [weak self] e in self?.appMenu(url, from: t, event: e, inStart: true) }
            home.addSubview(t)
        }
        let rec = makeLabel("Recommended", 14, .semibold); rec.frame = NSRect(x: 52, y: 42 + 3 * ch + 20, width: 200, height: 20)
        home.addSubview(rec)
        let recTop = rec.frame.maxY + 12
        recentQuery?.cancel()
        recentQuery = SpotlightQuery.recent()
        recentQuery?.run { [weak self] urls in
            guard let self, !self.home.isHidden else { return }
            if urls.isEmpty {
                let l = makeLabel("Your recent files will show up here.", 12, color: Theme.secondaryText)
                l.frame = NSRect(x: 52, y: recTop + 8, width: 400, height: 18); self.home.addSubview(l); return
            }
            for (i, u) in urls.prefix(6).enumerated() {
                let row = ListRow(title: u.lastPathComponent, subtitle: Self.relative(u), icon: WindowsAssets.fileIcon(for: u) ?? NSWorkspace.shared.icon(forFile: u.path), iconSize: 32)
                row.frame = NSRect(x: 36 + CGFloat(i % 2) * 288, y: recTop + CGFloat(i / 2) * 56, width: 280, height: 52)
                row.onClick = { [weak self] in self?.panel.dismiss(); ShellOpen.open(u) }
                row.onRightClick = { e in
                    let m = NSMenu()
                    m.addItem(ClosureItem("Open") { ShellOpen.open(u) })
                    m.addItem(ClosureItem("Open file location") { NSWorkspace.shared.activateFileViewerSelecting([u]) })
                    NSMenu.popUpContextMenu(m, with: e, for: row)
                }
                self.home.addSubview(row)
            }
        }
    }

    private static func relative(_ u: URL) -> String {
        guard let d = (try? u.resourceValues(forKeys: [.contentAccessDateKey]))?.contentAccessDate else { return u.deletingLastPathComponent().lastPathComponent }
        let f = RelativeDateTimeFormatter(); f.unitsStyle = .short
        return f.localizedString(for: d, relativeTo: Date())
    }

    // MARK: all apps

    private func showAllApps() {
        home.isHidden = true; results.isHidden = true; allApps.isHidden = false
        let doc = allApps.documentView!
        doc.subviews.forEach { $0.removeFromSuperview() }
        let back = PillButton(title: "Back", chevron: false, leading: true)
        back.frame = NSRect(x: W - 52 - 80, y: 6, width: 80, height: 26)
        back.onClick = { [weak self] in self?.showHome() }
        let t = makeLabel("All apps", 14, .semibold); t.frame = NSRect(x: 52, y: 10, width: 200, height: 20)
        doc.addSubview(t); doc.addSubview(back)
        var y: CGFloat = 44
        var letter: Character?
        for a in AppCatalog.shared.apps {
            let l = a.name.uppercased().first.map { $0.isLetter ? $0 : "#" } ?? "#"
            if l != letter {
                letter = l
                let h = makeLabel(String(l), 13, .semibold); h.frame = NSRect(x: 60, y: y + 8, width: 40, height: 18)
                doc.addSubview(h); y += 34
            }
            let row = ListRow(title: a.name, subtitle: nil, icon: a.icon, iconSize: 24)
            row.frame = NSRect(x: 44, y: y, width: W - 88, height: 36)
            let url = a.url
            row.onClick = { [weak self] in self?.launch(url) }
            row.onRightClick = { [weak self] e in self?.appMenu(url, from: row, event: e, inStart: false) }
            doc.addSubview(row); y += 38
        }
        doc.frame = NSRect(x: 0, y: 0, width: W, height: y + 16)
        allApps.contentView.scroll(to: .zero)
    }

    // MARK: search

    func controlTextDidChange(_ obj: Notification) {
        let q = field.stringValue.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { showHome() } else { showResults(q) }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
        switch sel {
        case #selector(NSResponder.insertNewline(_:)):
            if !results.isHidden, resultRows.indices.contains(selection) { resultRows[selection].onClick?() }
            return true
        case #selector(NSResponder.moveDown(_:)):
            if !resultRows.isEmpty { selection = min(selection + 1, resultRows.count - 1); scrollToSelection() }; return true
        case #selector(NSResponder.moveUp(_:)):
            if !resultRows.isEmpty { selection = max(selection - 1, 0); scrollToSelection() }; return true
        case #selector(NSResponder.cancelOperation(_:)):
            panel.dismiss(); return true
        default: return false
        }
    }
    private func scrollToSelection() { if resultRows.indices.contains(selection) { resultRows[selection].scrollToVisible(resultRows[selection].bounds) } }

    private func showResults(_ q: String) {
        home.isHidden = true; allApps.isHidden = true; results.isHidden = false
        let apps = Array(AppCatalog.shared.search(q).prefix(8))
        let actions = Array(SystemAction.search(q).prefix(4))
        render(q: q, apps: apps, actions: actions, files: [])
        fileQuery?.cancel()
        fileQuery = SpotlightQuery.files(matching: q)
        fileQuery?.run { [weak self] files in
            guard let self, self.field.stringValue.trimmingCharacters(in: .whitespaces) == q else { return }
            self.render(q: q, apps: apps, actions: actions, files: files)
        }
    }

    private func render(q: String, apps: [AppEntry], actions: [SystemAction], files: [URL]) {
        let doc = results.documentView!
        doc.subviews.forEach { $0.removeFromSuperview() }
        resultRows = []
        var y: CGFloat = 4
        func header(_ s: String) {
            let l = makeLabel(s, 13, .semibold); l.frame = NSRect(x: 52, y: y + 8, width: 300, height: 18)
            doc.addSubview(l); y += 32
        }
        func add(_ row: HoverControl, h: CGFloat) {
            row.frame = NSRect(x: 36, y: y, width: W - 72, height: h)
            doc.addSubview(row); resultRows.append(row); y += h + 2
        }
        if let best = apps.first {
            header("Best match")
            let r = ListRow(title: best.name, subtitle: "App", icon: best.icon, iconSize: 32)
            r.onClick = { [weak self] in self?.launch(best.url) }
            r.onRightClick = { [weak self] e in self?.appMenu(best.url, from: r, event: e, inStart: false) }
            add(r, h: 56)
        }
        if apps.count > 1 {
            header("Apps")
            for a in apps.dropFirst() {
                let r = ListRow(title: a.name, subtitle: nil, icon: a.icon, iconSize: 24)
                r.onClick = { [weak self] in self?.launch(a.url) }
                add(r, h: 38)
            }
        }
        if !files.isEmpty {
            header("Documents")
            for f in files {
                let r = ListRow(title: f.lastPathComponent, subtitle: (f.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath,
                                icon: WindowsAssets.fileIcon(for: f) ?? NSWorkspace.shared.icon(forFile: f.path), iconSize: 24)
                r.onClick = { [weak self] in self?.panel.dismiss(); ShellOpen.open(f) }
                add(r, h: 44)
            }
        }
        if !actions.isEmpty {
            header("Settings")
            for a in actions {
                let r = ListRow(title: a.title, subtitle: nil, icon: Theme.symbol(a.symbol, 16)?.tinted(Theme.text) ?? NSImage(), iconSize: 20)
                r.onClick = { [weak self] in self?.panel.dismiss(); a.run() }
                add(r, h: 38)
            }
        }
        if resultRows.isEmpty {
            let l = makeLabel("No results for “\(q)”", 13, color: Theme.secondaryText)
            l.frame = NSRect(x: 52, y: 20, width: 500, height: 20); doc.addSubview(l)
        }
        doc.frame = NSRect(x: 0, y: 0, width: W, height: max(y + 16, results.bounds.height))
        selection = 0
    }

    // MARK: footer & actions

    private func buildFooter(_ c: NSView) {
        let footer = NSView(frame: NSRect(x: 0, y: H - 64, width: W, height: 64))
        footer.wantsLayer = true
        footer.layer?.backgroundColor = Theme.flyoutFooter.cgColor
        let line = NSView(frame: NSRect(x: 0, y: 0, width: W, height: 1)); line.wantsLayer = true
        line.layer?.backgroundColor = Theme.stroke.cgColor
        footer.addSubview(line)
        footer.autoresizingMask = [.minYMargin]
        c.addSubview(footer)
        let user = UserButton()
        user.frame = NSRect(x: 40, y: H - 64 + 12, width: 220, height: 40)
        user.onClick = { [weak self] in self?.panel.dismiss(); SettingsManager.shared.open("accounts") }
        user.autoresizingMask = [.minYMargin]
        c.addSubview(user)
        let power = HoverGlyph(symbol: "power", size: 15)
        power.frame = NSRect(x: W - 40 - 40, y: H - 64 + 12, width: 40, height: 40)
        power.toolTip = "Power"
        power.onClick = { [weak self, weak power] in
            guard let self, let power else { return }
            let m = NSMenu()
            m.addItem(ClosureItem("Sleep") { [weak self] in self?.panel.dismiss(); Session.sleep() })
            m.addItem(ClosureItem("Shut down") { [weak self] in self?.panel.dismiss(); Session.shutdown() })
            m.addItem(ClosureItem("Restart") { [weak self] in self?.panel.dismiss(); Session.restart() })
            m.addItem(ClosureItem("Sign out") { [weak self] in self?.panel.dismiss(); Session.logout() })
            m.addItem(.separator())
            m.addItem(ClosureItem("Exit WinShell (restore macOS desktop)") { Session.disable() })
            m.appearance = Theme.appearance
            m.popUp(positioning: nil, at: NSPoint(x: 0, y: 0), in: power)
        }
        power.autoresizingMask = [.minYMargin]
        c.addSubview(power)
    }

    private func launch(_ url: URL) {
        panel.dismiss()
        TaskActions.launch(url)
    }

    private func appMenu(_ url: URL, from view: NSView, event: NSEvent, inStart: Bool) {
        let m = NSMenu()
        m.addItem(ClosureItem("Open") { [weak self] in self?.launch(url) })
        if inStart {
            m.addItem(ClosureItem("Unpin from Start") { [weak self] in
                guard let self else { return }
                self.setPinned(self.pinnedPaths.filter { $0 != url.path }); self.showHome() })
        } else if !pinnedPaths.contains(url.path) {
            m.addItem(ClosureItem("Pin to Start") { [weak self] in guard let self else { return }; self.setPinned(self.pinnedPaths + [url.path]) })
        }
        if AppModel.shared.isPinned(url.path) { m.addItem(ClosureItem("Unpin from taskbar") { AppModel.shared.unpin(url.path) }) }
        else { m.addItem(ClosureItem("Pin to taskbar") { AppModel.shared.pin(url) }) }
        m.addItem(.separator())
        m.addItem(ClosureItem("Open file location") { NSWorkspace.shared.activateFileViewerSelecting([url]) })
        m.appearance = Theme.appearance
        NSMenu.popUpContextMenu(m, with: event, for: view)
    }
}

// MARK: - Start menu controls

final class StartTile: HoverControl {
    let url: URL
    private let name: String
    private let icon: NSImage
    init(url: URL) {
        self.url = url
        name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        icon = IconTheme.icon(forAppAt: url)
        super.init(frame: .zero)
        toolTip = name
        fillInset = NSEdgeInsets(top: 2, left: 4, bottom: 2, right: 4)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let s: CGFloat = isPressed ? 28 : 32
        icon.draw(in: NSRect(x: (bounds.width - s) / 2, y: 16 + (32 - s) / 2, width: s, height: s), from: .zero, operation: .sourceOver,
                  fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        let ps = NSMutableParagraphStyle(); ps.alignment = .center; ps.lineBreakMode = .byTruncatingTail
        (name as NSString).draw(in: NSRect(x: 6, y: 56, width: bounds.width - 12, height: 16),
                                withAttributes: [.font: Theme.font(12), .foregroundColor: Theme.text, .paragraphStyle: ps])
    }
}

final class ListRow: HoverControl {
    let title: String, subtitle: String?, icon: NSImage, iconSize: CGFloat
    init(title: String, subtitle: String?, icon: NSImage, iconSize: CGFloat) {
        self.title = title; self.subtitle = subtitle; self.icon = icon; self.iconSize = iconSize
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if isSelected {
            Theme.accent.setFill()
            NSBezierPath(roundedRect: NSRect(x: 0, y: bounds.midY - 8, width: 3, height: 16), xRadius: 1.5, yRadius: 1.5).fill()
        }
        let s = iconSize
        icon.draw(in: NSRect(x: 16, y: (bounds.height - s) / 2, width: s, height: s), from: .zero, operation: .sourceOver,
                  fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        let x = 16 + s + 12
        let ps = NSMutableParagraphStyle(); ps.lineBreakMode = .byTruncatingTail
        if let subtitle {
            (title as NSString).draw(in: NSRect(x: x, y: bounds.midY - 17, width: bounds.width - x - 8, height: 17),
                                     withAttributes: [.font: Theme.font(13), .foregroundColor: Theme.text, .paragraphStyle: ps])
            (subtitle as NSString).draw(in: NSRect(x: x, y: bounds.midY + 1, width: bounds.width - x - 8, height: 16),
                                        withAttributes: [.font: Theme.font(11.5), .foregroundColor: Theme.secondaryText, .paragraphStyle: ps])
        } else {
            (title as NSString).draw(in: NSRect(x: x, y: bounds.midY - 9, width: bounds.width - x - 8, height: 18),
                                     withAttributes: [.font: Theme.font(13), .foregroundColor: Theme.text, .paragraphStyle: ps])
        }
    }
}

final class PillButton: HoverControl {
    let title: String, chevron: Bool, leading: Bool
    init(title: String, chevron: Bool, leading: Bool = false) {
        self.title = title; self.chevron = chevron; self.leading = leading
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func backgroundFill() -> NSColor? { isPressed ? Theme.pressed : isHovered ? Theme.hover.blended(withFraction: 0.4, of: Theme.fieldFill) : Theme.fieldFill }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        Theme.stroke.setStroke()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4).stroke()
        let attrs: [NSAttributedString.Key: Any] = [.font: Theme.font(12), .foregroundColor: Theme.text]
        let tw = (title as NSString).size(withAttributes: attrs).width
        let glyph = Theme.symbol(leading ? "chevron.left" : "chevron.right", 9, .semibold)?.tinted(Theme.text)
        let total = tw + ((chevron || leading) ? 14 : 0)
        var x = (bounds.width - total) / 2
        if leading, let g = glyph { g.draw(in: NSRect(x: x, y: (bounds.height - g.size.height) / 2, width: g.size.width, height: g.size.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil); x += 14 }
        (title as NSString).draw(at: NSPoint(x: x, y: (bounds.height - 15) / 2), withAttributes: attrs)
        if chevron, let g = glyph { g.draw(in: NSRect(x: x + tw + 6, y: (bounds.height - g.size.height) / 2, width: g.size.width, height: g.size.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil) }
    }
}

final class UserButton: HoverControl {
    private let name = NSFullUserName()
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let r = NSRect(x: 8, y: 4, width: 32, height: 32)
        Theme.accent.withAlphaComponent(0.85).setFill()
        NSBezierPath(ovalIn: r).fill()
        let initials = name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
        let ps = NSMutableParagraphStyle(); ps.alignment = .center
        (initials as NSString).draw(in: NSRect(x: r.minX, y: r.minY + 8, width: 32, height: 16),
                                    withAttributes: [.font: Theme.font(12, .semibold), .foregroundColor: NSColor.white, .paragraphStyle: ps])
        (name as NSString).draw(at: NSPoint(x: 52, y: 11), withAttributes: [.font: Theme.font(12.5), .foregroundColor: Theme.text])
    }
}
