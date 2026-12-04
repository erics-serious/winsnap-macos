import AppKit
import WinSnapCore

/// Snap Assist: after a window is snapped, the remaining zones of the layout are
/// filled one by one — each time WinSnap shows the other open windows in the
/// next empty zone, and the chosen one is snapped there.
///
/// Dismissed with Escape, by clicking outside, or by clicking the empty background.
final class SnapAssistController {

    private let windowManager: WindowManager
    private let settings: Settings

    private let panel = OverlayPanel(interactive: true, level: .floating)
    private let background = Acrylic.makeBackground(material: .hudWindow, cornerRadius: 12)
    private let scrollView = NSScrollView()
    private let tilesView = SnapAssistTilesView()
    private var clickMonitor: Any?

    /// The layout being filled.
    private struct Session {
        let layout: SnapLayout
        let screen: NSScreen
        var filledZones: Set<Int>
        var snappedWindows: Set<WindowKey>
        var currentZone: Int = 0
    }

    private var session: Session?

    var isActive: Bool { session != nil }

    init(windowManager: WindowManager, settings: Settings) {
        self.windowManager = windowManager
        self.settings = settings

        panel.acceptsKeyboard = true
        let initialFrame = NSRect(x: 0, y: 0, width: 400, height: 300)
        background.frame = initialFrame
        scrollView.frame = initialFrame
        scrollView.autoresizingMask = [.width, .height]
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.documentView = tilesView
        background.addSubview(scrollView)
        panel.contentView = background

        tilesView.onSelect = { [weak self] item in self?.choose(item) }
        tilesView.onCancel = { [weak self] in self?.dismiss() }
    }

    // MARK: Session

    /// Starts Snap Assist after `event` (no-op if disabled or nothing to fill).
    func begin(after event: SnapEvent) {
        guard settings.snapAssistEnabled else { return }
        dismiss()
        session = Session(
            layout: event.slot.layout,
            screen: event.screen,
            filledZones: [event.slot.zoneIndex],
            snappedWindows: [event.window.key]
        )
        showNextZone()
    }

    func dismiss() {
        session = nil
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        if panel.isVisible { panel.orderOut(nil) }
        tilesView.items = [] // release window references
    }

    private func showNextZone() {
        guard var session,
              let zone = session.layout.nextEmptyZone(filled: session.filledZones)
        else {
            dismiss()
            return
        }

        let windows = WindowFinder.switchableWindows(excluding: session.snappedWindows)
        guard !windows.isEmpty else {
            dismiss()
            return
        }

        session.currentZone = zone
        self.session = session

        // Fill the empty zone with the panel.
        let zoneFrame = SnapGeometry.frame(for: session.layout.zones[zone], in: session.screen.axWorkArea,
                                           gap: CGFloat(settings.windowGap))
        let frame = ScreenGeometry.cocoaRect(fromAX: zoneFrame).insetBy(dx: 6, dy: 6)
        panel.setFrame(frame, display: false)

        tilesView.availableWidth = scrollView.contentSize.width
        tilesView.minimumHeight = scrollView.contentSize.height
        tilesView.items = windows.map(makeItem)
        tilesView.scroll(.zero)

        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(tilesView)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            panel.animator().alphaValue = 1
        }

        if clickMonitor == nil {
            // A click in any other app ends Snap Assist.
            clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                self?.dismiss()
            }
        }
    }

    private func choose(_ item: SnapAssistItem) {
        guard var session else { return }
        let zone = session.currentZone

        windowManager.snap(
            item.window,
            unit: session.layout.zones[zone],
            on: session.screen,
            slot: nil,
            offerAssist: false,
            raise: true
        )
        session.filledZones.insert(zone)
        session.snappedWindows.insert(item.window.key)
        self.session = session
        showNextZone()
    }

    private func makeItem(_ window: AXWindow) -> SnapAssistItem {
        let app = window.application
        let appName = app?.localizedName ?? ""
        let title = window.title.flatMap { $0.isEmpty ? nil : $0 } ?? appName
        return SnapAssistItem(window: window, title: title, appName: appName, icon: app?.icon)
    }
}
