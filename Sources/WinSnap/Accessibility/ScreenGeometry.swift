import AppKit
import WinSnapCore

/// Bridges AppKit's screens (Cocoa space, bottom-left origin) with the AX space
/// (top-left origin) used for every window frame in WinSnap.
/// See `SnapGeometry` for a description of both coordinate spaces.
enum ScreenGeometry {

    /// Height of the primary display (the one holding the menu bar, always
    /// `NSScreen.screens[0]`). It is the pivot between the two coordinate spaces.
    static var primaryScreenHeight: CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }

    static func axRect(fromCocoa rect: NSRect) -> CGRect {
        SnapGeometry.flipped(rect, primaryScreenHeight: primaryScreenHeight)
    }

    static func cocoaRect(fromAX rect: CGRect) -> NSRect {
        SnapGeometry.flipped(rect, primaryScreenHeight: primaryScreenHeight)
    }

    static func axPoint(fromCocoa point: NSPoint) -> CGPoint {
        SnapGeometry.flipped(point, primaryScreenHeight: primaryScreenHeight)
    }

    static func cocoaPoint(fromAX point: CGPoint) -> NSPoint {
        SnapGeometry.flipped(point, primaryScreenHeight: primaryScreenHeight)
    }

    /// Current mouse location in AX space.
    static var mouseLocation: CGPoint {
        axPoint(fromCocoa: NSEvent.mouseLocation)
    }

    /// The display containing `point` (AX space), or the closest one.
    static func screen(containing point: CGPoint) -> NSScreen? {
        let screens = NSScreen.screens
        if let screen = screens.first(where: { $0.axFrame.contains(point) }) {
            return screen
        }
        // The cursor can sit exactly on the outer max edge, which `contains` excludes.
        return screens.min {
            SnapGeometry.distance(from: point, to: $0.axFrame) < SnapGeometry.distance(from: point, to: $1.axFrame)
        }
    }

    /// The display showing the largest part of `frame` (AX space).
    static func screen(for frame: CGRect) -> NSScreen? {
        let best = NSScreen.screens.max { lhs, rhs in
            area(lhs.axFrame.intersection(frame)) < area(rhs.axFrame.intersection(frame))
        }
        if let best, area(best.axFrame.intersection(frame)) > 0 {
            return best
        }
        return screen(containing: CGPoint(x: frame.midX, y: frame.midY))
    }

    /// The nearest display on the left (`direction < 0`) or right (`direction > 0`).
    static func neighbor(of screen: NSScreen, direction: Int) -> NSScreen? {
        let reference = screen.frame.midX
        let candidates = NSScreen.screens.filter { other in
            other != screen && (direction < 0 ? other.frame.midX < reference : other.frame.midX > reference)
        }
        return candidates.min { abs($0.frame.midX - reference) < abs($1.frame.midX - reference) }
    }

    private static func area(_ rect: CGRect) -> CGFloat {
        rect.isNull ? 0 : rect.width * rect.height
    }
}

extension NSScreen {
    /// Full frame of the display in AX space (menu bar and Dock included).
    var axFrame: CGRect { ScreenGeometry.axRect(fromCocoa: frame) }

    /// Usable area in AX space (menu bar and Dock excluded) — what "maximize" fills.
    var axWorkArea: CGRect { ScreenGeometry.axRect(fromCocoa: visibleFrame) }
}
