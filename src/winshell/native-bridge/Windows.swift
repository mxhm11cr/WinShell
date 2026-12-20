import AppKit
import ApplicationServices

/// Accessibility API wrapper: real window control for other applications.
enum AX {
    static var trusted: Bool { AXIsProcessTrusted() }
    static func requestTrust() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func attr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success ? v : nil
    }
    static func string(_ el: AXUIElement, _ name: String) -> String? { attr(el, name) as? String }
    static func bool(_ el: AXUIElement, _ name: String) -> Bool { (attr(el, name) as? Bool) ?? false }
    @discardableResult
    static func set(_ el: AXUIElement, _ name: String, _ value: CFTypeRef) -> Bool {
        AXUIElementSetAttributeValue(el, name as CFString, value) == .success
    }

    /// Standard windows (and dialogs) of an app, including minimized ones.
    static func windows(pid: pid_t) -> [AXUIElement] {
        guard trusted else { return [] }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25) // a hung app must not hang the taskbar
        guard let arr = attr(app, kAXWindowsAttribute) as? [AXUIElement] else { return [] }
        return arr.filter {
            let sub = string($0, kAXSubroleAttribute)
            return sub == kAXStandardWindowSubrole || sub == kAXDialogSubrole
        }
    }
    static func title(_ w: AXUIElement) -> String { string(w, kAXTitleAttribute) ?? "" }
    static func isMinimized(_ w: AXUIElement) -> Bool { bool(w, kAXMinimizedAttribute) }
    static func setMinimized(_ w: AXUIElement, _ m: Bool) { set(w, kAXMinimizedAttribute, m as CFBoolean) }
    static func raise(_ w: AXUIElement) {
        if isMinimized(w) { setMinimized(w, false) }
        AXUIElementPerformAction(w, kAXRaiseAction as CFString)
        set(w, kAXMainAttribute, kCFBooleanTrue)
    }
    static func close(_ w: AXUIElement) {
        if let b = attr(w, kAXCloseButtonAttribute) { AXUIElementPerformAction(b as! AXUIElement, kAXPressAction as CFString) }
    }
}

/// CoreGraphics window list: cheap on-screen window counts per process (no permission needed).
enum WindowList {
    static func onScreenCounts() -> [pid_t: Int] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return [:] }
        var out: [pid_t: Int] = [:]
        for w in list {
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  let pid = w[kCGWindowOwnerPID as String] as? pid_t,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat],
                  (b["Width"] ?? 0) > 60, (b["Height"] ?? 0) > 40,
                  ((w[kCGWindowAlpha as String] as? Double) ?? 1) > 0 else { continue }
            out[pid, default: 0] += 1
        }
        return out
    }
}
