import AppKit
import Sparkle
import SwiftUI
import VentoyUpdaterCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    var window: NSWindow?
    var aboutWindow: NSWindow?
    /// Updates of the app itself. Nil for a bare-binary run: Sparkle can only update a bundled app.
    let updater = Bundle.main.bundleIdentifier == nil ? nil
        : SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)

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
        window.isReleasedWhenClosed = false   // AppKit default true: closing must not deallocate what ARC owns
        self.window = window
        NSApp.mainMenu = Self.buildMenu(updater: updater)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        // Startup: scan, then check every file's source right away so the rows
        // carry their real states without a click.
        Task { await model.scan(); await model.checkAll() }
    }

    /// Closing the main window must not strand the app without a way back:
    /// a dock click (or `open` on a running app) sends a reopen event.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showMainWindow() }
        return true
    }

    @objc func showMainWindow() {
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// App-menu "Check Images for Updates" (⌘R): same full check as the toolbar button.
    @objc func checkForUpdates() {
        guard !model.busy else { return }
        Task { await model.checkAll() }
    }

    /// The About mini page opens from the app menu (and via ⌘, — standard shortcut).
    @objc func showAbout() {
        if aboutWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 620),
                             styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            w.title = "About Ventoy Updater"
            w.contentView = NSHostingView(rootView: AboutView())
            w.center()
            w.isReleasedWhenClosed = false   // AppKit default true: closing must not deallocate what ARC owns
            aboutWindow = w
        }
        aboutWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    static func buildMenu(updater: SPUStandardUpdaterController?) -> NSMenu {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu(title: "Ventoy Updater")
        appItem.submenu = appMenu
        appMenu.addItem(withTitle: "About Ventoy Updater",
                        action: #selector(showAbout), keyEquivalent: ",")
        if let updater {
            appMenu.addItem(withTitle: "Check for Updates…",
                            action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)),
                            keyEquivalent: "").target = updater
        }
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Show Ventoy Updater",
                        action: #selector(showMainWindow), keyEquivalent: "1")
        appMenu.addItem(withTitle: "Check Images for Updates",
                        action: #selector(checkForUpdates), keyEquivalent: "r")
        appMenu.addItem(withTitle: "Quit Ventoy Updater",
                        action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return mainMenu
    }
}
