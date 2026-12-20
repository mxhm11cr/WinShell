// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "WinShell",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "WinShell",
            path: "Sources/WinShell",
            swiftSettings: [.unsafeFlags(["-Osize"])],
            linkerSettings: [
                .linkedFramework("Carbon"), .linkedFramework("CoreWLAN"), .linkedFramework("IOBluetooth"), .linkedFramework("CoreBluetooth"), .linkedFramework("CoreLocation"),
                .linkedFramework("IOKit"), .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"), .linkedFramework("ApplicationServices"),
            ]
        ),
    ]
)
