// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NotchyRecorder",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "NotchyRecorder", targets: ["RecorderCore", "RecorderKit"]),
    ],
    targets: [
        // Logique pure : états, chronomètre avec pauses, nommage, dossier de sortie, réglages. Testée.
        .target(name: "RecorderCore"),
        // AppKit / ScreenCaptureKit / AVFoundation : flux d'écran vers MP4, bulle caméra flottante.
        .target(name: "RecorderKit", dependencies: ["RecorderCore"]),
        .testTarget(name: "RecorderCoreTests", dependencies: ["RecorderCore"]),
    ]
)
