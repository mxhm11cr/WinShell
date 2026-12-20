import AppKit
import IOBluetooth

/// Windows 11 (24H2) Quick Settings: split toggle tiles, brightness and volume sliders, a
/// battery/settings footer, and the sub-pages Windows slides in — Wi-Fi network list
/// (real CoreWLAN scan + join), Bluetooth devices, and sound output selection (CoreAudio).
final class QuickSettingsController {
    static let width: CGFloat = 360
    private let panel = FlyoutPanel(size: NSSize(width: QuickSettingsController.width, height: QSMain.height))
    private var page: NSView?
    private var observers: [Any] = []

    init() {
        for n in [Notification.Name.winShellAudioChanged, .winShellPowerChanged, .winShellNetworkChanged] {
            observers.append(NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in
                guard let self, self.panel.isVisible else { return }
                (self.page as? QSPage)?.refresh()
            })
        }
    }

    func toggle(on screen: NSScreen, rightEdge: CGFloat) {
        if panel.isVisible { panel.dismiss(); return }
        if panel.recentlyDismissed { return }
        Shell.dismissFlyouts(except: panel)
        show(QSMain(qs: self), animated: false)
        panel.present(on: screen, x: rightEdge - QuickSettingsController.width - 12)
    }
    func dismiss() { panel.dismiss() }
    var flyout: FlyoutPanel { panel }

    /// Replace the visible page. Sub-pages slide in from the right; going back slides left.
    func show(_ v: NSView & QSPage, animated: Bool, back: Bool = false) {
        let old = page
        page = v
        let h = v.preferredHeight
        if panel.frame.height != h { panel.setHeight(h, animated: animated && panel.isVisible) }
        v.frame = NSRect(x: 0, y: 0, width: QuickSettingsController.width, height: h)
        v.autoresizingMask = [.width]   // fixed height: the panel resizes around it, top-anchored
        panel.content.addSubview(v)
        v.refresh()
        guard animated, let old else { old?.removeFromSuperview(); return }
        v.wantsLayer = true; old.wantsLayer = true
        let dx: CGFloat = back ? -40 : 40
        v.alphaValue = 0; v.frame.origin.x = dx
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2; ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0, 0, 0, 1)
            v.animator().alphaValue = 1; v.animator().frame.origin.x = 0
            old.animator().alphaValue = 0; old.animator().frame.origin.x = -dx
        }, completionHandler: { old.removeFromSuperview() })
    }
    func openPage(_ id: String) {
        switch id {
        case "wifi": show(QSWiFiPage(qs: self), animated: true)
        case "bluetooth": show(QSBluetoothPage(qs: self), animated: true)
        case "sound": show(QSSoundPage(qs: self), animated: true)
        default: show(QSMain(qs: self), animated: true, back: true)
        }
    }
    func openSettings(_ page: String) { panel.dismiss(); SettingsManager.shared.open(page) }
}

protocol QSPage: AnyObject { var preferredHeight: CGFloat { get }; func refresh() }

// MARK: - Main page

final class QSMain: FlippedView, QSPage {
    static let height: CGFloat = 352
    var preferredHeight: CGFloat { QSMain.height }
    private weak var qs: QuickSettingsController?
    private var tiles: [QSTile] = []
    private let brightness = WinSlider(), volume = WinSlider()
    private let muteButton = QSGlyphButton(glyph: 0xE995)
    private let outputButton = QSGlyphButton(glyph: 0xE76C)
    private let battery = QSBatteryButton()
    private let gear = QSGlyphButton(glyph: 0xE713)

    init(qs: QuickSettingsController) {
        self.qs = qs
        super.init(frame: .zero)
        let wifi = QSTile(title: "Wi-Fi", glyph: { WiFi.isOn ? 0xE701 : 0xEB55 }, isOn: { WiFi.isOn }, split: true)
        wifi.bars = { WiFiScan.currentBars }
        wifi.subtitle = { WiFi.isOn ? (WiFi.ssid ?? (WiFi.isConnected ? "Connected" : "Wi-Fi")) : "Wi-Fi" }
        wifi.onToggle = { WiFi.setPower(!WiFi.isOn) }
        wifi.onMore = { qs.openPage("wifi") }
        let bt = QSTile(title: "Bluetooth", glyph: { 0xE702 }, isOn: { BT.isOn }, split: true)
        bt.onToggle = { qs.openPage("bluetooth") }
        bt.onMore = { qs.openPage("bluetooth") }
        let saver = QSTile(title: "Energy saver", glyph: { 0xE8BE }, isOn: { ProcessInfo.processInfo.isLowPowerModeEnabled }, split: false)
        saver.onToggle = { QSMain.mac("com.apple.Battery-Settings.extension") }
        let night = QSTile(title: "Night light", glyph: { 0xE708 }, isOn: { false }, split: false)
        night.onToggle = { QSMain.mac("com.apple.Displays-Settings.extension") }
        let dnd = QSTile(title: "Do not disturb", glyph: { 0xE7ED }, isOn: { false }, split: false)
        dnd.onToggle = { QSMain.mac("com.apple.Focus-Settings.extension") }
        let a11y = QSTile(title: "Accessibility", glyph: { 0xE776 }, isOn: { false }, split: false, chevron: true)
        a11y.onToggle = { QSMain.mac("com.apple.Accessibility-Settings.extension") }
        tiles = [wifi, bt, saver, night, dnd, a11y]
        for (i, t) in tiles.enumerated() {
            t.frame = NSRect(x: 22 + CGFloat(i % 3) * 108, y: 24 + CGFloat(i / 3) * 84, width: 96, height: 76)
            addSubview(t)
        }
        // sliders
        let bIcon = QSGlyphButton(glyph: 0xE706); bIcon.isEnabled = false
        bIcon.frame = NSRect(x: 20, y: 202, width: 36, height: 36)
        brightness.frame = NSRect(x: 58, y: 210, width: 236, height: 20)
        brightness.onChange = { DisplayBrightness.set($0) }
        muteButton.frame = NSRect(x: 20, y: 250, width: 36, height: 36)
        muteButton.onClick = { [weak self] in SystemAudio.muted.toggle(); self?.refresh() }
        muteButton.toolTip = "Mute"
        volume.frame = NSRect(x: 58, y: 258, width: 236, height: 20)
        volume.onChange = { [weak self] v in SystemAudio.volume = v; self?.updateVolumeGlyph() }
        outputButton.frame = NSRect(x: 304, y: 250, width: 36, height: 36)
        outputButton.onClick = { qs.openPage("sound") }
        outputButton.toolTip = "Select a sound output"
        if DisplayBrightness.isAvailable { [bIcon, brightness].forEach(addSubview) }
        [muteButton, volume, outputButton].forEach(addSubview)
        // footer
        let footer = QSFooter(frame: NSRect(x: 0, y: QSMain.height - 48, width: QuickSettingsController.width, height: 48))
        addSubview(footer)
        battery.frame = NSRect(x: 12, y: 6, width: 170, height: 36)
        battery.onClick = { qs.openSettings("power") }
        footer.addSubview(battery)
        gear.frame = NSRect(x: QuickSettingsController.width - 52, y: 6, width: 36, height: 36)
        gear.onClick = { qs.openSettings("home") }
        gear.toolTip = "All settings"
        footer.addSubview(gear)
    }
    required init?(coder: NSCoder) { fatalError() }
    static func mac(_ pane: String) { Shell.dismissFlyouts(); SystemServicesOpen.pane(pane) }

    func refresh() {
        tiles.forEach { $0.needsDisplay = true }
        if let v = DisplayBrightness.get() { brightness.value = v }
        volume.value = SystemAudio.muted ? 0 : SystemAudio.volume
        updateVolumeGlyph()
        battery.isHidden = !Battery.status().present
        battery.needsDisplay = true
    }
    private func updateVolumeGlyph() { muteButton.glyph = VolumeGlyph.current; muteButton.needsDisplay = true }
}

enum SystemServicesOpen { static func pane(_ id: String) { openSettings(id) } }

enum VolumeGlyph {
    static var current: UInt32 {
        let v = SystemAudio.volume
        if SystemAudio.muted || v == 0 { return 0xE74F }
        return v < 0.34 ? 0xE993 : v < 0.67 ? 0xE994 : 0xE995
    }
}

/// Draws Wi-Fi signal like Windows: the full fan dimmed, the received bars on top.
enum SignalGlyph {
    static func draw(bars: Int, in r: NSRect, size: CGFloat, color: NSColor) {
        guard bars < 4 else { Fluent.drawGlyph(0xE701, in: r, size: size, color: color); return }
        Fluent.drawGlyph(0xE701, in: r, size: size, color: color.withAlphaComponent(0.3))
        let g: UInt32 = [0xE871, 0xE872, 0xE873, 0xE874][max(0, bars)]
        if bars > 0 { Fluent.drawGlyph(g, in: r, size: size, color: color) }
    }
}

/// Windows 11 tile: rounded button (accent when on) with an optional chevron half that opens
/// the tile's page, and the label underneath.
final class QSTile: NSView {
    let title: String
    let glyph: () -> UInt32
    let isOn: () -> Bool
    let split: Bool, chevron: Bool
    var bars: (() -> Int)?
    var subtitle: (() -> String)?
    var onToggle: (() -> Void)?
    var onMore: (() -> Void)?
    private var hoverPart = 0, pressedPart = 0 // 1 main, 2 chevron
    init(title: String, glyph: @escaping () -> UInt32, isOn: @escaping () -> Bool, split: Bool, chevron: Bool = false) {
        self.title = title; self.glyph = glyph; self.isOn = isOn; self.split = split; self.chevron = chevron
        super.init(frame: .zero)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    private var button: NSRect { NSRect(x: 0, y: 0, width: bounds.width, height: 48) }
    private var splitX: CGFloat { bounds.width - 34 }
    private func part(_ p: NSPoint) -> Int { button.contains(p) ? (split && p.x >= splitX ? 2 : 1) : 0 }
    override func mouseMoved(with e: NSEvent) { let p = part(convert(e.locationInWindow, from: nil)); if p != hoverPart { hoverPart = p; needsDisplay = true } }
    override func mouseExited(with e: NSEvent) { hoverPart = 0; needsDisplay = true }
    override func mouseDown(with e: NSEvent) { pressedPart = part(convert(e.locationInWindow, from: nil)); needsDisplay = true }
    override func mouseUp(with e: NSEvent) {
        let p = part(convert(e.locationInWindow, from: nil)); let was = pressedPart
        pressedPart = 0; needsDisplay = true
        guard p == was else { return }
        if p == 2 { onMore?() } else if p == 1 { onToggle?(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.needsDisplay = true } }
    }
    override func draw(_ dirtyRect: NSRect) {
        let on = isOn()
        let fg: NSColor = on ? (Theme.isDark ? .black : .white) : Theme.text
        let base = on ? Theme.accent : Theme.fieldFill
        let r = button.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4)
        base.setFill(); path.fill()
        if hoverPart > 0 || pressedPart > 0 {
            NSGraphicsContext.saveGraphicsState(); path.addClip()
            let tint = (on ? NSColor.white : Theme.text).withAlphaComponent(pressedPart > 0 ? 0.04 : 0.07)
            tint.setFill()
            let part = pressedPart > 0 ? pressedPart : hoverPart
            (split ? (part == 2 ? NSRect(x: splitX, y: 0, width: bounds.width - splitX, height: 48) : NSRect(x: 0, y: 0, width: splitX, height: 48)) : button).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        (on ? NSColor.black.withAlphaComponent(0.1) : Theme.stroke).setStroke(); path.lineWidth = 1; path.stroke()
        let iconArea = split ? NSRect(x: 0, y: 0, width: splitX, height: 48) : (chevron ? NSRect(x: 0, y: 0, width: splitX, height: 48) : button)
        if let bars {
            SignalGlyph.draw(bars: isOn() ? bars() : 4, in: iconArea, size: 16, color: fg)
        } else {
            Fluent.drawGlyph(glyph(), in: iconArea, size: 16, color: fg)
        }
        if split || chevron {
            if split { (on ? NSColor.black.withAlphaComponent(0.12) : Theme.stroke).setFill(); NSRect(x: splitX, y: 12, width: 1, height: 24).fill() }
            Fluent.drawGlyph(0xE76C, in: NSRect(x: splitX, y: 0, width: bounds.width - splitX, height: 48), size: 11, color: fg)
        }
        let ps = NSMutableParagraphStyle(); ps.alignment = .center; ps.lineBreakMode = .byTruncatingTail
        let label = subtitle?() ?? title
        (label as NSString).draw(in: NSRect(x: -4, y: 54, width: bounds.width + 8, height: 18),
                                 withAttributes: [.font: Theme.font(12), .foregroundColor: Theme.text, .paragraphStyle: ps])
    }
}

/// 36×36 subtle glyph button (mute, output, settings, back).
final class QSGlyphButton: HoverControl {
    var glyph: UInt32
    var isEnabled = true
    var glyphSize: CGFloat = 16
    init(glyph: UInt32) { self.glyph = glyph; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        if isEnabled { super.draw(dirtyRect) }
        Fluent.drawGlyph(glyph, in: bounds, size: glyphSize, color: Theme.text)
    }
    override func mouseDown(with event: NSEvent) { if isEnabled { super.mouseDown(with: event) } }
    override func mouseUp(with event: NSEvent) { if isEnabled { super.mouseUp(with: event) } }
}

final class QSBatteryButton: HoverControl {
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let b = Battery.status()
        Fluent.drawGlyph(WindowsAssets.batteryGlyph(percent: b.percent, charging: b.charging || b.onAC), in: NSRect(x: 6, y: 0, width: 28, height: bounds.height), size: 16, color: Theme.text)
        ("\(b.percent)%" as NSString).draw(at: NSPoint(x: 38, y: (bounds.height - 16) / 2), withAttributes: [.font: Theme.font(12), .foregroundColor: Theme.text])
        toolTip = "Battery: \(b.percent)%" + (PowerMonitor.timeText.map { " · \($0)" } ?? "")
    }
}

final class QSFooter: FlippedView {
    override func draw(_ dirtyRect: NSRect) {
        Theme.flyoutFooter.setFill(); bounds.fill()
        Theme.stroke.setFill(); NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
    }
}

// MARK: - Sub-pages

/// Header (back arrow, title, optional trailing control), scrolling list, footer link.
class QSListPage: FlippedView, QSPage {
    weak var qs: QuickSettingsController?
    let list = FlippedView()
    let scroll = NSScrollView()
    private let back = QSGlyphButton(glyph: 0xE72B)
    private let titleLabel: NSTextField
    let footerLink: QSLinkButton
    private var footer: NSView?
    override func layout() {
        super.layout()
        let h = bounds.height
        footer?.frame = NSRect(x: 0, y: h - 48, width: bounds.width, height: 48)
        scroll.frame = NSRect(x: 0, y: 60, width: bounds.width, height: h - 60 - 48)
        list.frame.size.height = max(list.frame.height, scroll.frame.height)
    }
    var preferredHeight: CGFloat { 440 }
    init(qs: QuickSettingsController, title: String, footer: String, settingsPage: String) {
        self.qs = qs
        titleLabel = makeLabel(title, 14, .semibold)
        footerLink = QSLinkButton(title: footer)
        super.init(frame: NSRect(x: 0, y: 0, width: QuickSettingsController.width, height: 440))
        back.frame = NSRect(x: 12, y: 14, width: 36, height: 36)
        back.onClick = { qs.openPage("main") }
        titleLabel.frame = NSRect(x: 54, y: 22, width: 200, height: 20)
        scroll.frame = NSRect(x: 0, y: 60, width: QuickSettingsController.width, height: 440 - 60 - 48)
        scroll.drawsBackground = false; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.scrollerStyle = .overlay
        scroll.documentView = list
        let foot = QSFooter(frame: NSRect(x: 0, y: 440 - 48, width: QuickSettingsController.width, height: 48))
        self.footer = foot
        footerLink.frame = NSRect(x: 12, y: 6, width: 200, height: 36)
        footerLink.onClick = { qs.openSettings(settingsPage) }
        foot.addSubview(footerLink)
        [back, titleLabel, scroll, foot].forEach(addSubview)
    }
    required init?(coder: NSCoder) { fatalError() }
    func setRows(_ rows: [NSView]) {
        list.subviews.forEach { $0.removeFromSuperview() }
        var y: CGFloat = 0
        for r in rows {
            r.frame = NSRect(x: 12, y: y, width: QuickSettingsController.width - 24, height: r.frame.height)
            list.addSubview(r); y += r.frame.height + 4
        }
        list.frame = NSRect(x: 0, y: 0, width: QuickSettingsController.width, height: max(y, scroll.frame.height))
    }
    func message(_ text: String, height: CGFloat = 60) -> NSView {
        let l = makeLabel(text, 12, color: Theme.secondaryText)
        l.maximumNumberOfLines = 3; l.lineBreakMode = .byWordWrapping
        l.frame = NSRect(x: 0, y: 0, width: QuickSettingsController.width - 48, height: height)
        let v = FlippedView(frame: NSRect(x: 0, y: 0, width: 0, height: height)); l.frame.origin = NSPoint(x: 12, y: 8); v.addSubview(l)
        return v
    }
    func refresh() {}
}

final class QSLinkButton: HoverControl {
    let title: String
    init(title: String) { self.title = title; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        (title as NSString).draw(at: NSPoint(x: 10, y: (bounds.height - 16) / 2), withAttributes: [.font: Theme.font(12), .foregroundColor: Theme.text])
    }
}

/// Wi-Fi: on/off switch, live scan results with signal and lock, expand to connect.
final class QSWiFiPage: QSListPage {
    private let power = QSSwitch()
    private var expanded: String?
    private var password: NSSecureTextField?
    private var status: [String: String] = [:]
    private var timer: Timer?
    init(qs: QuickSettingsController) {
        super.init(qs: qs, title: "Wi-Fi", footer: "More Wi-Fi settings", settingsPage: "wifi")
        power.frame = NSRect(x: QuickSettingsController.width - 64, y: 20, width: 44, height: 22)
        power.onChange = { [weak self] on in WiFi.setPower(on); DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self?.rescan() } }
        addSubview(power)
        LocationAccess.shared.request { [weak self] in self?.rescan() }
        rescan()
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            guard let self, self.window != nil else { self?.timer?.invalidate(); return }
            if self.expanded == nil { self.rescan() }
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    private func rescan() { build(); WiFiScan.scan { [weak self] in self?.build() } }
    override func refresh() { build() }
    private func build() {
        power.isOn = WiFi.isOn
        guard WiFi.isOn else { setRows([message("Wi-Fi is turned off")]); return }
        if !LocationAccess.shared.granted && !LocationAccess.shared.undetermined {
            let m = message("macOS shows Wi-Fi network names only to apps with Location access. Allow WinShell in Privacy & Security > Location Services.", height: 70)
            let b = QSLinkButton(title: "Open Location Services"); b.frame = NSRect(x: 0, y: 0, width: 200, height: 36)
            b.onClick = { openSettings("com.apple.settings.PrivacySecurity.extension?Privacy_LocationServices") }
            setRows([m, b]); return
        }
        var rows: [NSView] = []
        let cur = WiFi.ssid
        if WiFiScan.networks.isEmpty { rows.append(message(WiFiScan.scanning ? "Looking for networks…" : (WiFiScan.lastError ?? "No Wi-Fi networks found"))) }
        for n in WiFiScan.networks {
            let connected = n.ssid == cur
            let open = expanded == n.ssid
            let row = QSNetworkRow(net: n, connected: connected, expanded: open, status: status[n.ssid])
            row.onClick = { [weak self] in self?.expanded = open ? nil : n.ssid; self?.build() }
            row.onAction = { [weak self] in self?.act(n, connected: connected) }
            if open && !connected && n.secure {
                let f = row.passwordField; password = f
                f.target = self; f.action = #selector(submit)
            }
            rows.append(row)
        }
        setRows(rows)
        if let f = password, f.window != nil { window?.makeFirstResponder(f) }
    }
    @objc private func submit() { if let n = WiFiScan.networks.first(where: { $0.ssid == expanded }) { act(n, connected: false) } }
    private func act(_ n: WiFiNetwork, connected: Bool) {
        if connected { WiFiScan.disconnect(); expanded = nil; status[n.ssid] = nil; build(); return }
        let pw = password?.stringValue
        status[n.ssid] = "Connecting…"; build()
        WiFiScan.connect(n, password: (pw?.isEmpty ?? true) ? nil : pw) { [weak self] err in
            guard let self else { return }
            if let err { self.status[n.ssid] = n.secure && (pw?.isEmpty ?? true) ? "Enter the network security key" : err }
            else { self.status[n.ssid] = nil; self.expanded = nil; self.password = nil }
            self.rescan()
        }
    }
}

final class QSNetworkRow: HoverControl {
    let net: WiFiNetwork
    let connected: Bool, expanded: Bool
    let status: String?
    var onAction: (() -> Void)?
    let passwordField = NSSecureTextField()
    private let actionButton: PushButton
    init(net: WiFiNetwork, connected: Bool, expanded: Bool, status: String?) {
        self.net = net; self.connected = connected; self.expanded = expanded; self.status = status
        var fire: (() -> Void)?
        actionButton = PushButton(connected ? "Disconnect" : "Connect", accent: !connected, action: { fire?() })
        let needsKey = expanded && !connected && net.secure
        super.init(frame: NSRect(x: 0, y: 0, width: 0, height: expanded ? (needsKey ? 140 : 100) : 56))
        isSelected = expanded
        if expanded {
            fire = { [weak self] in self?.onAction?() }
            addSubview(actionButton)
            if needsKey {
                passwordField.placeholderString = "Enter the network security key"
                passwordField.font = Theme.font(13)
                passwordField.focusRingType = .none
                addSubview(passwordField)
            }
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        let w = bounds.width
        if expanded && !connected && net.secure {
            passwordField.frame = NSRect(x: 48, y: 58, width: w - 60, height: 28)
            actionButton.frame = NSRect(x: w - 132, y: 98, width: 120, height: 32)
        } else { actionButton.frame = NSRect(x: w - 132, y: 58, width: 120, height: 32) }
    }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let icon = NSRect(x: 10, y: 8, width: 28, height: 40)
        SignalGlyph.draw(bars: net.bars, in: icon, size: 16, color: Theme.text)
        if net.secure {   // small lock at the lower right of the signal, as in Windows
            Theme.flyoutTint.setFill(); NSBezierPath(roundedRect: NSRect(x: 25, y: 30, width: 11, height: 12), xRadius: 2, yRadius: 2).fill()
            Fluent.drawGlyph(0xE72E, in: NSRect(x: 24, y: 29, width: 13, height: 14), size: 9, color: Theme.text)
        }
        (net.ssid as NSString).draw(at: NSPoint(x: 48, y: 10), withAttributes: [.font: Theme.font(14), .foregroundColor: Theme.text])
        let sub = status ?? (connected ? (net.secure ? "Connected, secured" : "Connected") : (net.secure ? "Secured" : "Open"))
        (sub as NSString).draw(at: NSPoint(x: 48, y: 30), withAttributes: [.font: Theme.font(12), .foregroundColor: Theme.secondaryText])
    }
}

/// Bluetooth: paired devices with their connection state (Settings app icons).
final class QSBluetoothPage: QSListPage {
    init(qs: QuickSettingsController) {
        super.init(qs: qs, title: "Bluetooth", footer: "More Bluetooth settings", settingsPage: "bluetooth")
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }
    override func refresh() {
        guard BT.authorized else {
            let m = message(BT.undetermined ? "Allow WinShell to show your Bluetooth devices." : "Bluetooth access is off for WinShell (Privacy & Security > Bluetooth).")
            let b = QSLinkButton(title: BT.undetermined ? "Allow access" : "Open Bluetooth settings"); b.frame = NSRect(x: 0, y: 0, width: 200, height: 36)
            b.onClick = { [weak self] in
                if BT.undetermined { BT.requestAccess(); DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self?.refresh() } }
                else { openSettings("com.apple.BluetoothSettings") }
            }
            setRows([m, b]); return
        }
        guard BT.isOn else { setRows([message("Bluetooth is turned off")]); return }
        let devs = BT.devices
        setRows(devs.isEmpty ? [message("No paired devices")] : devs.map { QSDeviceRow(device: $0) })
    }
}

final class QSDeviceRow: HoverControl {
    let device: IOBluetoothDevice
    init(device: IOBluetoothDevice) { self.device = device; super.init(frame: NSRect(x: 0, y: 0, width: 0, height: 56)) }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        BT.icon(device)?.draw(in: NSRect(x: 10, y: 12, width: 32, height: 32), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        ((device.name ?? "Device") as NSString).draw(at: NSPoint(x: 52, y: 10), withAttributes: [.font: Theme.font(14), .foregroundColor: Theme.text])
        ((device.isConnected() ? "Connected" : "Paired") as NSString).draw(at: NSPoint(x: 52, y: 30), withAttributes: [.font: Theme.font(12), .foregroundColor: Theme.secondaryText])
    }
}

/// Sound output: every output device; click one to make it the default (CoreAudio).
final class QSSoundPage: QSListPage {
    init(qs: QuickSettingsController) {
        super.init(qs: qs, title: "Sound output", footer: "More volume settings", settingsPage: "sound")
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }
    override var preferredHeight: CGFloat { 380 }
    override func refresh() {
        let cur = AudioDevices.defaultDevice(output: true)
        setRows(AudioDevices.all(output: true).map { d in
            let r = QSAudioRow(device: d, selected: d.id == cur)
            r.onClick = { [weak self] in AudioDevices.setDefault(d.id, output: true); self?.refresh() }
            return r
        })
    }
}

final class QSAudioRow: HoverControl {
    let device: AudioDevice
    init(device: AudioDevice, selected: Bool) {
        self.device = device; super.init(frame: NSRect(x: 0, y: 0, width: 0, height: 44)); isSelected = selected
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if isSelected { Theme.accent.setFill(); NSBezierPath(roundedRect: NSRect(x: 0, y: 13, width: 3, height: 18), xRadius: 1.5, yRadius: 1.5).fill() }
        Fluent.drawGlyph(device.glyph, in: NSRect(x: 10, y: 0, width: 28, height: bounds.height), size: 16, color: Theme.text)
        (device.name as NSString).draw(at: NSPoint(x: 48, y: (bounds.height - 18) / 2), withAttributes: [.font: Theme.font(14), .foregroundColor: Theme.text])
    }
}

/// Small Windows toggle switch for flyout headers.
final class QSSwitch: NSView {
    var isOn = false { didSet { needsDisplay = true } }
    var onChange: ((Bool) -> Void)?
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseUp(with event: NSEvent) { isOn.toggle(); onChange?(isOn) }
    override func draw(_ dirtyRect: NSRect) {
        let r = NSRect(x: 2, y: 1, width: 40, height: 20)
        let p = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
        if isOn { Theme.accent.setFill(); p.fill() } else { Theme.secondaryText.setStroke(); p.lineWidth = 1; p.stroke() }
        let d: CGFloat = isOn ? 12 : 10
        (isOn ? (Theme.isDark ? NSColor.black : .white) : Theme.secondaryText).setFill()
        NSBezierPath(ovalIn: NSRect(x: isOn ? r.maxX - d - 4 : r.minX + 5, y: r.midY - d / 2, width: d, height: d)).fill()
    }
}

/// Windows 11 slider: 4 px track, accent fill, circular thumb with inner dot.
final class WinSlider: NSView {
    var value: Float = 0 { didSet { needsDisplay = true } }
    var onChange: ((Float) -> Void)?
    private var dragging = false
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let y = bounds.midY
        let track = NSRect(x: 10, y: y - 2, width: bounds.width - 20, height: 4)
        Theme.secondaryText.withAlphaComponent(0.5).setFill()
        NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
        let x = track.minX + track.width * CGFloat(value)
        Theme.accent.setFill()
        NSBezierPath(roundedRect: NSRect(x: track.minX, y: track.minY, width: x - track.minX, height: 4), xRadius: 2, yRadius: 2).fill()
        (Theme.isDark ? NSColor(white: 0.27, alpha: 1) : .white).setFill()
        NSBezierPath(ovalIn: NSRect(x: x - 10, y: y - 10, width: 20, height: 20)).fill()
        Theme.accent.setFill()
        let inner: CGFloat = dragging ? 8 : 12   // Windows shrinks the dot while dragging
        NSBezierPath(ovalIn: NSRect(x: x - inner / 2, y: y - inner / 2, width: inner, height: inner)).fill()
    }
    private func update(_ e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        value = Float(max(0, min(1, (p.x - 10) / (bounds.width - 20))))
        onChange?(value)
    }
    override func mouseDown(with e: NSEvent) { dragging = true; update(e) }
    override func mouseDragged(with e: NSEvent) { update(e) }
    override func mouseUp(with e: NSEvent) { dragging = false; needsDisplay = true }
    override func scrollWheel(with e: NSEvent) {
        value = max(0, min(1, value + Float(e.scrollingDeltaY) * (e.hasPreciseScrollingDeltas ? 0.004 : 0.02)))
        onChange?(value)
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class HoverGlyph: HoverControl {
    let symbol: String, size: CGFloat
    init(symbol: String, size: CGFloat) { self.symbol = symbol; self.size = size; super.init(frame: .zero) }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let img = Theme.symbol(symbol, size)?.tinted(Theme.text) else { return }
        img.draw(in: NSRect(x: (bounds.width - img.size.width) / 2, y: (bounds.height - img.size.height) / 2, width: img.size.width, height: img.size.height),
                 from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}
