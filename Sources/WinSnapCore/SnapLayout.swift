import Foundation
#if canImport(CoreGraphics)
import CoreGraphics // CGRect & co. on Apple platforms (Foundation provides them on Linux)
#endif

// MARK: - Unit space
//
// Every zone in WinSnap is described in "unit space": a rectangle whose x, y,
// width and height are fractions (0...1) of a screen's usable area.
// The origin is the TOP-LEFT corner and y grows downward, exactly like the
// macOS Accessibility API (and like Windows). Turning a unit rect into real
// pixels is the job of `SnapGeometry.frame(for:in:gap:)`.

/// A named arrangement of zones — one tile of the Windows 11 "Snap Layouts" flyout.
public struct SnapLayout: Hashable, Identifiable {
    /// Stable identifier (useful for persistence or debugging).
    public let id: String
    /// Human readable name, used for accessibility labels.
    public let name: String
    /// The zones of the layout, in unit space, ordered the way Windows fills them
    /// (left to right, then top to bottom).
    public let zones: [CGRect]

    public init(id: String, name: String, zones: [CGRect]) {
        self.id = id
        self.name = name
        self.zones = zones
    }

    // CGRect is not Hashable, so hashing relies on the (unique) identifier.
    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

// MARK: - Built-in layouts (same set as Windows 11)

extension SnapLayout {
    /// 50 % | 50 %
    public static let halves = SnapLayout(id: "halves", name: "Halves", zones: [
        CGRect(x: 0.0, y: 0.0, width: 0.5, height: 1.0),
        CGRect(x: 0.5, y: 0.0, width: 0.5, height: 1.0),
    ])

    /// 66 % | 33 %
    public static let twoThirdsOneThird = SnapLayout(id: "two-thirds", name: "Two-thirds and one-third", zones: [
        CGRect(x: 0.0, y: 0.0, width: 2.0 / 3.0, height: 1.0),
        CGRect(x: 2.0 / 3.0, y: 0.0, width: 1.0 / 3.0, height: 1.0),
    ])

    /// 33 % | 33 % | 33 %
    public static let thirds = SnapLayout(id: "thirds", name: "Thirds", zones: [
        CGRect(x: 0.0, y: 0.0, width: 1.0 / 3.0, height: 1.0),
        CGRect(x: 1.0 / 3.0, y: 0.0, width: 1.0 / 3.0, height: 1.0),
        CGRect(x: 2.0 / 3.0, y: 0.0, width: 1.0 / 3.0, height: 1.0),
    ])

    /// 50 % on the left, two stacked quarters on the right.
    public static let halfAndQuarters = SnapLayout(id: "half-quarters", name: "Half and two quarters", zones: [
        CGRect(x: 0.0, y: 0.0, width: 0.5, height: 1.0),
        CGRect(x: 0.5, y: 0.0, width: 0.5, height: 0.5),
        CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5),
    ])

    /// Four quarters. Zone order: top-left, top-right, bottom-left, bottom-right.
    public static let quarters = SnapLayout(id: "quarters", name: "Quarters", zones: [
        CGRect(x: 0.0, y: 0.0, width: 0.5, height: 0.5),
        CGRect(x: 0.5, y: 0.0, width: 0.5, height: 0.5),
        CGRect(x: 0.0, y: 0.5, width: 0.5, height: 0.5),
        CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5),
    ])

    /// 25 % | 50 % | 25 % — only offered on ultra-wide displays (as on Windows).
    public static let quarterHalfQuarter = SnapLayout(id: "quarter-half-quarter", name: "Quarter, half, quarter", zones: [
        CGRect(x: 0.0, y: 0.0, width: 0.25, height: 1.0),
        CGRect(x: 0.25, y: 0.0, width: 0.5, height: 1.0),
        CGRect(x: 0.75, y: 0.0, width: 0.25, height: 1.0),
    ])

    /// Width (in points) from which the "thirds" layout becomes available.
    /// Windows only offers thirds on screens that are at least 1920 px wide.
    public static let thirdsMinimumWidth: CGFloat = 1920

    /// Aspect ratio (width / height) from which the 25/50/25 layout is offered.
    public static let ultraWideMinimumAspectRatio: CGFloat = 2.0

    /// The layouts to show for a display whose usable area has the given size,
    /// in the same order as the Windows 11 flyout.
    public static func available(for areaSize: CGSize) -> [SnapLayout] {
        var layouts: [SnapLayout] = [.halves, .twoThirdsOneThird]
        if areaSize.width >= thirdsMinimumWidth {
            layouts.append(.thirds)
        }
        layouts.append(contentsOf: [.halfAndQuarters, .quarters])
        if areaSize.height > 0, areaSize.width / areaSize.height >= ultraWideMinimumAspectRatio {
            layouts.append(.quarterHalfQuarter)
        }
        return layouts
    }

    /// Index of the first zone not contained in `filled`, or `nil` when the layout is complete.
    /// Snap Assist uses it to decide which zone to offer next.
    public func nextEmptyZone(filled: Set<Int>) -> Int? {
        zones.indices.first { !filled.contains($0) }
    }
}

/// A specific zone of a specific layout ("the right half of the 50/50 layout").
public struct LayoutSlot: Hashable {
    public let layout: SnapLayout
    public let zoneIndex: Int

    public init(layout: SnapLayout, zoneIndex: Int) {
        precondition(layout.zones.indices.contains(zoneIndex), "Zone index out of range")
        self.layout = layout
        self.zoneIndex = zoneIndex
    }

    /// The zone rectangle in unit space.
    public var unitRect: CGRect { layout.zones[zoneIndex] }
}
