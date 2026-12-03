import AppKit
import SwiftUI
import VentoyUpdaterCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    var window: NSWindow?

    override init() {
        super.init()
        // Build the window in init so the menu is present even before didFinishLaunching.
        let hosting = NSHostingView(rootView: AppView(model: model))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 540),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "Ventoy Updater"
        window.contentView = hosting
        window.center()
        self.window = window
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        Task { await model.scan() }
    }
}
