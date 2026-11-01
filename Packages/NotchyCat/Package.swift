// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "NotchyCat",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "NotchyCat", targets: ["NotchyCat"]),
        .executable(name: "cat-demo", targets: ["cat-demo"]),
    ],
    targets: [
        .target(name: "NotchyCat"),
        .executableTarget(name: "cat-demo", dependencies: ["NotchyCat"]),
        .testTarget(name: "NotchyCatTests", dependencies: ["NotchyCat"]),
    ]
)
