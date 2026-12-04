import AppKit
import ApplicationServices

/// A window belonging to another application, driven through the Accessibility API.
///
/// macOS offers no public API to move other apps' windows except Accessibility,
/// which is why WinSnap needs the "Accessibility" permission (and only that one).
final class AXWindow {
    let element: AXUIElement
    let pid: pid_t

    init(element: AXUIElement, pid: pid_t) {
        self.element = element
        self.pid = pid
    }

    convenience init?(element: AXUIElement) {
        guard let pid = element.pid else { return nil }
        self.init(element: element, pid: pid)
    }

    /// Identity usable as a dictionary key (two AXUIElements pointing at the same
    /// window compare equal through CFEqual even if they are different objects).
    var key: WindowKey { WindowKey(element: element) }

    // MARK: Properties

    var frame: CGRect? { element.frame }
    var title: String? { element.stringValue(kAXTitleAttribute) }
    var role: String? { element.stringValue(kAXRoleAttribute) }
    var subrole: String? { element.stringValue(kAXSubroleAttribute) }
    var isMinimized: Bool { element.boolValue(kAXMinimizedAttribute) ?? false }

    /// Native macOS full-screen windows live in their own Space and must not be snapped.
    var isFullScreen: Bool { element.boolValue("AXFullScreen") ?? false }

    /// Regular document/app windows (excludes dialogs, sheets, palettes, tooltips...).
    var isStandardWindow: Bool { subrole == kAXStandardWindowSubrole }

    /// Whether the app lets us change the window size.
    var isResizable: Bool { element.isSettable(kAXSizeAttribute) }

    /// Frame of the green "zoom" (maximize) button in the title bar, if any.
    var zoomButtonFrame: CGRect? { element.elementValue(kAXZoomButtonAttribute)?.frame }

    var application: NSRunningApplication? { NSRunningApplication(processIdentifier: pid) }

    // MARK: Actions

    /// Moves and resizes the window.
    ///
    /// Two classic Accessibility quirks are handled here:
    ///  1. Apps with "AXEnhancedUserInterface" enabled (set by VoiceOver & co.)
    ///     animate every change, which makes snapping slow; we switch it off
    ///     for the duration of the move.
    ///  2. Setting the size first, then the position, then the size again makes
    ///     the result correct even when moving between displays of different
    ///     sizes (the first resize may be refused if the window would overflow).
    func setFrame(_ frame: CGRect) {
        let app = AXUIElementCreateApplication(pid)
        let enhanced = app.boolValue("AXEnhancedUserInterface") ?? false
        if enhanced { app.setValue("AXEnhancedUserInterface", kCFBooleanFalse) }
        defer { if enhanced { app.setValue("AXEnhancedUserInterface", kCFBooleanTrue) } }

        element.setSize(kAXSizeAttribute, frame.size)
        element.setPoint(kAXPositionAttribute, frame.origin)
        element.setSize(kAXSizeAttribute, frame.size)
    }

    func setMinimized(_ minimized: Bool) {
        // NSNumber(value: Bool) is toll-free bridged to kCFBooleanTrue / kCFBooleanFalse.
        element.setValue(kAXMinimizedAttribute, NSNumber(value: minimized))
    }

    /// Brings the window (and its app) to the front.
    func raise() {
        element.setValue(kAXMainAttribute, kCFBooleanTrue)
        AXUIElementPerformAction(element, kAXRaiseAction as CFString)
        application?.activate(options: [])
    }
}

/// Hashable wrapper so windows can be used as dictionary keys / set members.
struct WindowKey: Hashable {
    let element: AXUIElement

    static func == (lhs: WindowKey, rhs: WindowKey) -> Bool {
        CFEqual(lhs.element, rhs.element)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(CFHash(element))
    }
}
