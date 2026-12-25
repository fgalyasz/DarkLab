// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DarkLabTether",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "DarkLabTether", targets: ["DarkLabTether"])
    ],
    targets: [
        .target(
            name: "DarkLabTether",
            path: "Sources/DarkLabTether"
        ),
        .testTarget(
            name: "DarkLabTetherTests",
            dependencies: ["DarkLabTether"],
            path: "Tests/DarkLabTetherTests"
        )
    ]
)
