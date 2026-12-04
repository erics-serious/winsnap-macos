import AppKit
import ApplicationServices
import WinSnapCore

/// Locates windows of other applications: the one under the cursor, the focused
/// one, or every window that Snap Assist could offer.
enum WindowFinder {

    /// System-wide Accessibility element, used for hit-testing the screen.
    private static let systemWide: AXUIElement = {
        let element = AXUIElementCreateSystemWide()
        // Never let a frozen app freeze WinSnap: give up on AX calls after 0.5 s.
        AXUIElementSetMessagingTimeout(element, 0.5)
        return element
    }()

    private static var ownPID: pid_t { ProcessInfo.processInfo.processIdentifier }

    // MARK: Hit testing

    /// Deepest Accessibility element at `point` (AX space) — e.g. a button.
    static func element(at point: CGPoint) -> AXUIElement? {
        var element: AXUIElement?
        let error = AXUIElementCopyElementAtPosition(systemWide, Float(point.x), Float(point.y), &element)
        return error == .success ? element : nil
    }

    /// Walks up the Accessibility hierarchy from `element` to its window.
    static func windowElement(containing element: AXUIElement) -> AXUIElement? {
        if element.stringValue(kAXRoleAttribute) == kAXWindowRole { return element }
        if let window = element.elementValue(kAXWindowAttribute) { return window }

        // Some apps do not expose AXWindow on every element: climb manually.
        var current = element
        for _ in 0..<40 {
            guard let parent = current.elementValue(kAXParentAttribute) else { break }
            if parent.stringValue(kAXRoleAttribute) == kAXWindowRole { return parent }
            current = parent
        }
        return nil
    }

    /// The window of another app located under `point` (AX space).
    static func window(at point: CGPoint) -> AXWindow? {
        if let element = element(at: point),
           let windowElement = windowElement(containing: element),
           let window = AXWindow(element: windowElement),
           window.pid != ownPID {
            return window
        }
        // Accessibility hit-testing fails for a few apps (some Electron / Java apps):
        // fall back to the window server's list of on-screen windows.
        return windowFromWindowList(at: point)
    }

    /// The focused window of the frontmost application.
    static func focusedWindow() -> AXWindow? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ownPID else { return nil }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(axApp, 0.5)
        guard let element = axApp.elementValue(kAXFocusedWindowAttribute) ?? axApp.elementValue(kAXMainWindowAttribute)
        else { return nil }
        return AXWindow(element: element, pid: app.processIdentifier)
    }

    // MARK: Snap Assist candidates

    /// Every standard window of regular apps, front-most first, excluding `excluded`.
    /// Minimized windows are included (at the end), like on Windows.
    static func switchableWindows(excluding excluded: Set<WindowKey>) -> [AXWindow] {
        let zOrder = onScreenWindows()
        var ranked: [(window: AXWindow, rank: Int)] = []

        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && !app.isHidden && app.processIdentifier != ownPID {
            let pid = app.processIdentifier
            let axApp = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(axApp, 0.25)

            for element in axApp.elementsValue(kAXWindowsAttribute) {
                let window = AXWindow(element: element, pid: pid)
                guard window.isStandardWindow, !window.isFullScreen, !excluded.contains(window.key) else { continue }

                // Rank windows by their position in the window server's z-order.
                var rank = Int.max
                if let frame = window.frame,
                   let index = zOrder.firstIndex(where: {
                       $0.pid == pid && SnapGeometry.approximatelyEqual($0.bounds, frame, tolerance: 2)
                   }) {
                    rank = index
                }
                ranked.append((window, rank))
            }
        }
        return ranked.sorted { $0.rank < $1.rank }.map(\.window)
    }

    // MARK: Window server fallback

    private struct WindowServerEntry {
        let number: Int
        let pid: pid_t
        let bounds: CGRect
    }

    /// Window-server number of `window` (used to order our overlays relative to it).
    /// Found by matching owner PID and frame, which needs no extra permission.
    static func windowNumber(of window: AXWindow) -> Int? {
        // The window may be moving while we look, so take the closest match
        // rather than requiring an exact one.
        let frame = window.frame
        let best = onScreenWindows()
            .filter { $0.pid == window.pid }
            .min { mismatch(frame, $0.bounds) < mismatch(frame, $1.bounds) }
        guard let best, mismatch(frame, best.bounds) < 200 else { return nil }
        return best.number
    }

    /// Normal-level on-screen windows, front to back, as reported by the window server.
    /// Bounds and owner PID are readable without the Screen Recording permission.
    private static func onScreenWindows() -> [WindowServerEntry] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }

        return list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let number = (info[kCGWindowNumber as String] as? NSNumber)?.intValue,
                  let pid = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  let boundsDictionary = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDictionary as CFDictionary)
            else { return nil }
            return WindowServerEntry(number: number, pid: pid, bounds: bounds)
        }
    }

    private static func windowFromWindowList(at point: CGPoint) -> AXWindow? {
        guard let entry = onScreenWindows().first(where: { $0.pid != ownPID && $0.bounds.contains(point) })
        else { return nil }

        // Match the window server entry with the app's Accessibility windows by frame.
        let axApp = AXUIElementCreateApplication(entry.pid)
        AXUIElementSetMessagingTimeout(axApp, 0.25)
        let candidates = axApp.elementsValue(kAXWindowsAttribute).map { AXWindow(element: $0, pid: entry.pid) }
        return candidates.min { lhs, rhs in
            mismatch(lhs.frame, entry.bounds) < mismatch(rhs.frame, entry.bounds)
        }
    }

    /// How different a window frame is from `bounds` (lower is better).
    private static func mismatch(_ frame: CGRect?, _ bounds: CGRect) -> CGFloat {
        guard let frame else { return .greatestFiniteMagnitude }
        return abs(frame.minX - bounds.minX) + abs(frame.minY - bounds.minY)
            + abs(frame.width - bounds.width) + abs(frame.height - bounds.height)
    }
}
