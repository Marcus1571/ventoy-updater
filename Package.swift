// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ventoy-updater",
    platforms: [.macOS(.v13)],
    dependencies: [
        // The app's own updates (SPUStandardUpdaterController in AppDelegate), as in the sibling apps.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.8.0"),
    ],
    targets: [
        // Domain core: importable by the GUI app AND the CLI. Foundation-only.
        .target(
            name: "VentoyUpdaterCore",
            resources: [.process("Resources")]
        ),
        // GUI app (AppKit + SwiftUI).
        .executableTarget(
            name: "ventoy-updater-app",
            dependencies: ["VentoyUpdaterCore", .product(name: "Sparkle", package: "Sparkle")]
        ),
        // Scriptable companion: `ventoy-updater list|check|download`.
        .executableTarget(
            name: "ventoy-updater-cli",
            dependencies: ["VentoyUpdaterCore"]
        )
    ]
)
