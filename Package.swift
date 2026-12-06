// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "AIPlansBar",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14),
    ],
    dependencies: [],
    targets: [
        .target(
            name: "AIPlansBarCore",
            dependencies: [],
            path: "Sources/AIPlansBarCore",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency"),
            ]),
        .executableTarget(
            name: "AIPlansBarClaudeWatchdog",
            dependencies: [],
            path: "Sources/AIPlansBarClaudeWatchdog",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency"),
            ]),
        .executableTarget(
            name: "AIPlansBar",
            dependencies: [
                "AIPlansBarCore",
            ],
            path: "Sources/AIPlansBar",
            resources: [
                .process("Resources"),
            ],
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency"),
            ]),
        .testTarget(
            name: "AIPlansBarCoreTests",
            dependencies: [
                "AIPlansBarCore",
            ],
            path: "Tests/AIPlansBarCoreTests",
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency"),
            ]),
    ])
