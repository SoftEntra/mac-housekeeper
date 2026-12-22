// swift-tools-version: 6.0
// Cleaner — free, open-source macOS maintenance app. GPL-3.0.
import PackageDescription

let package = Package(
    name: "Cleaner",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "CleanerKit", targets: ["CleanerKit"]),
        .library(name: "CleanerHelperProtocol", targets: ["CleanerHelperProtocol"]),
        .library(name: "DesignTokens", targets: ["DesignTokens"]),
        .executable(name: "cleaner", targets: ["CleanerCLI"]),
        .executable(name: "CleanerHelper", targets: ["CleanerHelper"]),
        .executable(name: "CleanerAgent", targets: ["CleanerAgent"]),
    ],
    dependencies: [
        .package(url: "https://github.com/jpsim/Yams.git", from: "5.1.0"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.5.0"),
    ],
    targets: [
        // Shared XPC contract between the app/CLI and the privileged helper.
        .target(name: "CleanerHelperProtocol"),

        // All cleaning logic. No UI dependency.
        .target(
            name: "CleanerKit",
            dependencies: ["Yams", "CleanerHelperProtocol"],
            resources: [.copy("Rules")],
            linkerSettings: [
                .linkedLibrary("sqlite3"),
                .linkedFramework("IOKit"),
                .linkedFramework("IOBluetooth"),
                .linkedFramework("Vision"),
                .linkedFramework("Photos"),
            ]
        ),

        // `cleaner` command-line tool.
        .executableTarget(
            name: "CleanerCLI",
            dependencies: ["CleanerKit", .product(name: "ArgumentParser", package: "swift-argument-parser")]
        ),

        // Privileged daemon registered via SMAppService.daemon.
        .executableTarget(name: "CleanerHelper", dependencies: ["CleanerHelperProtocol"]),

        // Background login-item agent: scheduled Smart Care + alerts.
        .executableTarget(name: "CleanerAgent", dependencies: ["CleanerKit"]),

        // Colour and contrast tokens of the app's design system, kept free of UI frameworks so they can be tested.
        .target(name: "DesignTokens"),

        .testTarget(name: "CleanerKitTests", dependencies: ["CleanerKit", "CleanerHelperProtocol"]),
        .testTarget(name: "DesignTokensTests", dependencies: ["DesignTokens"]),
    ]
)
