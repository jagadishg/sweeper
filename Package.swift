// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sweeper",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Sweeper", targets: ["Sweeper"]),
        .library(name: "SweeperCore", targets: ["SweeperCore"]),
    ],
    targets: [
        .target(name: "SweeperCore"),
        .executableTarget(name: "Sweeper", dependencies: ["SweeperCore"]),
        .testTarget(name: "SweeperCoreTests", dependencies: ["SweeperCore"]),
    ]
)
