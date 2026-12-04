import Foundation
#if canImport(CoreGraphics)
import CoreGraphics // CGRect & co. on Apple platforms (Foundation provides them on Linux)
#endif

/// Pure geometry helpers shared by every feature.
///
/// Coordinate conventions used across WinSnap:
///   • "AX space": global coordinates used by the Accessibility API and Core Graphics.
///     Origin at the top-left of the primary display, y grows downward.
///   • "Cocoa space": global coordinates used by AppKit (NSScreen, NSWindow, NSEvent).
///     Origin at the bottom-left of the primary display, y grows upward.
/// Window frames are always stored in AX space; we only convert to Cocoa space
/// when positioning our own overlay windows.
public enum SnapGeometry {

    // MARK: Unit space → real frames

    /// Converts a zone expressed in unit space into a real frame inside `area`.
    ///
    /// Edges are rounded to whole points *before* computing the size, so two
    /// adjacent zones always share the exact same edge (no 1 px gaps or overlaps).
    ///
    /// - Parameters:
    ///   - unit: zone in unit space (0...1, top-left origin).
    ///   - area: usable area of the screen (AX space).
    ///   - gap: optional spacing between windows and around the screen border.
    ///          Inner edges get half of it on each side so the visual gap stays uniform.
    public static func frame(for unit: CGRect, in area: CGRect, gap: CGFloat = 0) -> CGRect {
        let x0 = (area.minX + unit.minX * area.width).rounded()
        let x1 = (area.minX + unit.maxX * area.width).rounded()
        let y0 = (area.minY + unit.minY * area.height).rounded()
        let y1 = (area.minY + unit.maxY * area.height).rounded()

        guard gap > 0 else {
            return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
        }

        // Outer edges (touching the screen border) get a full gap, inner edges half.
        let epsilon: CGFloat = 0.0001
        let half = gap / 2
        let left = unit.minX <= epsilon ? gap : half
        let right = unit.maxX >= 1 - epsilon ? gap : half
        let top = unit.minY <= epsilon ? gap : half
        let bottom = unit.maxY >= 1 - epsilon ? gap : half

        return CGRect(
            x: x0 + left,
            y: y0 + top,
            width: max(0, x1 - x0 - left - right),
            height: max(0, y1 - y0 - top - bottom)
        )
    }

    // MARK: Comparisons

    /// `true` when both rectangles match within `tolerance` points on every edge.
    /// Apps often round window sizes (terminals snap to the character grid, some
    /// apps enforce minimum sizes), so exact comparisons are not reliable.
    public static func approximatelyEqual(_ a: CGRect, _ b: CGRect, tolerance: CGFloat) -> Bool {
        abs(a.minX - b.minX) <= tolerance &&
            abs(a.minY - b.minY) <= tolerance &&
            abs(a.width - b.width) <= tolerance &&
            abs(a.height - b.height) <= tolerance
    }

    /// Shortest distance from `point` to `rect` (0 when the point is inside).
    public static func distance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return (dx * dx + dy * dy).squareRoot()
    }

    // MARK: Coordinate space conversion

    /// Converts a rectangle between AX space and Cocoa space.
    /// The operation is its own inverse, so the same function is used both ways.
    /// - Parameter primaryScreenHeight: height of the primary display (the one with the menu bar).
    public static func flipped(_ rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryScreenHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Converts a point between AX space and Cocoa space (its own inverse).
    public static func flipped(_ point: CGPoint, primaryScreenHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: primaryScreenHeight - point.y)
    }

    // MARK: Restoring windows

    /// Makes `rect` fit inside `area`: shrinks it if it is too big, then slides it
    /// back inside. Used when restoring a window to its pre-snap size, which may
    /// have been recorded on another (bigger) display.
    public static func clamp(_ rect: CGRect, into area: CGRect) -> CGRect {
        let width = min(rect.width, area.width)
        let height = min(rect.height, area.height)
        let x = min(max(rect.minX, area.minX), area.maxX - width)
        let y = min(max(rect.minY, area.minY), area.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    /// A rectangle of the given size centered in `area` (clamped to fit).
    public static func centered(size: CGSize, in area: CGRect) -> CGRect {
        let rect = CGRect(
            x: (area.midX - size.width / 2).rounded(),
            y: (area.midY - size.height / 2).rounded(),
            width: size.width,
            height: size.height
        )
        return clamp(rect, into: area)
    }

    /// Where to put a window that is being "un-snapped" while dragged, so that it
    /// gets back its original size while staying under the cursor — the cursor keeps
    /// the same relative horizontal position on the title bar, like on Windows.
    ///
    /// - Parameters:
    ///   - snappedFrame: current (snapped) frame of the window.
    ///   - restoreSize: size the window had before it was snapped.
    ///   - cursor: current mouse position (AX space).
    public static func unsnapFrame(snappedFrame: CGRect, restoreSize: CGSize, cursor: CGPoint) -> CGRect {
        let ratio = snappedFrame.width > 0 ? (cursor.x - snappedFrame.minX) / snappedFrame.width : 0.5
        let clampedRatio = min(max(ratio, 0), 1)
        let x = (cursor.x - clampedRatio * restoreSize.width).rounded()
        return CGRect(x: x, y: snappedFrame.minY, width: restoreSize.width, height: restoreSize.height)
    }
}
