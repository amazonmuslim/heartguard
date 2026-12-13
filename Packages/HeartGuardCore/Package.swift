// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "HeartGuardCore",
    platforms: [
        .iOS(.v16),
        .watchOS(.v10),
        .macOS(.v13)
    ],
    products: [
        .library(name: "HeartGuardCore", targets: ["HeartGuardCore"])
    ],
    targets: [
        .target(name: "HeartGuardCore", path: "Sources/HeartGuardCore"),
        .testTarget(name: "HeartGuardCoreTests", dependencies: ["HeartGuardCore"], path: "Tests/HeartGuardCoreTests")
    ]
)
