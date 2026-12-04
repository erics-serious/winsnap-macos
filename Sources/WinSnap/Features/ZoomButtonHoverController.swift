import AppKit
import ApplicationServices

/// Opens the Snap Layouts flyout when the pointer rests on a window's green
/// maximize ("zoom") button — the macOS equivalent of the Windows 11 maximize button.
///
/// Performance: we never query the Accessibility API while the mouse moves.
/// Each mouse move only re-arms a timer; a single hit-test runs once the pointer
/// has been still for `Settings.hoverDelay` seconds.
final class ZoomButtonHoverController {

    private let flyout: LayoutFlyoutController
    private let settings: Settings
    private var monitor: Any?
    private var pendingCheck: DispatchWorkItem?

    init(flyout: LayoutFlyoutController, settings: Settings) {
        self.flyout = flyout
        self.settings = settings
    }

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            self?.mouseMoved()
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        pendingCheck?.cancel()
        pendingCheck = nil
    }

    private func mouseMoved() {
        pendingCheck?.cancel()
        // While open, the flyout handles the pointer itself.
        guard !flyout.isVisible else { return }

        let check = DispatchWorkItem { [weak self] in self?.checkHover() }
        pendingCheck = check
        DispatchQueue.main.asyncAfter(deadline: .now() + settings.hoverDelay, execute: check)
    }

    private func checkHover() {
        // Ignore while a mouse button is pressed (the user is dragging something).
        guard NSEvent.pressedMouseButtons == 0, !flyout.isVisible else { return }

        let point = ScreenGeometry.mouseLocation
        guard let element = WindowFinder.element(at: point),
              element.stringValue(kAXSubroleAttribute) == kAXZoomButtonSubrole,
              let windowElement = WindowFinder.windowElement(containing: element),
              let window = AXWindow(element: windowElement),
              window.pid != ProcessInfo.processInfo.processIdentifier,
              window.isResizable,
              !window.isFullScreen
        else { return }

        flyout.show(for: window, anchor: element.frame, keyboardMode: false)
    }
}
