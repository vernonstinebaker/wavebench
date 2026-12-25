// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Wavebench",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "WavebenchCore",
            targets: ["WavebenchCore"]
        )
    ],
    targets: [
        .target(
            name: "WavebenchCore",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "WavebenchCoreTests",
            dependencies: ["WavebenchCore"],
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency")
            ]
        )
    ]
)
