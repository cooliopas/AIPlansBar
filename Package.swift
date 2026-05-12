// swift-tools-version: 6.2
import CompilerPluginSupport
import Foundation
import PackageDescription

let sweetCookieKitPath = "../SweetCookieKit"
let useLocalSweetCookieKit =
    ProcessInfo.processInfo.environment["AIPLANSBAR_USE_LOCAL_SWEETCOOKIEKIT"] == "1"
let sweetCookieKitDependency: Package.Dependency =
    useLocalSweetCookieKit && FileManager.default.fileExists(atPath: sweetCookieKitPath)
    ? .package(path: sweetCookieKitPath)
    : .package(url: "https://github.com/steipete/SweetCookieKit", from: "0.4.1")

let package = Package(
    name: "AIPlansBar",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-log", from: "1.12.0"),
        .package(url: "https://github.com/apple/swift-syntax", from: "600.0.1"),
        sweetCookieKitDependency,
    ],
    targets: {
        var targets: [Target] = [
            .target(
                name: "AIPlansBarCore",
                dependencies: [
                    "AIPlansBarMacroSupport",
                    .product(name: "Logging", package: "swift-log"),
                    .product(name: "SweetCookieKit", package: "SweetCookieKit"),
                ],
                path: "Sources/AIPlansBarCore",
                swiftSettings: [
                    .enableUpcomingFeature("StrictConcurrency"),
                ]),
            .macro(
                name: "AIPlansBarMacros",
                dependencies: [
                    .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
                    .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
                    .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                ],
                path: "Sources/AIPlansBarMacros"),
            .target(
                name: "AIPlansBarMacroSupport",
                dependencies: [
                    "AIPlansBarMacros",
                ],
                path: "Sources/AIPlansBarMacroSupport"),
        ]

        #if os(macOS)
        targets.append(contentsOf: [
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
                    "AIPlansBarMacroSupport",
                    "AIPlansBarCore",
                ],
                path: "Sources/AIPlansBar",
                resources: [
                    .process("Resources"),
                ],
                swiftSettings: [
                    .enableUpcomingFeature("StrictConcurrency"),
                ]),
        ])
        #endif

        return targets
    }())
