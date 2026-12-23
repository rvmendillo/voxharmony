// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "VoxCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "VoxCore", targets: ["VoxCore"]),
        // Synthetic singing for tests, screenshots and measurements. Never used to make a harmony.
        .library(name: "VoxDemo", targets: ["VoxDemo"]),
        .executable(name: "voxcli", targets: ["voxcli"]),
    ],
    targets: [
        .target(name: "VoxCore"),
        .target(name: "VoxDemo", dependencies: ["VoxCore"]),
        .executableTarget(name: "voxcli", dependencies: ["VoxCore", "VoxDemo"]),
        .testTarget(name: "VoxCoreTests", dependencies: ["VoxCore", "VoxDemo"]),
    ],
    swiftLanguageVersions: [.v5]
)
