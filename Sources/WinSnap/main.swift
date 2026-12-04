import AppKit

// WinSnap entry point.
//
// WinSnap is a menu-bar ("accessory") app: no Dock icon, no main window.
// LSUIElement in Info.plist gives the same result for the bundled app; setting
// the policy here also covers `swift run` during development.

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
