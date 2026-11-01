// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NotchyDepot",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "DepotCore", targets: ["DepotCore"]),
    ],
    targets: [
        // Logique pure du dépôt de fichiers : copie, nommage, persistance JSON, purge. Testée.
        .target(name: "DepotCore"),
        .testTarget(name: "DepotCoreTests", dependencies: ["DepotCore"]),
    ]
)
