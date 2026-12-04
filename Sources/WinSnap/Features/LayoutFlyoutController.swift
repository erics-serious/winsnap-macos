import AppKit
import WinSnapCore

/// The Snap Layouts flyout: the panel of layout thumbnails that Windows 11
/// shows when you hover the maximize button (or press Win+Z).
final class LayoutFlyoutController {

    private let windowManager: WindowManager
    private let panel = OverlayPanel(interactive: true, level: .winSnapFlyout)
    private let background = Acrylic.makeBackground(material: .menu, cornerRadius: 10)
    private let picker = LayoutPickerView()

    /// Window the flyout acts on, and the screen its layouts were computed for.
    private var target: AXWindow?
    private var targetScreen: NSScreen?

    /// Area (Cocoa space) that keeps the flyout open in hover mode: the zoom button,
    /// the flyout itself and the space in between.
    private var hoverArea: NSRect = .zero
    private var keyboardMode = false

    private var hoverTimer: Timer?
    private var outsideSince: Date?
    private var clickMonitor: Any?

    /// How long the pointer may leave the flyout before it closes (Windows ≈ 0.3 s).
    private let closeDelay: TimeInterval = 0.3

    var isVisible: Bool { panel.isVisible }

    init(windowManager: WindowManager) {
        self.windowManager = windowManager
        background.addSubview(picker)
        panel.contentView = background

        picker.onSelect = { [weak self] ref in self?.select(ref) }
        picker.onCancel = { [weak self] in self?.hide() }
    }

    // MARK: Showing

    /// Opens the flyout for `window`.
    /// - Parameters:
    ///   - anchor: frame (AX space) of the zoom button; the flyout appears just below it.
    ///   - keyboardMode: `true` when opened with ⌃⌥Z — the flyout takes the keyboard
    ///     (arrows / Return / Escape) and does not close when the mouse moves away.
    func show(for window: AXWindow, anchor: CGRect?, keyboardMode: Bool) {
        guard let windowFrame = window.frame, let screen = ScreenGeometry.screen(for: windowFrame) else { return }
        hide()

        target = window
        targetScreen = screen
        self.keyboardMode = keyboardMode

        // Same layouts as Windows for this screen size, thumbnails shaped like the screen.
        let workArea = screen.axWorkArea
        picker.configure(
            layouts: SnapLayout.available(for: workArea.size),
            cardHeight: 56,
            aspectRatio: workArea.width / max(workArea.height, 1)
        )
        let size = picker.preferredSize
        picker.frame = NSRect(origin: .zero, size: size)

        // Below the zoom button (or below the top of the window), centered, kept on screen.
        let anchorRect = anchor ?? CGRect(x: windowFrame.midX, y: windowFrame.minY, width: 0, height: 28)
        var origin = CGPoint(x: anchorRect.midX - size.width / 2, y: anchorRect.maxY + 6)
        origin.x = min(max(origin.x, workArea.minX + 4), workArea.maxX - size.width - 4)
        origin.y = min(max(origin.y, workArea.minY + 4), workArea.maxY - size.height - 4)

        let frame = ScreenGeometry.cocoaRect(fromAX: CGRect(origin: origin, size: size))
        panel.setFrame(frame, display: true)
        hoverArea = frame.union(ScreenGeometry.cocoaRect(fromAX: anchorRect)).insetBy(dx: -8, dy: -8)

        panel.alphaValue = 0
        panel.acceptsKeyboard = keyboardMode
        if keyboardMode {
            panel.makeKeyAndOrderFront(nil)
            panel.makeFirstResponder(picker)
            picker.highlighted = LayoutPickerView.ZoneRef(layoutIndex: 0, zoneIndex: 0)
        } else {
            panel.orderFrontRegardless()
        }
        panel.invalidateShadow()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            panel.animator().alphaValue = 1
        }

        startWatching()
    }

    func hide() {
        stopWatching()
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        target = nil
        targetScreen = nil
    }

    // MARK: Selection

    private func select(_ ref: LayoutPickerView.ZoneRef) {
        guard let window = target, let screen = targetScreen else { return }
        let layout = picker.layouts[ref.layoutIndex]
        hide()
        windowManager.snap(
            window,
            unit: layout.zones[ref.zoneIndex],
            on: screen,
            slot: LayoutSlot(layout: layout, zoneIndex: ref.zoneIndex),
            offerAssist: true,
            raise: true
        )
    }

    // MARK: Auto-close

    private func startWatching() {
        // Any click in another app closes the flyout (clicks on the flyout itself
        // are not reported to a *global* monitor).
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.hide()
        }

        guard !keyboardMode else { return }
        // In hover mode, close once the pointer stays outside `hoverArea` for `closeDelay`.
        // The timer only runs while the flyout is open.
        outsideSince = nil
        hoverTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            self?.checkPointer()
        }
    }

    private func stopWatching() {
        hoverTimer?.invalidate()
        hoverTimer = nil
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
    }

    private func checkPointer() {
        if hoverArea.contains(NSEvent.mouseLocation) {
            outsideSince = nil
        } else if let since = outsideSince {
            if Date().timeIntervalSince(since) >= closeDelay { hide() }
        } else {
            outsideSince = Date()
        }
    }
}
