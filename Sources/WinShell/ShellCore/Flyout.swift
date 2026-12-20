import AppKit

let shellLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)))
let flyoutLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)

class FlippedView: NSView { override var isFlipped: Bool { true } }

/// A Windows 11 overlay surface (Start, Quick Settings, Calendar): acrylic, 8 px radius.
/// Opens like Windows 11: the surface slides up into place from its own bottom edge with a
/// strong deceleration (clipped, so it appears to rise out of the taskbar area); closes by
/// sliding back down. Dismissed by clicking outside or pressing Esc.
class FlyoutPanel: NSPanel {
    let material: MaterialView
    let content = FlippedView()
    private var monitors: [Any] = []
    private(set) var lastDismiss = Date.distantPast
    var onDismiss: (() -> Void)?
    private var previousApp: NSRunningApplication?
    /// Moves as one piece during the open/close slide; the window's root view clips it.
    private let stage = NSView()
    private var closing = false

    init(size: NSSize) {
        material = MaterialView(frame: NSRect(origin: .zero, size: size), radius: Theme.overlayRadius) { Theme.flyoutTint }
        super.init(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        level = flyoutLevel
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle, .fullScreenAuxiliary]
        let root = NSView(frame: NSRect(origin: .zero, size: size))
        root.wantsLayer = true
        root.layer?.masksToBounds = true
        root.layer?.cornerRadius = Theme.overlayRadius
        stage.frame = root.bounds
        stage.autoresizingMask = [.width, .height]
        stage.wantsLayer = true
        root.addSubview(stage)
        material.autoresizingMask = [.width, .height]
        stage.addSubview(material)
        content.frame = stage.bounds
        content.autoresizingMask = [.width, .height]
        stage.addSubview(content)
        contentView = root
    }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Windows reopens nothing if you click the toggle that just dismissed the flyout.
    var recentlyDismissed: Bool { Date().timeIntervalSince(lastDismiss) < 0.25 }

    func present(on screen: NSScreen, x: CGFloat) {
        material.refresh()
        let size = frame.size
        let vis = screen.frame
        let targetX = min(max(vis.minX + 12, x), vis.maxX - size.width - 12)
        let target = NSRect(x: targetX, y: vis.minY + Theme.taskbarHeight + Theme.flyoutGap, width: size.width, height: size.height)
        closing = false
        stage.layer?.removeAllAnimations()
        setFrame(target, display: false)
        alphaValue = 1
        let front = NSWorkspace.shared.frontmostApplication
        if front?.processIdentifier != ProcessInfo.processInfo.processIdentifier { previousApp = front }
        slide(from: -size.height, to: 0, duration: 0.26, curve: CAMediaTimingFunction(controlPoints: 0, 0, 0, 1), fadeIn: true)
        makeKeyAndOrderFront(nil)
        NSApp.activate() // needed so text fields get keystrokes; we re-yield focus on dismiss
        installMonitors()
    }

    func dismiss() {
        guard isVisible else { return }
        if ProcessInfo.processInfo.environment["WINSHELL_TRACE"] != nil || FileManager.default.fileExists(atPath: Paths.state.appendingPathComponent("trace").path) {
            Log.info("flyout dismiss: " + Thread.callStackSymbols.prefix(8).joined(separator: " | "))
        }
        removeMonitors()
        lastDismiss = Date()
        closing = true
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, self.closing else { return }
            self.orderOut(nil)
            self.stage.layer?.removeAllAnimations()
            // give focus back to the app that had it, unless something else took it meanwhile
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier {
                self.previousApp?.activate()
            }
        }
        slide(from: 0, to: -frame.height, duration: 0.15, curve: CAMediaTimingFunction(controlPoints: 0.7, 0, 1, 0.5), fadeIn: false)
        CATransaction.commit()
        onDismiss?()
    }

    /// Vertical slide of the whole surface (layer y grows upward: negative = below).
    private func slide(from: CGFloat, to: CGFloat, duration: CFTimeInterval, curve: CAMediaTimingFunction, fadeIn: Bool) {
        guard let layer = stage.layer else { return }
        let a = CABasicAnimation(keyPath: "transform.translation.y")
        a.fromValue = from; a.toValue = to
        a.duration = duration; a.timingFunction = curve
        a.fillMode = .forwards; a.isRemovedOnCompletion = to == 0
        layer.add(a, forKey: "slide")
        let f = CABasicAnimation(keyPath: "opacity")
        f.fromValue = fadeIn ? 0 : 1; f.toValue = fadeIn ? 1 : 0
        f.duration = fadeIn ? duration * 0.45 : duration; f.beginTime = fadeIn ? 0 : CACurrentMediaTime() + duration * 0.4
        f.fillMode = .both; f.isRemovedOnCompletion = fadeIn
        layer.add(f, forKey: "fade")
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in self?.invalidateShadow() }
    }
    /// Change the surface height keeping its bottom edge in place (Quick Settings pages).
    func setHeight(_ h: CGFloat, animated: Bool) {
        var f = frame; f.size.height = h
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in ctx.duration = 0.2; ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0, 0, 0, 1); animator().setFrame(f, display: true) }
        } else { setFrame(f, display: true) }
        invalidateShadow()
    }

    private func installMonitors() {
        removeMonitors()
        if let g = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in self?.dismiss() }) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown], handler: { [weak self] e in
            guard let self else { return e }
            if e.type == .keyDown { if e.keyCode == 53 { self.dismiss(); return nil }; return e }
            if e.window !== self && !(e.window is NSPanel && e.window?.level == NSWindow.Level.popUpMenu) { self.dismiss() }
            return e
        }) { monitors.append(l) }
    }
    private func removeMonitors() { monitors.forEach(NSEvent.removeMonitor); monitors = [] }
}

/// Plain label helper with Windows-ish typography.
func makeLabel(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight = .regular, color: NSColor = Theme.text) -> NSTextField {
    let l = NSTextField(labelWithString: s)
    l.font = Theme.font(size, weight)
    l.textColor = color
    l.lineBreakMode = .byTruncatingTail
    l.backgroundColor = .clear
    return l
}
