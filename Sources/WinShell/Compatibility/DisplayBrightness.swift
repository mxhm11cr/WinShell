import Foundation
import CoreGraphics

/// Built-in display brightness. There is no public API, so this uses the private
/// DisplayServices framework, resolved at runtime with dlsym. If the symbols are missing
/// on a given macOS build, `isAvailable` is false and the UI hides the slider.
enum DisplayBrightness {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private static let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static let getFn: Get? = handle.flatMap { dlsym($0, "DisplayServicesGetBrightness") }.map { unsafeBitCast($0, to: Get.self) }
    private static let setFn: Set? = handle.flatMap { dlsym($0, "DisplayServicesSetBrightness") }.map { unsafeBitCast($0, to: Set.self) }

    static var isAvailable: Bool { getFn != nil && setFn != nil && get() != nil }

    static func get(_ display: CGDirectDisplayID = CGMainDisplayID()) -> Float? {
        guard let getFn else { return nil }
        var v: Float = 0
        return getFn(display, &v) == 0 ? v : nil
    }
    static func set(_ v: Float, _ display: CGDirectDisplayID = CGMainDisplayID()) {
        _ = setFn?(display, max(0, min(1, v)))
    }
}
