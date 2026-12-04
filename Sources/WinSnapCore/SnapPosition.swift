import Foundation
#if canImport(CoreGraphics)
import CoreGraphics // CGRect & co. on Apple platforms (Foundation provides them on Linux)
#endif

/// The "classic" snap positions reachable by dragging a window to a screen edge
/// or with the keyboard shortcuts (Windows: Win + arrows).
public enum SnapPosition: String, CaseIterable {
    case maximized
    case leftHalf
    case rightHalf
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight

    /// The layout zone this position corresponds to. Snap Assist uses it to know
    /// which zones are still empty (e.g. after a left-half snap, the right half).
    /// `nil` for `.maximized`, which never triggers Snap Assist.
    public var layoutSlot: LayoutSlot? {
        switch self {
        case .maximized: return nil
        case .leftHalf: return LayoutSlot(layout: .halves, zoneIndex: 0)
        case .rightHalf: return LayoutSlot(layout: .halves, zoneIndex: 1)
        case .topLeft: return LayoutSlot(layout: .quarters, zoneIndex: 0)
        case .topRight: return LayoutSlot(layout: .quarters, zoneIndex: 1)
        case .bottomLeft: return LayoutSlot(layout: .quarters, zoneIndex: 2)
        case .bottomRight: return LayoutSlot(layout: .quarters, zoneIndex: 3)
        }
    }

    /// The position in unit space.
    public var unitRect: CGRect {
        layoutSlot?.unitRect ?? CGRect(x: 0, y: 0, width: 1, height: 1)
    }

    /// Default tolerance (points) used to recognise a snapped window.
    public static let defaultTolerance: CGFloat = 20

    /// Detects whether `frame` currently occupies one of the snap positions of
    /// `workArea`. Returns `nil` for a free-floating window.
    ///
    /// The keyboard shortcuts rely on this to emulate Windows' behaviour
    /// (e.g. Win+Up on a left-half window turns it into a top-left quarter).
    public static func classify(
        frame: CGRect,
        workArea: CGRect,
        gap: CGFloat = 0,
        tolerance: CGFloat = defaultTolerance
    ) -> SnapPosition? {
        allCases.first { position in
            let expected = SnapGeometry.frame(for: position.unitRect, in: workArea, gap: gap)
            return SnapGeometry.approximatelyEqual(frame, expected, tolerance: tolerance)
        }
    }
}

// MARK: - Dragging to screen edges

/// Decides which snap position (if any) corresponds to the cursor while a window
/// is being dragged — the "Aero Snap" behaviour of Windows:
///   • left / right edge  → half of the screen
///   • top edge           → maximize
///   • any corner         → quarter of the screen
public struct EdgeSnapResolver {
    /// How close (points) the cursor must be to an edge to trigger a snap.
    public var edgeThreshold: CGFloat
    /// Size of the corner hot zones, as a fraction of the screen's smaller dimension.
    public var cornerFraction: CGFloat
    /// Minimum size (points) of a corner hot zone, for small screens.
    public var minimumCornerSize: CGFloat

    public init(edgeThreshold: CGFloat = 5, cornerFraction: CGFloat = 0.15, minimumCornerSize: CGFloat = 60) {
        self.edgeThreshold = edgeThreshold
        self.cornerFraction = cornerFraction
        self.minimumCornerSize = minimumCornerSize
    }

    /// - Parameters:
    ///   - cursor: mouse location (AX space).
    ///   - screenFrame: FULL frame of the display under the cursor (AX space), menu bar
    ///     and Dock included, since the cursor can reach those pixels.
    public func position(for cursor: CGPoint, screenFrame f: CGRect) -> SnapPosition? {
        // The last reachable pixel is maxX - 1 (resp. maxY - 1).
        let nearLeft = cursor.x <= f.minX + edgeThreshold
        let nearRight = cursor.x >= f.maxX - 1 - edgeThreshold
        let nearTop = cursor.y <= f.minY + edgeThreshold
        let nearBottom = cursor.y >= f.maxY - 1 - edgeThreshold

        let corner = max(minimumCornerSize, min(f.width, f.height) * cornerFraction)
        let inTopBand = cursor.y <= f.minY + corner
        let inBottomBand = cursor.y >= f.maxY - corner
        let inLeftBand = cursor.x <= f.minX + corner
        let inRightBand = cursor.x >= f.maxX - corner

        if nearLeft {
            if inTopBand { return .topLeft }
            if inBottomBand { return .bottomLeft }
            return .leftHalf
        }
        if nearRight {
            if inTopBand { return .topRight }
            if inBottomBand { return .bottomRight }
            return .rightHalf
        }
        if nearTop {
            if inLeftBand { return .topLeft }
            if inRightBand { return .topRight }
            return .maximized
        }
        if nearBottom {
            // The bottom edge only reacts in its corners (Windows does the same).
            if inLeftBand { return .bottomLeft }
            if inRightBand { return .bottomRight }
        }
        return nil
    }
}

// MARK: - Keyboard shortcuts

/// Arrow direction of a keyboard snap shortcut.
public enum SnapDirection: String, CaseIterable {
    case left, right, up, down
}

/// What a keyboard shortcut should do to the focused window.
public enum KeyboardSnapAction: Equatable {
    /// Snap to `position` on the current display (offset 0), the display on the
    /// left (offset -1) or the display on the right (offset +1).
    case snap(SnapPosition, displayOffset: Int)
    /// Give the window back the frame it had before being snapped.
    case restore
    /// Minimize the window to the Dock.
    case minimize
    /// Nothing to do.
    case none
}

/// Reproduces the Windows 11 Win+Arrow state machine.
///
/// Win+Left / Win+Right
///   floating or maximized → half on that side
///   half on that side     → opposite half of the neighbouring display
///                           (or of the same display when there is none)
///   opposite half         → restore
///   quarters              → move horizontally (and across displays at the edge)
/// Win+Up
///   floating → maximize · half → top quarter · bottom quarter → half · top quarter → maximize
/// Win+Down
///   maximized → restore · half → bottom quarter · top quarter → half
///   bottom quarter or floating → minimize
public enum KeyboardSnapLogic {
    public static func action(
        for direction: SnapDirection,
        current: SnapPosition?,
        hasDisplayOnLeft: Bool,
        hasDisplayOnRight: Bool
    ) -> KeyboardSnapAction {
        switch direction {
        case .left:
            switch current {
            case nil, .maximized?: return .snap(.leftHalf, displayOffset: 0)
            case .leftHalf?: return .snap(.rightHalf, displayOffset: hasDisplayOnLeft ? -1 : 0)
            case .rightHalf?: return .restore
            case .topRight?: return .snap(.topLeft, displayOffset: 0)
            case .bottomRight?: return .snap(.bottomLeft, displayOffset: 0)
            case .topLeft?: return hasDisplayOnLeft ? .snap(.topRight, displayOffset: -1) : .none
            case .bottomLeft?: return hasDisplayOnLeft ? .snap(.bottomRight, displayOffset: -1) : .none
            }

        case .right:
            switch current {
            case nil, .maximized?: return .snap(.rightHalf, displayOffset: 0)
            case .rightHalf?: return .snap(.leftHalf, displayOffset: hasDisplayOnRight ? 1 : 0)
            case .leftHalf?: return .restore
            case .topLeft?: return .snap(.topRight, displayOffset: 0)
            case .bottomLeft?: return .snap(.bottomRight, displayOffset: 0)
            case .topRight?: return hasDisplayOnRight ? .snap(.topLeft, displayOffset: 1) : .none
            case .bottomRight?: return hasDisplayOnRight ? .snap(.bottomLeft, displayOffset: 1) : .none
            }

        case .up:
            switch current {
            case nil: return .snap(.maximized, displayOffset: 0)
            case .maximized?: return .none
            case .leftHalf?: return .snap(.topLeft, displayOffset: 0)
            case .rightHalf?: return .snap(.topRight, displayOffset: 0)
            case .bottomLeft?: return .snap(.leftHalf, displayOffset: 0)
            case .bottomRight?: return .snap(.rightHalf, displayOffset: 0)
            case .topLeft?, .topRight?: return .snap(.maximized, displayOffset: 0)
            }

        case .down:
            switch current {
            case .maximized?: return .restore
            case .leftHalf?: return .snap(.bottomLeft, displayOffset: 0)
            case .rightHalf?: return .snap(.bottomRight, displayOffset: 0)
            case .topLeft?: return .snap(.leftHalf, displayOffset: 0)
            case .topRight?: return .snap(.rightHalf, displayOffset: 0)
            case nil, .bottomLeft?, .bottomRight?: return .minimize
            }
        }
    }
}
