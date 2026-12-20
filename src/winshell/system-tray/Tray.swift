import AppKit
import Carbon

/// Right side of the taskbar: Quick Settings group (network/volume/battery), clock, Show Desktop.
final class TrayView: NSView {
    let screen: NSScreen
    private let lang = LanguageButton()
    private let status = StatusGroupButton()
    private let clock = ClockButton()
    private let showDesktop = ShowDesktopButton()
    private var timer: Timer?

    init(frame: NSRect, screen: NSScreen) {
        self.screen = screen
        super.init(frame: frame)
        [lang, status, clock, showDesktop].forEach(addSubview)
        lang.onClick = { openSettings("com.apple.Keyboard-Settings.extension") }
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main) { [weak self] _ in self?.tick() }
        status.onClick = { [weak self] in guard let self, let w = self.window else { return }
            Shell.quickSettings.toggle(on: self.screen, rightEdge: w.frame.minX + self.frame.maxX) }
        clock.onClick = { [weak self] in guard let self, let w = self.window else { return }
            Shell.calendar.toggle(on: self.screen, rightEdge: w.frame.minX + self.frame.maxX) }
        showDesktop.onClick = { ShowDesktop.toggle() }
        showDesktop.toolTip = "Show desktop"
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.tick() }
        // Live updates from CoreWLAN, CoreAudio and IOKit instead of polling.
        for n in [Notification.Name.winShellAudioChanged, .winShellPowerChanged, .winShellNetworkChanged] {
            NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in self?.status.needsDisplay = true }
        }
        tick()
    }
    required init?(coder: NSCoder) { fatalError() }

    var fittingWidth: CGFloat { 8 + (lang.visible ? lang.width + 2 : 0) + status.width + 2 + clock.width + 4 + 12 }

    func tick() { lang.refresh(); status.needsDisplay = true; clock.needsDisplay = true; needsLayout = true }
    func refreshTheme() { subviews.forEach { $0.needsDisplay = true } }

    override var isFlipped: Bool { true }
    override func layout() {
        super.layout()
        let h: CGFloat = 40, y = (bounds.height - h) / 2
        lang.isHidden = !lang.visible
        lang.frame = NSRect(x: 8, y: y, width: lang.width, height: h)
        status.frame = NSRect(x: lang.visible ? lang.frame.maxX + 2 : 8, y: y, width: status.width, height: h)
        clock.frame = NSRect(x: status.frame.maxX + 2, y: y, width: clock.width, height: h)
        showDesktop.frame = NSRect(x: bounds.width - 12, y: 0, width: 12, height: bounds.height)
    }
}

final class StatusGroupButton: HoverControl {
    let width: CGFloat = 86
    /// Scrolling over the icons changes the volume, as on Windows.
    override func scrollWheel(with e: NSEvent) {
        SystemAudio.volume = max(0, min(1, SystemAudio.volume + Float(e.scrollingDeltaY) * (e.hasPreciseScrollingDeltas ? 0.004 : 0.02)))
        needsDisplay = true
    }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        // Windows 11 tray: network, volume, battery — Segoe Fluent glyphs at 16 px.
        let cell: CGFloat = 24, y: CGFloat = 0
        var x: CGFloat = 7
        let net = NSRect(x: x, y: y, width: cell, height: bounds.height)
        if !WiFi.isOn || !WiFi.isConnected { Fluent.drawGlyph(0xF384, in: net, size: 16, color: Theme.text) }   // globe: no internet
        else { SignalGlyph.draw(bars: WiFiScan.currentBars, in: net, size: 16, color: Theme.text) }
        x += cell
        Fluent.drawGlyph(VolumeGlyph.current, in: NSRect(x: x, y: y, width: cell, height: bounds.height), size: 16, color: Theme.text)
        x += cell
        let b = Battery.status()
        if b.present { Fluent.drawGlyph(WindowsAssets.batteryGlyph(percent: b.percent, charging: b.charging || b.onAC), in: NSRect(x: x, y: y, width: cell, height: bounds.height), size: 16, color: Theme.text) }
        let netText = !WiFi.isOn ? "Wi-Fi is turned off" : WiFi.isConnected ? "\(WiFi.ssid ?? "Wi-Fi")\nInternet access" : "Not connected"
        let vol = SystemAudio.muted ? "Muted" : "\(Int((SystemAudio.volume * 100).rounded()))%"
        var tip = "\(netText)\n\(AudioDevices.name(AudioDevices.defaultDevice(output: true))): \(vol)"
        if b.present { tip += "\nBattery status: \(b.percent)% " + (PowerMonitor.timeText ?? (b.charging ? "charging" : "remaining")) }
        toolTip = tip
    }
}

final class ClockButton: HoverControl {
    private let tf = DateFormatter(), df = DateFormatter()
    override init(frame: NSRect) {
        super.init(frame: frame)
        tf.timeStyle = .short; tf.dateStyle = .none
        df.dateStyle = .short; df.timeStyle = .none
    }
    required init?(coder: NSCoder) { fatalError() }
    var width: CGFloat {
        let a = Theme.font(12)
        let w1 = (tf.string(from: Date()) as NSString).size(withAttributes: [.font: a]).width
        let w2 = (df.string(from: Date()) as NSString).size(withAttributes: [.font: a]).width
        return ceil(max(w1, w2)) + 20
    }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let p = NSMutableParagraphStyle(); p.alignment = .right
        let attrs: [NSAttributedString.Key: Any] = [.font: Theme.font(12), .foregroundColor: Theme.text, .paragraphStyle: p]
        let now = Date()
        (tf.string(from: now) as NSString).draw(in: NSRect(x: 0, y: 4, width: bounds.width - 10, height: 16), withAttributes: attrs)
        (df.string(from: now) as NSString).draw(in: NSRect(x: 0, y: 20, width: bounds.width - 10, height: 16), withAttributes: attrs)
        toolTip = DateFormatter.localizedString(from: now, dateStyle: .full, timeStyle: .none)
    }
}

final class ShowDesktopButton: HoverControl {
    override func draw(_ dirtyRect: NSRect) {
        if isHovered || isPressed { Theme.hover.setFill(); bounds.fill() }
        Theme.stroke.setFill()
        NSRect(x: 0, y: 12, width: 1, height: bounds.height - 24).fill()
    }
}

/// Show Desktop: hides every regular app; clicking again brings back exactly those apps.
enum ShowDesktop {
    private static var hidden: [NSRunningApplication] = []
    static func toggle() {
        if !hidden.isEmpty {
            hidden.forEach { $0.unhide() }
            hidden.removeAll()
            return
        }
        let me = ProcessInfo.processInfo.processIdentifier
        hidden = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isHidden && $0.processIdentifier != me
        }
        hidden.forEach { $0.hide() }
    }
}

/// Input language indicator (e.g. "HRV" / "ENG"), shown when more than one keyboard
/// layout is enabled, as on Windows.
final class LanguageButton: HoverControl {
    let width: CGFloat = 44
    private(set) var visible = false
    private var code = ""
    func refresh() {
        let filter = [kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String,
                      kTISPropertyInputSourceIsSelectCapable as String: true] as CFDictionary
        let all = (TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource]) ?? []
        visible = all.count > 1
        guard let cur = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(cur, kTISPropertyInputSourceLanguages) else { return }
        let langs = Unmanaged<CFArray>.fromOpaque(ptr).takeUnretainedValue() as? [String] ?? []
        let l = langs.first ?? "en"
        code = (Locale.LanguageCode(l).identifier(.alpha3) ?? l).uppercased()
        if let nptr = TISGetInputSourceProperty(cur, kTISPropertyLocalizedName) {
            toolTip = Unmanaged<CFString>.fromOpaque(nptr).takeUnretainedValue() as String
        }
        needsDisplay = true
    }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let ps = NSMutableParagraphStyle(); ps.alignment = .center
        (code as NSString).draw(in: NSRect(x: 0, y: (bounds.height - 16) / 2, width: bounds.width, height: 16),
                                withAttributes: [.font: Theme.font(12), .foregroundColor: Theme.text, .paragraphStyle: ps])
    }
}
