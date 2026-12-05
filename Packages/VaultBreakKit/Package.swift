// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VaultBreakKit",
    platforms: [
        .macOS(.v13),
        .iOS(.v17),
    ],
    products: [
        .library(name: "VaultBreakKit", targets: ["VaultBreakKit"]),
    ],
    targets: [
        .target(
            name: "VaultBreakKit",
            path: "Sources/VaultBreakKit"
        ),
        .testTarget(
            name: "VaultBreakKitTests",
            dependencies: ["VaultBreakKit"],
            path: "Tests/VaultBreakKitTests"
        ),
    ]
)
