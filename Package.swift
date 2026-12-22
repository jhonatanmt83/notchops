// swift-tools-version: 6.2
// Lets NotchOps build and test with the Command Line Tools alone (no Xcode).
import PackageDescription

let package = Package(
    name: "NotchOps",
    platforms: [.macOS("15.6")],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-markdown", from: "0.5.0"),
    ],
    targets: [
        .executableTarget(
            name: "NotchOps",
            dependencies: [.product(name: "Markdown", package: "swift-markdown")],
            path: "ClaudeIsland",
            exclude: ["Info.plist", "Assets.xcassets", "Resources"],
            swiftSettings: [
                .swiftLanguageMode(.v5),
                .defaultIsolation(MainActor.self),
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
                .enableUpcomingFeature("InferIsolatedConformances"),
                .enableUpcomingFeature("MemberImportVisibility"),
            ]
        ),
        .testTarget(
            name: "NotchOpsTests",
            dependencies: ["NotchOps"],
            path: "Tests/NotchOpsTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
