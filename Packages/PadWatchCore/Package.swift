// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PadWatchCore",
    platforms: [
        .macOS(.v14),
        .tvOS(.v17)
    ],
    products: [
        .library(name: "PadWatchCore", targets: ["PadWatchCore"])
    ],
    targets: [
        .target(
            name: "PadWatchCore",
            path: "Sources/PadWatchCore",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "PadWatchCoreTests",
            dependencies: ["PadWatchCore"],
            path: "Tests/PadWatchCoreTests",
            resources: [
                .copy("Fixtures")
            ]
        )
    ]
)
