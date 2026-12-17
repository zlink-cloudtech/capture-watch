// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "CaptureWatch",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CaptureWatchCore", path: "Sources/CaptureWatchCore"),
        .executableTarget(
            name: "CaptureWatch",
            dependencies: ["CaptureWatchCore"],
            path: "Sources/CaptureWatch",
            linkerSettings: [
                .linkedFramework("CoreAudio"),
                .linkedFramework("CoreMediaIO"),
                .linkedFramework("AppKit"),
                .linkedFramework("UserNotifications"),
            ]
        ),
        // Command Line Tools ship neither XCTest nor Swift Testing macros, so checks run as an executable:
        // swift run CaptureWatchSelfTest
        .executableTarget(name: "CaptureWatchSelfTest", dependencies: ["CaptureWatchCore"], path: "Sources/CaptureWatchSelfTest"),
    ]
)
