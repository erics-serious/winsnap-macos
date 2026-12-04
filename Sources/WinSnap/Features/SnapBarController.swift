import AppKit
import WinSnapCore

/// The layouts bar that drops down at the top-center of the screen while a
/// window is being dragged near the top (Windows 11 22H2 "snap bar").
///
/// While dragging, the mouse is captured by the dragged window's app, so this
/// panel never receives events: `DragSnapController` feeds it the cursor
/// position and the bar hit-tests its own zones.
final class SnapBarController {

    private let panel = OverlayPanel(interactive: false, level: .winSnapFlyout)
    private let background = Acrylic.makeBackground(material: .menu, cornerRadius: 10)
    private let picker = LayoutPickerView()

    /// Screen the bar is currently configured for.
    private weak var screen: NSScreen?
    private(set) var isVisible = false

    /// Frame of the bar in AX space (valid while visible).
    private var barFrame: CGRect = .zero

    init() {
        background.addSubview(picker)
        panel.contentView = background
    }

    /// Updates the bar for the current cursor position (AX space).
    /// - Returns: the hovered layout zone, if any, and whether the cursor is over
    ///   the bar (in which case edge snapping must be ignored).
    func update(cursor: CGPoint, screen: NSScreen) -> (slot: LayoutSlot?, isOverBar: Bool) {
        // Recomputing the layout is only needed when the cursor changes display.
        if screen != self.screen {
            configure(for: screen)
        }

        // The bar appears when the cursor gets close to the top-center of the screen,
        // and stays while the cursor is on it.
        let screenFrame = screen.axFrame
        let activationArea = CGRect(
            x: barFrame.minX - 60,
            y: screenFrame.minY,
            width: barFrame.width + 120,
            height: barFrame.maxY + 24 - screenFrame.minY
        )
        guard activationArea.contains(cursor) else {
            hide()
            return (nil, false)
        }
        if !isVisible {
            configure(for: screen) // picks up resolution / Dock changes since last time
            show()
        }

        let isOverBar = barFrame.insetBy(dx: -4, dy: -4).contains(cursor)
        guard isOverBar,
              let ref = picker.zone(atScreenPoint: ScreenGeometry.cocoaPoint(fromAX: cursor))
        else {
            picker.highlighted = nil
            return (nil, isOverBar)
        }
        picker.highlighted = ref
        return (LayoutSlot(layout: picker.layouts[ref.layoutIndex], zoneIndex: ref.zoneIndex), true)
    }

    func hide() {
        guard isVisible else { return }
        isVisible = false
        picker.highlighted = nil
        panel.orderOut(nil)
    }

    // MARK: Private

    private func configure(for screen: NSScreen) {
        self.screen = screen
        let workArea = screen.axWorkArea
        picker.configure(
            layouts: SnapLayout.available(for: workArea.size),
            cardHeight: 40,
            aspectRatio: workArea.width / max(workArea.height, 1)
        )
        let size = picker.preferredSize
        picker.frame = NSRect(origin: .zero, size: size)

        // Just below the menu bar, horizontally centered on the display.
        barFrame = CGRect(
            x: (screen.axFrame.midX - size.width / 2).rounded(),
            y: workArea.minY + 8,
            width: size.width,
            height: size.height
        )
        panel.setFrame(ScreenGeometry.cocoaRect(fromAX: barFrame), display: true)
    }

    private func show() {
        isVisible = true
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            panel.animator().alphaValue = 1
        }
    }
}
