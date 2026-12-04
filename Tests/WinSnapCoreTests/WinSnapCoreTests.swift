import XCTest
@testable import WinSnapCore

/// A 1440 × 875 work area offset by the menu bar (typical MacBook Air in AX space).
private let workArea = CGRect(x: 0, y: 25, width: 1440, height: 875)
private let screenFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)

final class SnapGeometryTests: XCTestCase {

    func testHalvesShareTheirCommonEdge() {
        let left = SnapGeometry.frame(for: SnapLayout.halves.zones[0], in: workArea)
        let right = SnapGeometry.frame(for: SnapLayout.halves.zones[1], in: workArea)
        XCTAssertEqual(left, CGRect(x: 0, y: 25, width: 720, height: 875))
        XCTAssertEqual(left.maxX, right.minX)
        XCTAssertEqual(right.maxX, workArea.maxX)
    }

    func testThirdsHaveNoGapOrOverlapDespiteRounding() {
        let area = CGRect(x: 0, y: 0, width: 1000, height: 500)
        let frames = SnapLayout.thirds.zones.map { SnapGeometry.frame(for: $0, in: area) }
        XCTAssertEqual(frames[0].minX, 0)
        XCTAssertEqual(frames[0].maxX, frames[1].minX)
        XCTAssertEqual(frames[1].maxX, frames[2].minX)
        XCTAssertEqual(frames[2].maxX, 1000)
    }

    func testGapIsUniform() {
        let area = CGRect(x: 0, y: 0, width: 1000, height: 500)
        let left = SnapGeometry.frame(for: SnapLayout.halves.zones[0], in: area, gap: 10)
        let right = SnapGeometry.frame(for: SnapLayout.halves.zones[1], in: area, gap: 10)
        XCTAssertEqual(left, CGRect(x: 10, y: 10, width: 485, height: 480))
        XCTAssertEqual(right.minX - left.maxX, 10)
        XCTAssertEqual(area.maxX - right.maxX, 10)
    }

    func testFlipIsItsOwnInverse() {
        let rect = CGRect(x: 10, y: 20, width: 300, height: 200)
        let flipped = SnapGeometry.flipped(rect, primaryScreenHeight: 900)
        XCTAssertEqual(flipped, CGRect(x: 10, y: 680, width: 300, height: 200))
        XCTAssertEqual(SnapGeometry.flipped(flipped, primaryScreenHeight: 900), rect)
        XCTAssertEqual(SnapGeometry.flipped(CGPoint(x: 5, y: 0), primaryScreenHeight: 900), CGPoint(x: 5, y: 900))
    }

    func testClampShrinksAndSlidesInside() {
        let area = CGRect(x: 0, y: 0, width: 800, height: 600)
        XCTAssertEqual(SnapGeometry.clamp(CGRect(x: 700, y: -50, width: 300, height: 200), into: area),
                       CGRect(x: 500, y: 0, width: 300, height: 200))
        XCTAssertEqual(SnapGeometry.clamp(CGRect(x: 0, y: 0, width: 2000, height: 2000), into: area), area)
    }

    func testUnsnapKeepsCursorRatio() {
        let snapped = CGRect(x: 0, y: 25, width: 720, height: 875)
        let cursor = CGPoint(x: 360, y: 35) // middle of the title bar
        let frame = SnapGeometry.unsnapFrame(snappedFrame: snapped, restoreSize: CGSize(width: 400, height: 300), cursor: cursor)
        XCTAssertEqual(frame, CGRect(x: 160, y: 25, width: 400, height: 300))
    }

    func testDistance() {
        let rect = CGRect(x: 0, y: 0, width: 10, height: 10)
        XCTAssertEqual(SnapGeometry.distance(from: CGPoint(x: 5, y: 5), to: rect), 0)
        XCTAssertEqual(SnapGeometry.distance(from: CGPoint(x: 13, y: 14), to: rect), 5)
    }
}

final class SnapLayoutTests: XCTestCase {

    func testLaptopLayouts() {
        let ids = SnapLayout.available(for: CGSize(width: 1440, height: 875)).map(\.id)
        XCTAssertEqual(ids, ["halves", "two-thirds", "half-quarters", "quarters"])
    }

    func testLargeDisplayGetsThirds() {
        let ids = SnapLayout.available(for: CGSize(width: 2560, height: 1415)).map(\.id)
        XCTAssertEqual(ids, ["halves", "two-thirds", "thirds", "half-quarters", "quarters"])
    }

    func testUltraWideGetsQuarterHalfQuarter() {
        let ids = SnapLayout.available(for: CGSize(width: 3440, height: 1415)).map(\.id)
        XCTAssertEqual(ids.last, "quarter-half-quarter")
    }

    func testEveryLayoutCoversTheWholeArea() {
        for layout in [SnapLayout.halves, .twoThirdsOneThird, .thirds, .halfAndQuarters, .quarters, .quarterHalfQuarter] {
            let area = layout.zones.reduce(0) { $0 + $1.width * $1.height }
            XCTAssertEqual(area, 1, accuracy: 0.0001, layout.id)
        }
    }

    func testNextEmptyZone() {
        XCTAssertEqual(SnapLayout.quarters.nextEmptyZone(filled: [0]), 1)
        XCTAssertEqual(SnapLayout.quarters.nextEmptyZone(filled: [0, 1, 3]), 2)
        XCTAssertNil(SnapLayout.halves.nextEmptyZone(filled: [0, 1]))
    }
}

final class SnapPositionTests: XCTestCase {

    func testClassifyRecognisesEveryPosition() {
        for position in SnapPosition.allCases {
            let frame = SnapGeometry.frame(for: position.unitRect, in: workArea, gap: 8)
            XCTAssertEqual(SnapPosition.classify(frame: frame, workArea: workArea, gap: 8), position)
        }
    }

    func testClassifyToleratesSmallDifferences() {
        // A terminal that could not fill the last few points of the half.
        let frame = CGRect(x: 0, y: 25, width: 712, height: 868)
        XCTAssertEqual(SnapPosition.classify(frame: frame, workArea: workArea), .leftHalf)
    }

    func testFloatingWindowIsNotClassified() {
        XCTAssertNil(SnapPosition.classify(frame: CGRect(x: 200, y: 200, width: 600, height: 400), workArea: workArea))
    }
}

final class EdgeSnapResolverTests: XCTestCase {
    private let resolver = EdgeSnapResolver()

    func testEdges() {
        XCTAssertEqual(resolver.position(for: CGPoint(x: 0, y: 450), screenFrame: screenFrame), .leftHalf)
        XCTAssertEqual(resolver.position(for: CGPoint(x: 1439, y: 450), screenFrame: screenFrame), .rightHalf)
        XCTAssertEqual(resolver.position(for: CGPoint(x: 720, y: 0), screenFrame: screenFrame), .maximized)
        XCTAssertNil(resolver.position(for: CGPoint(x: 720, y: 899), screenFrame: screenFrame))
        XCTAssertNil(resolver.position(for: CGPoint(x: 720, y: 450), screenFrame: screenFrame))
    }

    func testCorners() {
        XCTAssertEqual(resolver.position(for: CGPoint(x: 0, y: 10), screenFrame: screenFrame), .topLeft)
        XCTAssertEqual(resolver.position(for: CGPoint(x: 30, y: 0), screenFrame: screenFrame), .topLeft)
        XCTAssertEqual(resolver.position(for: CGPoint(x: 1439, y: 5), screenFrame: screenFrame), .topRight)
        XCTAssertEqual(resolver.position(for: CGPoint(x: 0, y: 890), screenFrame: screenFrame), .bottomLeft)
        XCTAssertEqual(resolver.position(for: CGPoint(x: 1420, y: 899), screenFrame: screenFrame), .bottomRight)
    }

    func testSecondaryDisplayWithOffset() {
        let external = CGRect(x: 1440, y: -200, width: 1920, height: 1080)
        XCTAssertEqual(resolver.position(for: CGPoint(x: 1440, y: 300), screenFrame: external), .leftHalf)
        XCTAssertEqual(resolver.position(for: CGPoint(x: 2400, y: -200), screenFrame: external), .maximized)
    }
}

final class KeyboardSnapLogicTests: XCTestCase {

    private func action(_ d: SnapDirection, _ p: SnapPosition?, left: Bool = false, right: Bool = false) -> KeyboardSnapAction {
        KeyboardSnapLogic.action(for: d, current: p, hasDisplayOnLeft: left, hasDisplayOnRight: right)
    }

    func testLeftCycleOnSingleDisplay() {
        XCTAssertEqual(action(.left, nil), .snap(.leftHalf, displayOffset: 0))
        XCTAssertEqual(action(.left, .leftHalf), .snap(.rightHalf, displayOffset: 0))
        XCTAssertEqual(action(.left, .rightHalf), .restore)
    }

    func testLeftMovesAcrossDisplays() {
        XCTAssertEqual(action(.left, .leftHalf, left: true), .snap(.rightHalf, displayOffset: -1))
        XCTAssertEqual(action(.right, .rightHalf, right: true), .snap(.leftHalf, displayOffset: 1))
        XCTAssertEqual(action(.left, .topLeft, left: true), .snap(.topRight, displayOffset: -1))
        XCTAssertEqual(action(.left, .topLeft), KeyboardSnapAction.none)
    }

    func testUpAndDown() {
        XCTAssertEqual(action(.up, nil), .snap(.maximized, displayOffset: 0))
        XCTAssertEqual(action(.up, .leftHalf), .snap(.topLeft, displayOffset: 0))
        XCTAssertEqual(action(.up, .topRight), .snap(.maximized, displayOffset: 0))
        XCTAssertEqual(action(.down, .maximized), .restore)
        XCTAssertEqual(action(.down, .rightHalf), .snap(.bottomRight, displayOffset: 0))
        XCTAssertEqual(action(.down, .topLeft), .snap(.leftHalf, displayOffset: 0))
        XCTAssertEqual(action(.down, nil), .minimize)
    }
}
