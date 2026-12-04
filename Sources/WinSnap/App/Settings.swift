import Foundation

/// User preferences, persisted in UserDefaults (`io.github.erics-serious.winsnap`).
///
/// Values are cached in memory: features read them on every mouse event, and a
/// stored property is much cheaper than a UserDefaults lookup. Every change is
/// written back immediately and broadcast with `Settings.didChange` so that the
/// app can start / stop the matching feature.
final class Settings {
    static let shared = Settings()

    /// Posted on the main thread whenever a setting changes.
    static let didChange = Notification.Name("WinSnapSettingsDidChange")

    private let defaults: UserDefaults

    private enum Key {
        static let dragSnap = "dragSnapEnabled"
        static let hoverLayouts = "hoverLayoutsEnabled"
        static let snapBar = "snapBarEnabled"
        static let snapAssist = "snapAssistEnabled"
        static let hotkeys = "hotkeysEnabled"
        static let restoreSizeOnDrag = "restoreSizeOnDrag"
        static let windowGap = "windowGap"
        static let hoverDelay = "hoverDelay"
        static let hasLaunchedBefore = "hasLaunchedBefore"
        static let nativeTilingPromptShown = "nativeTilingPromptShown"
    }

    // MARK: Features

    /// Drag a window to a screen edge / corner to snap it (Aero Snap).
    var dragSnapEnabled: Bool { didSet { store(dragSnapEnabled, Key.dragSnap) } }

    /// Show the Snap Layouts flyout when hovering the green maximize button.
    var hoverLayoutsEnabled: Bool { didSet { store(hoverLayoutsEnabled, Key.hoverLayouts) } }

    /// Show the layouts bar at the top of the screen while dragging a window.
    var snapBarEnabled: Bool { didSet { store(snapBarEnabled, Key.snapBar) } }

    /// After a snap, offer the other windows to fill the remaining zones.
    var snapAssistEnabled: Bool { didSet { store(snapAssistEnabled, Key.snapAssist) } }

    /// ⌃⌥ + arrows / ⌃⌥Z keyboard shortcuts.
    var hotkeysEnabled: Bool { didSet { store(hotkeysEnabled, Key.hotkeys) } }

    /// Give a snapped window its previous size back when it is dragged away.
    var restoreSizeOnDrag: Bool { didSet { store(restoreSizeOnDrag, Key.restoreSizeOnDrag) } }

    // MARK: Tuning

    /// Space (points) between snapped windows. 0 = edge to edge, like Windows.
    var windowGap: Double { didSet { store(windowGap, Key.windowGap) } }

    /// How long (seconds) the cursor must rest on the maximize button before the flyout opens.
    var hoverDelay: Double { didSet { store(hoverDelay, Key.hoverDelay) } }

    /// `false` until the first launch completed (used to enable launch at login once).
    var hasLaunchedBefore: Bool { didSet { store(hasLaunchedBefore, Key.hasLaunchedBefore) } }

    /// Whether we already asked about disabling macOS' own tiling (see `NativeTiling`).
    var nativeTilingPromptShown: Bool { didSet { store(nativeTilingPromptShown, Key.nativeTilingPromptShown) } }

    // MARK: Init

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.dragSnap: true,
            Key.hoverLayouts: true,
            Key.snapBar: true,
            Key.snapAssist: true,
            Key.hotkeys: true,
            Key.restoreSizeOnDrag: true,
            Key.windowGap: 0.0,
            Key.hoverDelay: 0.35,
            Key.hasLaunchedBefore: false,
            Key.nativeTilingPromptShown: false,
        ])

        // Note: property observers are not called from an initializer.
        dragSnapEnabled = defaults.bool(forKey: Key.dragSnap)
        hoverLayoutsEnabled = defaults.bool(forKey: Key.hoverLayouts)
        snapBarEnabled = defaults.bool(forKey: Key.snapBar)
        snapAssistEnabled = defaults.bool(forKey: Key.snapAssist)
        hotkeysEnabled = defaults.bool(forKey: Key.hotkeys)
        restoreSizeOnDrag = defaults.bool(forKey: Key.restoreSizeOnDrag)
        windowGap = max(0, defaults.double(forKey: Key.windowGap))
        hoverDelay = min(max(defaults.double(forKey: Key.hoverDelay), 0.1), 2.0)
        hasLaunchedBefore = defaults.bool(forKey: Key.hasLaunchedBefore)
        nativeTilingPromptShown = defaults.bool(forKey: Key.nativeTilingPromptShown)
    }

    private func store(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
        NotificationCenter.default.post(name: Settings.didChange, object: self)
    }
}
