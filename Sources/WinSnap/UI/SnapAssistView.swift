import AppKit

/// One window offered by Snap Assist.
struct SnapAssistItem {
    let window: AXWindow
    let title: String
    let appName: String
    let icon: NSImage?
}

/// Grid of window tiles (app icon + title) shown by Snap Assist in an empty zone.
///
/// Windows 11 shows live thumbnails; capturing other windows would require the
/// Screen Recording permission, so WinSnap shows the app icon and window title
/// instead — lighter, and no extra permission.
final class SnapAssistTilesView: NSView {

    var items: [SnapAssistItem] = [] {
        didSet {
            highlightedIndex = items.isEmpty ? nil : 0
            relayout()
        }
    }

    var onSelect: ((SnapAssistItem) -> Void)?
    var onCancel: (() -> Void)?

    private var highlightedIndex: Int? {
        didSet { if oldValue != highlightedIndex { needsDisplay = true } }
    }

    // Tile metrics.
    private let tileSize = NSSize(width: 150, height: 118)
    private let spacing: CGFloat = 12
    private let padding: CGFloat = 16
    private let iconSize: CGFloat = 52

    /// Number of columns that fit in `availableWidth`.
    private var columns = 1
    /// Width the grid can use (the scroll view's width).
    var availableWidth: CGFloat = 400 { didSet { relayout() } }
    /// Minimum height (the scroll view's height), so a short grid is vertically centered.
    var minimumHeight: CGFloat = 300 { didSet { relayout() } }

    override var isFlipped: Bool { true }

    // MARK: Layout

    private func relayout() {
        columns = max(1, Int((availableWidth - padding * 2 + spacing) / (tileSize.width + spacing)))
        let rows = Int(ceil(Double(items.count) / Double(columns)))
        let gridHeight = padding * 2 + CGFloat(rows) * tileSize.height + CGFloat(max(rows - 1, 0)) * spacing
        setFrameSize(NSSize(width: availableWidth, height: max(gridHeight, minimumHeight)))
        needsDisplay = true
    }

    private func tileRect(_ index: Int) -> NSRect {
        let usedColumns = min(columns, items.count)
        let gridWidth = CGFloat(usedColumns) * tileSize.width + CGFloat(max(usedColumns - 1, 0)) * spacing
        let rows = Int(ceil(Double(items.count) / Double(columns)))
        let gridHeight = CGFloat(rows) * tileSize.height + CGFloat(max(rows - 1, 0)) * spacing

        // Center the grid in the view.
        let originX = max(padding, (bounds.width - gridWidth) / 2)
        let originY = max(padding, (bounds.height - gridHeight) / 2)
        let column = index % columns
        let row = index / columns
        return NSRect(
            x: originX + CGFloat(column) * (tileSize.width + spacing),
            y: originY + CGFloat(row) * (tileSize.height + spacing),
            width: tileSize.width,
            height: tileSize.height
        )
    }

    private func index(at point: NSPoint) -> Int? {
        items.indices.first { tileRect($0).contains(point) }
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: centeredParagraph(lineBreak: .byTruncatingTail),
        ]
        let appAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: centeredParagraph(lineBreak: .byTruncatingTail),
        ]

        for (index, item) in items.enumerated() {
            let rect = tileRect(index)
            guard rect.intersects(dirtyRect) else { continue }

            // Tile background.
            let tile = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
            if index == highlightedIndex {
                NSColor.controlAccentColor.withAlphaComponent(0.35).setFill()
                tile.fill()
                NSColor.controlAccentColor.setStroke()
                tile.lineWidth = 2
                tile.stroke()
            } else {
                NSColor.labelColor.withAlphaComponent(0.06).setFill()
                tile.fill()
            }

            // App icon.
            let iconRect = NSRect(x: rect.midX - iconSize / 2, y: rect.minY + 12, width: iconSize, height: iconSize)
            item.icon?.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)

            // Window title (up to two lines) and app name.
            let titleRect = NSRect(x: rect.minX + 8, y: iconRect.maxY + 6, width: rect.width - 16, height: 30)
            (item.title as NSString).draw(with: titleRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                          attributes: titleAttributes)
            let appRect = NSRect(x: rect.minX + 8, y: titleRect.maxY, width: rect.width - 16, height: 14)
            (item.appName as NSString).draw(with: appRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                            attributes: appAttributes)
        }
    }

    private func centeredParagraph(lineBreak: NSLineBreakMode) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = lineBreak
        return style
    }

    // MARK: Mouse

    private var trackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseMoved(with event: NSEvent) {
        if let index = index(at: convert(event.locationInWindow, from: nil)) {
            highlightedIndex = index
        }
    }

    override func mouseDown(with event: NSEvent) {
        if let index = index(at: convert(event.locationInWindow, from: nil)) {
            onSelect?(items[index])
        } else {
            onCancel?() // click on the empty background dismisses, like Windows
        }
    }

    // MARK: Keyboard

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        guard !items.isEmpty else { return }
        let current = highlightedIndex ?? 0
        let last = items.count - 1

        switch event.keyCode {
        case 53: onCancel?()                                         // Escape
        case 36, 76, 49: onSelect?(items[current])                   // Return, Enter, Space
        case 123: highlightedIndex = max(current - 1, 0)              // ←
        case 124: highlightedIndex = min(current + 1, last)           // →
        case 126: highlightedIndex = max(current - columns, 0)        // ↑
        case 125: highlightedIndex = min(current + columns, last)     // ↓
        default: super.keyDown(with: event)
        }
        if let highlightedIndex { scrollToVisible(tileRect(highlightedIndex).insetBy(dx: 0, dy: -padding)) }
    }
}
