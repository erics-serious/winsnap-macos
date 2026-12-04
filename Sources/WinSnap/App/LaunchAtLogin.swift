import Foundation
import ServiceManagement

/// Starts WinSnap automatically when the user logs in.
///
/// Uses `SMAppService.mainApp` (macOS 13+): it registers the app itself as a
/// login item, for the current user only, without any administrator password.
/// If that fails (for instance when running the bare binary outside of an .app
/// bundle), we fall back to a classic per-user LaunchAgent in
/// ~/Library/LaunchAgents, which needs no password either.
enum LaunchAtLogin {

    private static let agentLabel = "io.github.erics-serious.winsnap"

    private static var agentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(agentLabel).plist")
    }

    /// Whether WinSnap will start at the next login.
    static var isEnabled: Bool {
        switch SMAppService.mainApp.status {
        case .enabled, .requiresApproval:
            return true
        default:
            return FileManager.default.fileExists(atPath: agentURL.path)
        }
    }

    /// `true` when macOS waits for the user to approve the login item in
    /// System Settings › General › Login Items (rare, depends on MDM policies).
    static var requiresApproval: Bool {
        SMAppService.mainApp.status == .requiresApproval
    }

    static func setEnabled(_ enabled: Bool) {
        if enabled {
            do {
                try SMAppService.mainApp.register()
                removeLaunchAgent() // never keep both mechanisms
            } catch {
                NSLog("WinSnap: SMAppService registration failed (\(error)); using a LaunchAgent instead.")
                installLaunchAgent()
            }
        } else {
            try? SMAppService.mainApp.unregister()
            removeLaunchAgent()
        }
    }

    static func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    // MARK: LaunchAgent fallback

    private static func installLaunchAgent() {
        guard let executable = Bundle.main.executablePath else { return }
        let plist: [String: Any] = [
            "Label": agentLabel,
            "ProgramArguments": [executable],
            "RunAtLoad": true,
            "ProcessType": "Interactive",
            "LimitLoadToSessionType": "Aqua",
        ]
        do {
            try FileManager.default.createDirectory(
                at: agentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: agentURL, options: .atomic)
        } catch {
            NSLog("WinSnap: could not install the LaunchAgent: \(error)")
        }
    }

    private static func removeLaunchAgent() {
        try? FileManager.default.removeItem(at: agentURL)
    }
}
