// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "ClaudeUsage",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "ClaudeUsage",
            targets: ["ClaudeUsage"]
        ),
        .executable(
            name: "claude-usage",
            targets: ["ClaudeUsageCLI"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.3.0")
    ],
    targets: [
        .target(
            name: "ClaudeUsage"
        ),
        .executableTarget(
            name: "ClaudeUsageCLI",
            dependencies: [
                "ClaudeUsage",
                .product(name: "ArgumentParser", package: "swift-argument-parser")
            ]
        ),
        .testTarget(
            name: "ClaudeUsageTests",
            dependencies: ["ClaudeUsage"],
            resources: [
                .process("Fixtures")
            ]
        ),
        .testTarget(
            name: "ClaudeUsageCLITests",
            dependencies: [
                "ClaudeUsageCLI",
                "ClaudeUsage"
            ]
        )
    ],
    swiftLanguageModes: [
        .v6
    ]
)
