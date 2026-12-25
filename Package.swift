// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DarkLab",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "DarkLabCore", targets: ["DarkLabCore"]),
        .library(name: "DarkLabRender", targets: ["DarkLabRender"]),
        .library(name: "DarkLabAI", targets: ["DarkLabAI"]),
        .library(name: "DarkLabPhotos", targets: ["DarkLabPhotos"]),
        .library(name: "DarkLabRelease", targets: ["DarkLabRelease"]),
        .library(name: "DarkLabTether", targets: ["DarkLabTether"]),
        .executable(name: "DarkLab", targets: ["DarkLabMac"])
    ],
    targets: [
        .target(
            name: "DarkLabCore",
            path: "Packages/DarkLabCore/Sources/DarkLabCore"
        ),
        .testTarget(
            name: "DarkLabCoreTests",
            dependencies: ["DarkLabCore"],
            path: "Packages/DarkLabCore/Tests/DarkLabCoreTests"
        ),
        .target(
            name: "DarkLabRender",
            dependencies: ["DarkLabCore"],
            path: "Packages/DarkLabRender/Sources/DarkLabRender"
        ),
        .testTarget(
            name: "DarkLabRenderTests",
            dependencies: ["DarkLabRender", "DarkLabCore"],
            path: "Packages/DarkLabRender/Tests/DarkLabRenderTests"
        ),
        .target(
            name: "DarkLabAI",
            dependencies: ["DarkLabCore", "DarkLabRender"],
            path: "Packages/DarkLabAI/Sources/DarkLabAI"
        ),
        .testTarget(
            name: "DarkLabAITests",
            dependencies: ["DarkLabAI", "DarkLabCore", "DarkLabRender"],
            path: "Packages/DarkLabAI/Tests/DarkLabAITests"
        ),
        .target(
            name: "DarkLabPhotos",
            dependencies: ["DarkLabCore"],
            path: "Packages/DarkLabPhotos/Sources/DarkLabPhotos"
        ),
        .testTarget(
            name: "DarkLabPhotosTests",
            dependencies: ["DarkLabPhotos", "DarkLabCore"],
            path: "Packages/DarkLabPhotos/Tests/DarkLabPhotosTests"
        ),
        .target(
            name: "DarkLabRelease",
            dependencies: ["DarkLabCore"],
            path: "Packages/DarkLabRelease/Sources/DarkLabRelease"
        ),
        .testTarget(
            name: "DarkLabReleaseTests",
            dependencies: ["DarkLabRelease", "DarkLabCore"],
            path: "Packages/DarkLabRelease/Tests/DarkLabReleaseTests"
        ),
        .target(
            name: "DarkLabTether",
            path: "Packages/DarkLabTether/Sources/DarkLabTether"
        ),
        .testTarget(
            name: "DarkLabTetherTests",
            dependencies: ["DarkLabTether"],
            path: "Packages/DarkLabTether/Tests/DarkLabTetherTests"
        ),
        .executableTarget(
            name: "DarkLabMac",
            dependencies: [
                "DarkLabCore",
                "DarkLabRender",
                "DarkLabAI",
                "DarkLabPhotos",
                "DarkLabRelease",
                "DarkLabTether"
            ],
            path: "Apps/DarkLabMac/Sources/DarkLabMac"
        ),
        .testTarget(
            name: "DarkLabMacTests",
            dependencies: [
                "DarkLabMac",
                "DarkLabCore",
                "DarkLabRender",
                "DarkLabAI",
                "DarkLabPhotos",
                "DarkLabRelease",
                "DarkLabTether"
            ],
            path: "Apps/DarkLabMac/Tests/DarkLabMacTests"
        )
    ]
)
