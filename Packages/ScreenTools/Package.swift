// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ScreenTools",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ScreenTools", targets: ["ScreenTools"]),
        .library(name: "ScreenToolsCore", targets: ["ScreenToolsCore"]),
        .executable(name: "screen-tools-demo", targets: ["screen-tools-demo"]),
    ],
    targets: [
        // Logique pure (modèle de traits, undo/redo, géométrie du zoom, réglages, raccourcis). Testée.
        .target(name: "ScreenToolsCore"),
        // AppKit / ScreenCaptureKit / Carbon : fenêtres overlay, outils, raccourcis globaux, contrôleur.
        .target(name: "ScreenTools", dependencies: ["ScreenToolsCore"]),
        .executableTarget(name: "screen-tools-demo", dependencies: ["ScreenTools", "ScreenToolsCore"],
                          path: "Sources/ScreenToolsDemo"),
        .testTarget(name: "ScreenToolsCoreTests", dependencies: ["ScreenToolsCore"]),
    ]
)
