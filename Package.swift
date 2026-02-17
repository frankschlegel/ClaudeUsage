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
        )
    ],
    targets: [
        .target(
            name: "ClaudeUsage"
        ),
        .testTarget(
            name: "ClaudeUsageTests",
            dependencies: ["ClaudeUsage"],
            resources: [
                .process("Fixtures")
            ]
        )
    ],
    swiftLanguageModes: [
        .v6
    ]
)
