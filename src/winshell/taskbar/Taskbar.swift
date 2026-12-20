import AppKit

final class TaskbarPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// One taskbar per display, docked to the bottom edge.
final class TaskbarController {
    let screen: NSScreen
    let panel: TaskbarPanel
    let view: TaskbarView

    init(screen: NSScreen) {
        self.screen = screen
        let f = NSRect(x: screen.frame.minX, y: screen.frame.minY, width: screen.frame.width, height: Theme.taskbarHeight)
        panel = TaskbarPanel(contentRect: f, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = shellLevel
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        view = TaskbarView(frame: NSRect(origin: .zero, size: f.size), screen: screen)
        view.autoresizingMask = [.width, .height]
        panel.contentView = view
        panel.orderFrontRegardless()
    }
    func close() { panel.orderOut(nil); panel.close() }
}

final class TaskbarView: NSView {
    let screen: NSScreen
    private let material: MaterialView
    private let topLine = CALayer()
    private let startButton = GlyphButton { IconTheme.startGlyph(size: 20) }
    private let searchButton = SearchBox()
    private let taskViewButton = GlyphButton { IconTheme.taskViewGlyph(size: 20, color: Theme.text) }
    private var appButtons: [String: AppButton] = [:]
    private var order: [String] = []
    private let overflowButton = GlyphButton(symbol: "ellipsis", size: 14)
    private var overflowKeys: [String] = []
    let tray: TrayView

    init(frame: NSRect, screen: NSScreen) {
        self.screen = screen
        material = MaterialView(frame: frame, radius: 0, stroke: false) { Theme.taskbarTint }
        tray = TrayView(frame: .zero, screen: screen)
        super.init(frame: frame)
        wantsLayer = true
        material.autoresizingMask = [.width, .height]
        addSubview(material)
        layer?.addSublayer(topLine)
        startButton.toolTip = "Start"
        startButton.onClick = { [weak self] in guard let self else { return }; Shell.startMenu.toggle(on: self.screen, anchorX: self.window!.frame.minX + self.startButton.frame.minX) }
        searchButton.toolTip = "Search"
        searchButton.onClick = { [weak self] in guard let self else { return }; Shell.startMenu.toggle(on: self.screen, anchorX: self.window!.frame.minX + self.startButton.frame.minX, searchFocus: true) }
        taskViewButton.toolTip = "Task View"
        taskViewButton.onClick = { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app")) }
        overflowButton.toolTip = "See more"
        overflowButton.onClick = { [weak self] in self?.showOverflow() }
        [startButton, searchButton, taskViewButton, overflowButton, tray].forEach(addSubview)
        NotificationCenter.default.addObserver(forName: .winShellModelChanged, object: nil, queue: .main) { [weak self] _ in self?.reload() }
        reload()
    }
    required init?(coder: NSCoder) { fatalError() }

    func refreshTheme() {
        material.refresh()
        topLine.backgroundColor = Theme.stroke.cgColor
        subviews.forEach { $0.needsDisplay = true }
        tray.refreshTheme()
    }

    func reload() {
        let model = AppModel.shared
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        var seen = Set<String>()
        order = []
        for item in model.items {
            seen.insert(item.key); order.append(item.key)
            let b = appButtons[item.key] ?? {
                let nb = AppButton(); addSubview(nb); appButtons[item.key] = nb; return nb
            }()
            let pid = item.app?.processIdentifier
            b.configure(item: item,
                        active: item.shell == "explorer" ? ExplorerManager.shared.isActive : item.shell == "settings" ? SettingsManager.shared.isActive : pid != nil && pid == front && !(item.app?.isHidden ?? true),
                        windows: pid.flatMap { model.windowCounts[$0] } ?? 0)
        }
        for (k, b) in appButtons where !seen.contains(k) { b.removeFromSuperview(); appButtons[k] = nil }
        refreshTheme()
        needsLayout = true
    }

    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        topLine.frame = NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)
        CATransaction.commit()

        let trayWidth = tray.fittingWidth
        tray.frame = NSRect(x: bounds.width - trayWidth, y: 0, width: trayWidth, height: bounds.height)

        let bw = Theme.taskButton.width, bh = Theme.taskButton.height
        let y = (bounds.height - bh) / 2
        let maxCenter = bounds.width - trayWidth - 24 // may shift left of center, like Windows when crowded
        let showSearch = WinPrefs.taskbarSearch, showTV = WinPrefs.taskbarTaskView
        let searchW = showSearch ? SearchBox.width : 0
        let fixed = 1 + (showSearch ? 1 : 0) + (showTV ? 1 : 0)
        let fixedExtra = showSearch ? searchW - bw : 0  // the search box is wider than a button
        let maxSlots = max(fixed + 1, Int((maxCenter - fixedExtra) / (bw + 4)))
        var keys = order
        overflowKeys = []
        if keys.count + fixed > maxSlots {
            let keep = maxSlots - fixed - 1
            overflowKeys = Array(keys[keep...]); keys = Array(keys[..<keep])
        }
        let slots = fixed + keys.count + (overflowKeys.isEmpty ? 0 : 1)
        let total = CGFloat(slots) * bw + CGFloat(slots - 1) * 4 + fixedExtra
        var x = floor((bounds.width - total) / 2)
        x = WinPrefs.taskbarLeft ? 12 : max(12, min(x, tray.frame.minX - 12 - total))
        startButton.frame = NSRect(x: x, y: y, width: bw, height: bh); x += bw + 4
        searchButton.isHidden = !showSearch; taskViewButton.isHidden = !showTV
        if showSearch { searchButton.frame = NSRect(x: x, y: (bounds.height - 32) / 2, width: searchW, height: 32); x += searchW + 4 }
        if showTV { taskViewButton.frame = NSRect(x: x, y: y, width: bw, height: bh); x += bw + 4 }
        for k in order { appButtons[k]?.isHidden = !keys.contains(k) }
        for k in keys { appButtons[k]?.frame = NSRect(x: x, y: y, width: bw, height: bh); x += bw + 4 }
        overflowButton.isHidden = overflowKeys.isEmpty
        if !overflowKeys.isEmpty { overflowButton.frame = NSRect(x: x, y: y, width: bw, height: bh) }
    }

    private func showOverflow() {
        let menu = NSMenu()
        for k in overflowKeys {
            guard let item = AppModel.shared.items.first(where: { $0.key == k }) else { continue }
            let mi = NSMenuItem(title: item.name, action: nil, keyEquivalent: "")
            mi.image = { let i = item.icon.copy() as! NSImage; i.size = NSSize(width: 16, height: 16); return i }()
            mi.representedObject = item.key
            mi.target = OverflowTarget.shared; mi.action = #selector(OverflowTarget.pick(_:))
            menu.addItem(mi)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: overflowButton.frame.minX, y: bounds.height), in: self)
    }
}

final class OverflowTarget: NSObject {
    static let shared = OverflowTarget()
    @objc func pick(_ s: NSMenuItem) {
        guard let k = s.representedObject as? String, let item = AppModel.shared.items.first(where: { $0.key == k }) else { return }
        TaskActions.primaryClick(item)
    }
}

/// Start / Task View / overflow buttons.
final class GlyphButton: HoverControl {
    private let image: () -> NSImage?
    init(image: @escaping () -> NSImage?) { self.image = image; super.init(frame: .zero) }
    convenience init(symbol: String, size: CGFloat) { self.init { Theme.symbol(symbol, size, .medium)?.tinted(Theme.text) } }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let img = image() else { return }
        let scale: CGFloat = isPressed ? 0.86 : 1
        let s = NSSize(width: img.size.width * scale, height: img.size.height * scale)
        img.draw(in: NSRect(x: (bounds.width - s.width) / 2, y: (bounds.height - s.height) / 2, width: s.width, height: s.height))
    }
}

/// An application button: icon, running/active indicator pill, Windows-style context menu.
final class AppButton: HoverControl {
    private var item: TaskItem?
    private var active = false
    private var windows = 0

    func configure(item: TaskItem, active: Bool, windows: Int) {
        self.item = item; self.active = active; self.windows = windows
        toolTip = item.name
        onClick = { TaskActions.primaryClick(item) }
        onRightClick = { [weak self] e in self?.showMenu(e) }
        needsDisplay = true
    }

    override func backgroundFill() -> NSColor? {
        if isPressed { return Theme.pressed }
        if active { return isHovered ? Theme.hover.blended(withFraction: 0.5, of: Theme.activeFill) : Theme.activeFill }
        return isHovered ? Theme.hover : nil
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let item else { return }
        if active && !isPressed { // Windows 11 draws a hairline edge around the active app's button
            Theme.stroke.setStroke()
            let p = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: cornerRadius, yRadius: cornerRadius)
            p.lineWidth = 1; p.stroke()
        }
        let s = Theme.taskIcon * (isPressed ? 0.86 : 1)
        let r = NSRect(x: (bounds.width - s) / 2, y: (bounds.height - s) / 2 - 1, width: s, height: s)
        item.icon.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        if item.isRunning {
            let w: CGFloat = active ? 16 : 6
            let pill = NSRect(x: (bounds.width - w) / 2, y: bounds.height - 3, width: w, height: 3)
            (active ? Theme.accent : Theme.indicatorIdle).setFill()
            NSBezierPath(roundedRect: pill, xRadius: 1.5, yRadius: 1.5).fill()
        }
    }

    private func showMenu(_ e: NSEvent) {
        guard let item else { return }
        let menu = NSMenu()
        if item.shell == "settings" {
            menu.addItem(ClosureItem("Settings") { SettingsManager.shared.open() })
            menu.addItem(ClosureItem("Unpin from taskbar") { AppModel.shared.unpin(item.key) })
            if SettingsManager.shared.hasWindows { menu.addItem(.separator()); menu.addItem(ClosureItem("Close window") { SettingsManager.shared.controller?.window.performClose(nil) }) }
            menu.appearance = Theme.appearance
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -4), in: self)
            return
        }
        if item.shell == "explorer" {
            for c in ExplorerManager.shared.windows {
                menu.addItem(ClosureItem(c.window.title) { NSApp.activate(ignoringOtherApps: true); c.window.deminiaturize(nil); c.window.makeKeyAndOrderFront(nil) })
            }
            if ExplorerManager.shared.hasWindows { menu.addItem(.separator()) }
            menu.addItem(ClosureItem("File Explorer") { ExplorerManager.shared.newWindow() })
            menu.addItem(ClosureItem("Unpin from taskbar") { AppModel.shared.unpin(item.key) })
            if ExplorerManager.shared.hasWindows {
                menu.addItem(.separator())
                menu.addItem(ClosureItem(ExplorerManager.shared.windows.count > 1 ? "Close all windows" : "Close window") { ExplorerManager.shared.windows.forEach { $0.window.performClose(nil) } })
            }
            menu.appearance = Theme.appearance
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -4), in: self)
            return
        }
        if let app = item.app, !app.isTerminated {
            let wins = AX.windows(pid: app.processIdentifier)
            for w in wins {
                let t = AX.title(w)
                menu.addItem(ClosureItem(t.isEmpty ? item.name : t) { TaskActions.focus(app, window: w) })
            }
            if !wins.isEmpty { menu.addItem(.separator()) }
        }
        menu.addItem(ClosureItem(item.name) { TaskActions.launch(item.url) })
        if let url = item.url {
            if item.pinned { menu.addItem(ClosureItem("Unpin from taskbar") { AppModel.shared.unpin(item.key) }) }
            else { menu.addItem(ClosureItem("Pin to taskbar") { AppModel.shared.pin(url) }) }
        }
        if let app = item.app, !app.isTerminated {
            menu.addItem(.separator())
            menu.addItem(ClosureItem("Close window") { app.terminate() })
            let fq = ClosureItem("Force quit") { app.forceTerminate() }
            fq.isAlternate = true; fq.keyEquivalentModifierMask = .option
            menu.addItem(fq)
        }
        menu.appearance = Theme.appearance
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -4), in: self)
    }
}

/// NSMenuItem that runs a closure.
final class ClosureItem: NSMenuItem {
    private let block: () -> Void
    init(_ title: String, _ block: @escaping () -> Void) {
        self.block = block
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func fire() { block() }
}

/// Windows 11 taskbar search box (pill with magnifier and placeholder).
final class SearchBox: HoverControl {
    static let width: CGFloat = 196
    override init(frame: NSRect) { super.init(frame: frame); cornerRadius = 16; toolTip = "Search" }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 0.5, dy: 0.5)
        let p = NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2)
        let base = Theme.isDark ? NSColor(white: 1, alpha: isHovered ? 0.10 : 0.065) : NSColor(white: 1, alpha: isHovered ? 0.95 : 0.78)
        (isPressed ? base.withAlphaComponent(base.alphaComponent * 0.7) : base).setFill(); p.fill()
        Theme.stroke.setStroke(); p.lineWidth = 1; p.stroke()
        if let g = Theme.symbol("magnifyingglass", 13, .medium)?.tinted(Theme.text) {
            g.draw(in: NSRect(x: 14, y: (bounds.height - g.size.height) / 2, width: g.size.width, height: g.size.height),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        ("Search" as NSString).draw(at: NSPoint(x: 38, y: (bounds.height - 17) / 2),
                                    withAttributes: [.font: Theme.font(13), .foregroundColor: Theme.secondaryText])
    }
}
