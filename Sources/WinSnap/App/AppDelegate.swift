import AppKit
import Carbon.HIToolbox
import WinSnapCore

/// Wires every feature together and starts / stops them according to the settings.
///
///      ┌──────────────┐  hover   ┌────────────────────────┐
///      │ ZoomButton   │ ───────► │ LayoutFlyoutController │ ─┐
///      │ Hover        │          └────────────────────────┘  │
///      └──────────────┘                                      │ snap
///      ┌──────────────┐  drag                                ▼
///      │ DragSnap     │ ─────────────────────────────► ┌───────────────┐  onSnap  ┌──────────────┐
///      └──────────────┘                                │ WindowManager │ ───────► │ SnapAssist   │
///      ┌──────────────┐  ⌃⌥ + arrows                   └───────────────┘          └──────────────┘
///      │ Hotkeys      │ ─────────────────────────────────────▲
///      └──────────────┘
final class AppDelegate: NSObject, NSApplicationDelegate {

    private let settings = Settings.shared
    private lazy var windowManager = WindowManager(settings: settings)
    private lazy var snapAssist = SnapAssistController(windowManager: windowManager, settings: settings)
    private lazy var flyout = LayoutFlyoutController(windowManager: windowManager)
    private lazy var dragSnap = DragSnapController(windowManager: windowManager, settings: settings)
    private lazy var zoomHover = ZoomButtonHoverController(flyout: flyout, settings: settings)
    private let hotkeys = HotkeyManager()

    private var statusMenu: StatusMenuController?
    private var permissionTimer: Timer?
    private var featuresStarted = false

    // MARK: Launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !anotherInstanceIsRunning() else {
            NSApp.terminate(nil)
            return
        }

        statusMenu = StatusMenuController(settings: settings)

        // First launch: start automatically at every login (no password needed).
        if !settings.hasLaunchedBefore {
            LaunchAtLogin.setEnabled(true)
            settings.hasLaunchedBefore = true
        }

        windowManager.onSnap = { [weak self] event in
            self?.snapAssist.begin(after: event)
        }

        NotificationCenter.default.addObserver(
            self, selector: #selector(settingsDidChange), name: Settings.didChange, object: nil)

        if Permissions.isTrusted {
            startFeatures()
        } else {
            // Show the system prompt once, then start as soon as access is granted —
            // no relaunch needed.
            Permissions.requestAccess()
            permissionTimer = Permissions.waitForAccess { [weak self] in
                self?.permissionTimer = nil
                self?.startFeatures()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkeys.unregisterAll()
    }

    // MARK: Features

    private func startFeatures() {
        featuresStarted = true
        applySettings()

        // Asked after the Accessibility prompt so that two dialogs never overlap.
        DispatchQueue.main.async { [settings] in
            NativeTiling.offerToDisableIfNeeded(settings: settings)
        }
    }

    @objc private func settingsDidChange() {
        guard featuresStarted else { return }
        applySettings()
    }

    /// Starts or stops each feature to match the settings. Disabled features
    /// remove their event monitors entirely, so they cost nothing.
    private func applySettings() {
        if settings.dragSnapEnabled || settings.snapBarEnabled {
            dragSnap.start()
        } else {
            dragSnap.stop()
        }

        if settings.hoverLayoutsEnabled {
            zoomHover.start()
        } else {
            zoomHover.stop()
            flyout.hide()
        }

        if !settings.snapAssistEnabled {
            snapAssist.dismiss()
        }

        hotkeys.unregisterAll()
        if settings.hotkeysEnabled {
            registerHotkeys()
        }
    }

    /// ⌃⌥ + arrows = Win + arrows, ⌃⌥Z = Win + Z.
    private func registerHotkeys() {
        let modifiers = controlKey | optionKey
        let arrows: [(Int, SnapDirection)] = [
            (kVK_LeftArrow, .left),
            (kVK_RightArrow, .right),
            (kVK_UpArrow, .up),
            (kVK_DownArrow, .down),
        ]
        for (keyCode, direction) in arrows {
            hotkeys.register(keyCode: keyCode, modifiers: modifiers) { [weak self] in
                guard let self else { return }
                self.snapAssist.dismiss()
                self.flyout.hide()
                self.windowManager.handleKeyboardSnap(direction)
            }
        }

        hotkeys.register(keyCode: kVK_ANSI_Z, modifiers: modifiers) { [weak self] in
            guard let self else { return }
            self.snapAssist.dismiss()
            guard let window = WindowFinder.focusedWindow(), window.isResizable else {
                NSSound.beep()
                return
            }
            self.flyout.show(for: window, anchor: window.zoomButtonFrame, keyboardMode: true)
        }
    }

    // MARK: Single instance

    /// Avoids two copies fighting over the same windows (e.g. one launched at
    /// login and one opened by hand).
    private func anotherInstanceIsRunning() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        let me = ProcessInfo.processInfo.processIdentifier
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .contains { $0.processIdentifier != me }
    }
}
