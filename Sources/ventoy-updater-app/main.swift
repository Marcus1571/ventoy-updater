import AppKit
import SwiftUI
import VentoyUpdaterCore

// Windowed app: no nib, top-level entry per the headless-authoring recipe.
// Top-level code runs on the main thread but outside any actor context;
// enter the main actor explicitly (assumeIsolated is back-deployed, Swift 5.9).
MainActor.assumeIsolated {
    let application = NSApplication.shared
    let delegate = AppDelegate()
    application.delegate = delegate
    application.setActivationPolicy(.regular)
    application.run()
}
