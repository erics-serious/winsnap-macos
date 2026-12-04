import AppKit
import WinSnapCore

/// Draws a row of layout thumbnails (like the Windows 11 Snap Layouts flyout)
/// and reports which zone is hovered / clicked.
///
/// The view is used in two places:
///   • the flyout (mouse hover + click, or keyboard arrows + Return);
///   • the snap bar shown while dragging. During a drag the mouse belongs to
///     the dragged window, so the view receives no events; the owner then calls
///     `zone(atScreenPoint:)` and sets `highlighted` itself.
final class LayoutPickerView: NSView {

    /// Identifies one zone of one of the displayed layouts.
    struct ZoneRef: Equatable {
        let layoutIndex: Int
        let zoneIndex: Int
    }

    // MARK: Configuration

    private(set) var layouts: [SnapLayout] = []
    private var cardSize = NSSize(width: 90, height: 56)

    private let padding: CGFloat = 10
    private let cardSpacing: CGFloat = 12
    /// Space between two zones of the same card.
    private let zoneSpacing: CGFloat = 4

    /// Zone under the mouse (or selected with the keyboard).
    var highlighted: ZoneRef? {
        didSet { if oldValue != highlighted { needsDisplay = true } }
    }

    /// Called when a zone is clicked or chosen with Return.
    var onSelect: ((ZoneRef) -> Void)?
    /// Called when Escape is pressed.
    var onCancel: (() -> Void)?

    /// Sets the layouts to show. `aspectRatio` (width / height of the target
    /// screen) shapes the thumbnails like the screen.
    func configure(layouts: [SnapLayout], cardHeight: CGFloat, aspectRatio: CGFloat) {
        self.layouts = layouts
        let width = (cardHeight * aspectRatio).rounded()
        cardSize = NSSize(width: min(max(width, cardHeight * 1.2), cardHeight * 2.2), height: cardHeight)
        highlighted = nil
        setFrameSize(preferredSize)
        needsDisplay = true
    }

    /// Size needed to show every layout.
    var preferredSize: NSSize {
        let count = CGFloat(max(layouts.count, 1))
        return NSSize(
            width: padding * 2 + count * cardSize.width + (count - 1) * cardSpacing,
            height: padding * 2 + cardSize.height
        )
    }

    // MARK: Geometry

    // Top-left origin makes the unit-space math direct.
    override var isFlipped: Bool { true }

    private func cardRect(_ index: Int) -> NSRect {
        NSRect(
            x: padding + CGFloat(index) * (cardSize.width + cardSpacing),
            y: padding,
            width: cardSize.width,
            height: cardSize.height
        )
    }

    /// Hit area of a zone (no spacing, so the pointer never falls "between" zones).
    private func zoneHitRect(_ ref: ZoneRef) -> NSRect {
        let card = cardRect(ref.layoutIndex)
        let unit = layouts[ref.layoutIndex].zones[ref.zoneIndex]
        return NSRect(
            x: card.minX + unit.minX * card.width,
            y: card.minY + unit.minY * card.height,
            width: unit.width * card.width,
            height: unit.height * card.height
        )
    }

    /// Every zone, flattened in display order (used for keyboard navigation).
    private var allZones: [ZoneRef] {
        layouts.indices.flatMap { layoutIndex in
            layouts[layoutIndex].zones.indices.map { ZoneRef(layoutIndex: layoutIndex, zoneIndex: $0) }
        }
    }

    /// Zone under a point expressed in this view's coordinates.
    func zone(at point: NSPoint) -> ZoneRef? {
        allZones.first { zoneHitRect($0).contains(point) }
    }

    /// Zone under a point expressed in Cocoa screen coordinates.
    func zone(atScreenPoint point: NSPoint) -> ZoneRef? {
        guard let window else { return nil }
        let local = convert(window.convertPoint(fromScreen: point), from: nil)
        return zone(at: local)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let accent = NSColor.controlAccentColor
        let zoneFill = NSColor.labelColor.withAlphaComponent(0.10)
        let zoneStroke = NSColor.labelColor.withAlphaComponent(0.30)

        for layoutIndex in layouts.indices {
            for zoneIndex in layouts[layoutIndex].zones.indices {
                let ref = ZoneRef(layoutIndex: layoutIndex, zoneIndex: zoneIndex)
                let rect = zoneHitRect(ref).insetBy(dx: zoneSpacing / 2, dy: zoneSpacing / 2)
                let path = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)

                if ref == highlighted {
                    accent.setFill()
                    path.fill()
                } else {
                    zoneFill.setFill()
                    path.fill()
                    zoneStroke.setStroke()
                    path.lineWidth = 1
                    path.stroke()
                }
            }
        }
    }

    // MARK: Mouse

    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        // .activeAlways: WinSnap is never the active app, yet hovering must work.
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseMoved(with event: NSEvent) {
        highlighted = zone(at: convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        highlighted = nil
    }

    override func mouseDown(with event: NSEvent) {
        if let ref = zone(at: convert(event.locationInWindow, from: nil)) {
            onSelect?(ref)
        }
    }

    // MARK: Keyboard (flyout opened with ⌃⌥Z)

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        let zones = allZones
        guard !zones.isEmpty else { return }
        let current = highlighted.flatMap { zones.firstIndex(of: $0) }

        switch event.keyCode {
        case 53: // Escape
            onCancel?()
        case 36, 76: // Return, keypad Enter
            if let highlighted { onSelect?(highlighted) }
        case 124, 125: // → ↓
            highlighted = zones[current.map { ($0 + 1) % zones.count } ?? 0]
        case 123, 126: // ← ↑
            highlighted = zones[current.map { ($0 - 1 + zones.count) % zones.count } ?? zones.count - 1]
        default:
            super.keyDown(with: event)
        }
    }
}
