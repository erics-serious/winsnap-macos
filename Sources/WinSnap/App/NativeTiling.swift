import AppKit

/// macOS 15 Sequoia added its own window tiling, enabled by default: dragging a
/// window to a screen edge tiles it, dragging it to the menu bar fills the screen.
/// Left on, it fights with WinSnap's drag snapping (both would react to the same
/// gesture), so WinSnap offers — once, and only with the user's consent — to turn
/// those two options off. They are the same switches as in
/// System Settings › Desktop & Dock › Windows, and can be turned back on there
/// or from the WinSnap menu.
enum NativeTiling {

    /// Preferences domain of the macOS window manager.
    private static let domain = "com.apple.WindowManager"

    /// "Drag windows to screen edges to tile" and "Drag windows to menu bar to fill screen".
    private static let dragKeys = ["EnableTilingByEdgeDrag", "EnableTopTilingByEdgeDrag"]

    /// Native tiling only exists on macOS 15 and later.
    static var isAvailable: Bool {
        ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: 15, minorVersion: 0, patchVersion: 0))
    }

    /// Whether macOS currently tiles windows dragged to the edges (missing keys mean "on").
    static var isDragTilingEnabled: Bool {
        guard isAvailable, let defaults = UserDefaults(suiteName: domain) else { return false }
        return dragKeys.contains { (defaults.object(forKey: $0) as? Bool) ?? true }
    }

    static func setDragTilingEnabled(_ enabled: Bool) {
        guard isAvailable, let defaults = UserDefaults(suiteName: domain) else { return }
        for key in dragKeys {
            defaults.set(enabled, forKey: key)
        }
        defaults.synchronize()
    }

    /// Asks the user (once) whether to disable macOS' edge tiling.
    static func offerToDisableIfNeeded(settings: Settings) {
        guard !settings.nativeTilingPromptShown, isDragTilingEnabled else { return }
        settings.nativeTilingPromptShown = true

        let alert = NSAlert()
        alert.messageText = "Turn off macOS window tiling?"
        alert.informativeText = """
        macOS also tiles windows dragged to the screen edges or to the menu bar. \
        With both active, the two systems would react to the same gesture.

        WinSnap can turn off these two macOS options for you. You can change this \
        at any time from the WinSnap menu or in System Settings › Desktop & Dock.
        """
        alert.addButton(withTitle: "Turn Off macOS Tiling")
        alert.addButton(withTitle: "Keep Both")

        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            setDragTilingEnabled(false)
        }
    }
}
