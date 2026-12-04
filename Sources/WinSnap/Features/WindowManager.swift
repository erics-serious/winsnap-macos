import AppKit
import WinSnapCore

/// Describes a completed snap, so Snap Assist can offer to fill the other zones.
struct SnapEvent {
    let window: AXWindow
    let slot: LayoutSlot
    let screen: NSScreen
}

/// Performs every window operation (snap, restore, minimize) and remembers the
/// size each window had before it was snapped, so it can be restored later —
/// exactly like Windows does when you drag a snapped window away.
final class WindowManager {

    private let settings: Settings

    /// Called after a snap that may start Snap Assist.
    var onSnap: ((SnapEvent) -> Void)?

    /// What we know about a window we snapped.
    private struct SnapRecord {
        /// Frame before the first snap — where "restore" sends the window back.
        var restoreFrame: CGRect
        /// Frame right after the last snap — lets us check the user did not
        /// resize the window manually since.
        var snappedFrame: CGRect
    }

    private var records: [WindowKey: SnapRecord] = [:]

    /// Upper bound on remembered windows (closed windows are never reported,
    /// so we simply drop old entries when the dictionary grows too large).
    private let maxRecords = 200

    init(settings: Settings) {
        self.settings = settings
    }

    private var gap: CGFloat { CGFloat(settings.windowGap) }

    // MARK: Snapping

    /// Snaps `window` to a zone of `screen`.
    ///
    /// - Parameters:
    ///   - unit: zone in unit space (see `SnapLayout`).
    ///   - slot: layout zone the snap belongs to; when not `nil` and `offerAssist`
    ///     is `true`, `onSnap` fires so Snap Assist can start.
    ///   - raise: bring the window to the front (used by the flyout & Snap Assist).
    func snap(
        _ window: AXWindow,
        unit: CGRect,
        on screen: NSScreen,
        slot: LayoutSlot?,
        offerAssist: Bool,
        raise: Bool = false
    ) {
        guard !window.isFullScreen else { return }
        if window.isMinimized { window.setMinimized(false) }
        guard let current = window.frame else { return }

        let target = SnapGeometry.frame(for: unit, in: screen.axWorkArea, gap: gap)
        window.setFrame(target)
        if raise { window.raise() }

        // Read the frame back: the app may have enforced a minimum size.
        remember(window, previous: current, snapped: window.frame ?? target)

        if offerAssist, let slot {
            onSnap?(SnapEvent(window: window, slot: slot, screen: screen))
        }
    }

    func snap(_ window: AXWindow, to position: SnapPosition, on screen: NSScreen, offerAssist: Bool) {
        snap(window, unit: position.unitRect, on: screen, slot: position.layoutSlot, offerAssist: offerAssist)
    }

    /// Gives the window back the frame it had before being snapped. Windows that
    /// we did not snap ourselves are centered at two thirds of the screen.
    func restore(_ window: AXWindow, on screen: NSScreen) {
        let workArea = screen.axWorkArea
        if let record = records.removeValue(forKey: window.key) {
            window.setFrame(SnapGeometry.clamp(record.restoreFrame, into: workArea))
        } else {
            let size = CGSize(width: (workArea.width * 2 / 3).rounded(), height: (workArea.height * 2 / 3).rounded())
            window.setFrame(SnapGeometry.centered(size: size, in: workArea))
        }
    }

    func minimize(_ window: AXWindow) {
        records.removeValue(forKey: window.key)
        window.setMinimized(true)
    }

    // MARK: Un-snapping while dragging

    /// Called when the user starts dragging a window. If WinSnap snapped that
    /// window and it was not resized since, give it its original size back while
    /// keeping it under the cursor (Windows behaviour).
    func unsnapForDrag(_ window: AXWindow, currentFrame: CGRect, cursor: CGPoint) {
        guard let record = records[window.key] else { return }
        records.removeValue(forKey: window.key)

        // The user may have resized the window by hand since the snap: then keep it as is.
        // (Only sizes are compared: the window has already started moving.)
        let sameSize = abs(currentFrame.width - record.snappedFrame.width) <= 4
            && abs(currentFrame.height - record.snappedFrame.height) <= 4
        guard sameSize, record.restoreFrame.size != currentFrame.size
        else { return }

        let frame = SnapGeometry.unsnapFrame(snappedFrame: currentFrame, restoreSize: record.restoreFrame.size, cursor: cursor)
        window.setFrame(frame)
    }

    // MARK: Keyboard shortcuts

    /// Windows 11 "Win + arrow" behaviour applied to the focused window.
    func handleKeyboardSnap(_ direction: SnapDirection) {
        guard let window = WindowFinder.focusedWindow(),
              !window.isFullScreen,
              let frame = window.frame,
              let screen = ScreenGeometry.screen(for: frame)
        else {
            NSSound.beep()
            return
        }

        let current = SnapPosition.classify(frame: frame, workArea: screen.axWorkArea, gap: gap)
        let leftScreen = ScreenGeometry.neighbor(of: screen, direction: -1)
        let rightScreen = ScreenGeometry.neighbor(of: screen, direction: 1)

        let action = KeyboardSnapLogic.action(
            for: direction,
            current: current,
            hasDisplayOnLeft: leftScreen != nil,
            hasDisplayOnRight: rightScreen != nil
        )

        switch action {
        case let .snap(position, displayOffset):
            let target: NSScreen
            switch displayOffset {
            case ..<0: target = leftScreen ?? screen
            case 1...: target = rightScreen ?? screen
            default: target = screen
            }
            snap(window, to: position, on: target, offerAssist: true)
        case .restore:
            restore(window, on: screen)
        case .minimize:
            minimize(window)
        case .none:
            break
        }
    }

    // MARK: Bookkeeping

    private func remember(_ window: AXWindow, previous: CGRect, snapped: CGRect) {
        let key = window.key
        if var record = records[key],
           SnapGeometry.approximatelyEqual(previous, record.snappedFrame, tolerance: 4) {
            // Moving from one zone to another: keep the original restore frame.
            record.snappedFrame = snapped
            records[key] = record
            return
        }
        if records.count >= maxRecords, let anyKey = records.keys.first {
            records.removeValue(forKey: anyKey)
        }
        records[key] = SnapRecord(restoreFrame: previous, snappedFrame: snapped)
    }
}
