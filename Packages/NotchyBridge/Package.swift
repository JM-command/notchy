// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NotchyBridge",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "NotchyShared", targets: ["NotchyShared"]),
        .library(name: "SessionCore", targets: ["SessionCore"]),
        .library(name: "NotchyHooks", targets: ["NotchyHooks"]),
        .executable(name: "notchy-bridge", targets: ["notchy-bridge"]),
        .executable(name: "notchy-install", targets: ["notchy-install"]),
    ],
    targets: [
        .target(name: "NotchyShared"),
        .target(name: "SessionCore", dependencies: ["NotchyShared"]),
        .target(name: "NotchyHooks"),
        .executableTarget(name: "notchy-bridge", dependencies: ["NotchyShared"]),
        .executableTarget(name: "notchy-install", dependencies: ["NotchyHooks"]),
        .testTarget(name: "NotchySharedTests", dependencies: ["NotchyShared"]),
        .testTarget(name: "SessionCoreTests", dependencies: ["SessionCore", "NotchyShared"]),
        .testTarget(name: "NotchyHooksTests", dependencies: ["NotchyHooks"]),
    ]
)
