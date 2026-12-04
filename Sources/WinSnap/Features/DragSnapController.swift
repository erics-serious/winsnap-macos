import AppKit
import WinSnapCore

/// Snapping by dragging a window (Windows "Aero Snap"):
///   • drag to the left / right edge → half of the screen
///   • drag to a corner             → quarter
///   • drag to the top edge         → maximize
///   • drag near the top-center     → snap bar with every layout
/// A translucent preview shows the destination; releasing the mouse snaps.
///
/// How a window drag is detected without any private API:
///   1. On mouse down we only store the location (no work at all for normal clicks).
///   2. On the first drag event we look up the window under that location once.
///   3. On the next few drag events we compare the window position with its
///      initial one: if it moved (and its size did not change), the user is
///      dragging the window. Otherwise (text selection, resize, file drag...)
///      we ignore the rest of the gesture.
///   4. While a window is being dragged, only the cursor position is used —
///      no Accessibility call per mouse event.
final class DragSnapController {

    private let windowManager: WindowManager
    private let settings: Settings
    private let preview = SnapPreviewWindow()
    private let snapBar = SnapBarController()
    private let resolver = EdgeSnapResolver()
    private var monitors: [Any] = []

    /// State of the current mouse gesture.
    private enum Phase {
        case idle
        /// Button down, window not looked up yet.
        case pressed(start: CGPoint)
        /// Waiting to see whether the window under the cursor moves.
        case tracking(window: AXWindow, start: CGPoint, initialFrame: CGRect, samples: Int)
        /// A window is being dragged (`windowNumber`: its window-server number).
        case moving(window: AXWindow, windowNumber: Int?)
        /// Not a window drag: ignore until the button is released.
        case ignoring
    }

    private var phase: Phase = .idle

    /// Where the window will go if the mouse is released now.
    private struct DropTarget {
        let unit: CGRect
        let screen: NSScreen
        let slot: LayoutSlot?
        let frame: CGRect
    }

    private var dropTarget: DropTarget?

    /// Drag events to wait for the window to move before giving up.
    private let maxTrackingSamples = 40
    /// Distance (points) after which a gesture that did not move a window is ignored.
    private let maxTrackingDistance: CGFloat = 80

    init(windowManager: WindowManager, settings: Settings) {
        self.windowManager = windowManager
        self.settings = settings
    }

    // MARK: Lifecycle

    func start() {
        guard monitors.isEmpty else { return }
        let handlers: [(NSEvent.EventTypeMask, () -> Void)] = [
            (.leftMouseDown, { [weak self] in self?.mouseDown() }),
            (.leftMouseDragged, { [weak self] in self?.mouseDragged() }),
            (.leftMouseUp, { [weak self] in self?.mouseUp() }),
        ]
        for (mask, handler) in handlers {
            if let monitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { _ in handler() }) {
                monitors.append(monitor)
            }
        }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
        reset()
    }

    // MARK: Mouse events

    private func mouseDown() {
        phase = .pressed(start: ScreenGeometry.mouseLocation)
    }

    private func mouseDragged() {
        let cursor = ScreenGeometry.mouseLocation

        switch phase {
        case .idle, .ignoring:
            return

        case let .pressed(start):
            // First drag event: find the window that was clicked (single AX lookup).
            guard let window = WindowFinder.window(at: start),
                  !window.isFullScreen,
                  window.isResizable,
                  let frame = window.frame
            else {
                phase = .ignoring
                return
            }
            phase = .tracking(window: window, start: start, initialFrame: frame, samples: 0)

        case let .tracking(window, start, initialFrame, samples):
            guard let frame = window.frame else {
                phase = .ignoring
                return
            }
            let sizeChanged = abs(frame.width - initialFrame.width) > 1 || abs(frame.height - initialFrame.height) > 1
            let moved = abs(frame.minX - initialFrame.minX) >= 1 || abs(frame.minY - initialFrame.minY) >= 1

            if sizeChanged {
                phase = .ignoring // the user is resizing the window
            } else if moved {
                beginMoving(window, frame: frame, cursor: cursor)
            } else if samples >= maxTrackingSamples || hypot(cursor.x - start.x, cursor.y - start.y) > maxTrackingDistance {
                phase = .ignoring // text selection, drag & drop of a file, etc.
            } else {
                phase = .tracking(window: window, start: start, initialFrame: initialFrame, samples: samples + 1)
            }

        case let .moving(_, windowNumber):
            updateDropTarget(cursor: cursor, windowNumber: windowNumber)
        }
    }

    private func mouseUp() {
        defer { reset() }
        guard case let .moving(window, _) = phase, let target = dropTarget else { return }

        // Let the app finish its own end-of-drag handling before moving the window,
        // otherwise some apps put the window back where the drag ended.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [windowManager] in
            windowManager.snap(window, unit: target.unit, on: target.screen, slot: target.slot, offerAssist: true)
        }
    }

    // MARK: Helpers

    private func beginMoving(_ window: AXWindow, frame: CGRect, cursor: CGPoint) {
        if settings.restoreSizeOnDrag {
            windowManager.unsnapForDrag(window, currentFrame: frame, cursor: cursor)
        }
        // One window-server lookup per drag, so the preview can be drawn below the window.
        let windowNumber = WindowFinder.windowNumber(of: window)
        phase = .moving(window: window, windowNumber: windowNumber)
        updateDropTarget(cursor: cursor, windowNumber: windowNumber)
    }

    private func updateDropTarget(cursor: CGPoint, windowNumber: Int?) {
        guard let screen = ScreenGeometry.screen(containing: cursor) else { return }
        var target: DropTarget?

        // 1. Snap bar (top-center of the screen).
        var isOverBar = false
        if settings.snapBarEnabled {
            let result = snapBar.update(cursor: cursor, screen: screen)
            isOverBar = result.isOverBar
            if let slot = result.slot {
                target = makeTarget(unit: slot.unitRect, screen: screen, slot: slot)
            }
        }

        // 2. Screen edges and corners.
        if target == nil, !isOverBar, settings.dragSnapEnabled,
           let position = resolver.position(for: cursor, screenFrame: screen.axFrame) {
            target = makeTarget(unit: position.unitRect, screen: screen, slot: position.layoutSlot)
        }

        dropTarget = target
        if let target {
            preview.show(frame: target.frame, below: windowNumber)
        } else {
            preview.hide()
        }
    }

    private func makeTarget(unit: CGRect, screen: NSScreen, slot: LayoutSlot?) -> DropTarget {
        let frame = SnapGeometry.frame(for: unit, in: screen.axWorkArea, gap: CGFloat(settings.windowGap))
        return DropTarget(unit: unit, screen: screen, slot: slot, frame: frame)
    }

    private func reset() {
        phase = .idle
        dropTarget = nil
        preview.hide()
        snapBar.hide()
    }
}
