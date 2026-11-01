// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NotchyCapture",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "NotchyCapture", targets: ["CaptureCore", "CaptureKit"]),
    ],
    targets: [
        // Logique pure : nommage, formats, dossier de sortie, géométrie de sélection, délai maximal. Testée.
        .target(name: "CaptureCore"),
        // AppKit / ScreenCaptureKit / Vision : overlay de sélection, capture, OCR.
        .target(name: "CaptureKit", dependencies: ["CaptureCore"]),
        .testTarget(name: "CaptureCoreTests", dependencies: ["CaptureCore"]),
    ]
)
