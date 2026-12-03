// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ventoy-updater",
    platforms: [.macOS(.v13)],
    targets: [
        // Domain core: importable by the GUI app AND the CLI. Foundation-only.
        .target(
            name: "VentoyUpdaterCore",
            resources: [.process("Resources")]
        ),
        // GUI app (AppKit + SwiftUI).
        .executableTarget(
            name: "ventoy-updater-app",
            dependencies: ["VentoyUpdaterCore"]
        ),
        // Scriptable companion: `ventoy-updater list|check|download`.
        .executableTarget(
            name: "ventoy-updater-cli",
            dependencies: ["VentoyUpdaterCore"]
        )
    ]
)
