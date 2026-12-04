import AppKit
import ApplicationServices

/// The Accessibility permission — the only permission WinSnap needs.
///
/// Moving other applications' windows is only possible through the
/// Accessibility API, and macOS requires the user to allow it once in
/// System Settings › Privacy & Security › Accessibility. No administrator
/// password is involved, and no other permission (Screen Recording, Input
/// Monitoring...) is requested.
enum Permissions {

    /// `true` once the user enabled WinSnap in the Accessibility list.
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Adds WinSnap to the Accessibility list and shows the system prompt
    /// pointing the user to System Settings.
    static func requestAccess() {
        // "AXTrustedCheckOptionPrompt" is the value of kAXTrustedCheckOptionPrompt.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// Opens System Settings directly on the Accessibility list.
    static func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        else { return }
        NSWorkspace.shared.open(url)
    }

    /// Calls `onGranted` (on the main thread) as soon as the permission is granted.
    /// Polls once per second — a negligible cost, and the timer stops right away.
    static func waitForAccess(onGranted: @escaping () -> Void) -> Timer {
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
            guard isTrusted else { return }
            timer.invalidate()
            onGranted()
        }
    }
}
