// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ZoomiesCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ZoomiesCore", targets: ["ZoomiesCore"])
    ],
    targets: [
        .target(name: "ZoomiesCore"),
        .testTarget(name: "ZoomiesCoreTests", dependencies: ["ZoomiesCore"]),
    ]
)
