import AppKit

/// Desktop layer with the original Windows 11 wallpaper (img0 light / img19 dark "bloom").
/// It is a window at desktop level owned by the shell, so the user's macOS wallpaper setting
/// is never modified and the layer disappears the moment the shell exits.
final class DesktopWindow {
    private let window: NSWindow
    private let screen: NSScreen
    init(screen: NSScreen) {
        self.screen = screen
        window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.isOpaque = true
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        let v = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        v.wantsLayer = true
        v.layer?.contentsGravity = .resizeAspectFill
        v.layer?.backgroundColor = NSColor.black.cgColor
        window.contentView = v
        refresh()
        window.orderFront(nil)
    }
    func refresh() {
        guard let url = WindowsAssets.currentWallpaper(), let img = NSImage(contentsOf: url) else { return }
        window.contentView?.layer?.contents = img.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }
    func close() { window.orderOut(nil); window.close() }
}
