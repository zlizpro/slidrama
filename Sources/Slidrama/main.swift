import AppKit
import Foundation

LegacyCompat.migrateIfNeeded()

// Headless CLI mode (must run before NSApplication starts).
if let cliExit = SlidramaCLI.handleIfNeeded() { exit(cliExit) }

// Slidrama entry point. The AppKit application is created in main and the
// delegate wires up menus + windows.
let delegate = AppDelegate()
let app = NSApplication.shared
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
