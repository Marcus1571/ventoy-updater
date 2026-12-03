import AppKit
import SwiftUI
import VentoyUpdaterCore

// Windowed app: no nib, top-level entry per the headless-authoring recipe.
let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.regular)
application.run()
