import XCTest
@testable import SideNote

final class ScreenEdgeResolverTests: XCTestCase {
    private let primary = ScreenSnapshot(frame: CGRect(x: 0, y: 0, width: 1440, height: 900))
    /// Butts up against the primary display's right edge.
    private let rightNeighbour = ScreenSnapshot(frame: CGRect(x: 1440, y: 0, width: 1920, height: 1080))
    /// Butts up against the primary display's left edge.
    private let leftNeighbour = ScreenSnapshot(frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080))

    func testTriggerZoneHugsTheConfiguredEdge() {
        let zone = ScreenEdgeResolver.triggerZone(for: primary.frame, side: .right, triggerWidth: 6)
        XCTAssertEqual(zone.maxX, primary.frame.maxX)
        XCTAssertEqual(zone.width, 6)
        XCTAssertEqual(zone.height, primary.frame.height)

        let left = ScreenEdgeResolver.triggerZone(for: primary.frame, side: .left, triggerWidth: 6)
        XCTAssertEqual(left.minX, primary.frame.minX)
    }

    func testTriggerZoneNeverCollapsesToZeroWidth() {
        XCTAssertEqual(ScreenEdgeResolver.triggerZone(for: primary.frame, side: .left, triggerWidth: 0).width, 1)
    }

    func testSingleDisplayHasTwoExposedEdges() {
        for side in PanelSide.allCases {
            XCTAssertTrue(ScreenEdgeResolver.isEdgeExposed(at: 450, of: 0, in: [primary], side: side))
        }
    }

    func testInternalSharedEdgeIsNotEligible() {
        let screens = [primary, rightNeighbour]
        XCTAssertFalse(
            ScreenEdgeResolver.isEdgeExposed(at: 450, of: 0, in: screens, side: .right),
            "the primary's right edge continues into the neighbouring display"
        )
        XCTAssertTrue(ScreenEdgeResolver.isEdgeExposed(at: 450, of: 0, in: screens, side: .left))
        XCTAssertTrue(ScreenEdgeResolver.isEdgeExposed(at: 450, of: 1, in: screens, side: .right))
        XCTAssertFalse(ScreenEdgeResolver.isEdgeExposed(at: 450, of: 1, in: screens, side: .left))
    }

    func testVerticallyDisjointDisplaysDoNotShareAnEdge() {
        let stacked = ScreenSnapshot(frame: CGRect(x: 1440, y: 2000, width: 1920, height: 1080))
        XCTAssertTrue(
            ScreenEdgeResolver.isEdgeExposed(at: 450, of: 0, in: [primary, stacked], side: .right),
            "a display that does not overlap vertically cannot swallow the edge"
        )
    }

    func testSmallGapBetweenDisplaysStillCountsAsInternal() {
        let gapped = ScreenSnapshot(frame: CGRect(x: 1441, y: 0, width: 1920, height: 1080))
        XCTAssertFalse(ScreenEdgeResolver.isEdgeExposed(at: 450, of: 0, in: [primary, gapped], side: .right))
    }

    // MARK: - Partially shared edges

    /// A short display parked against the middle of the primary's right edge:
    /// it covers y 300..<800 and leaves the rest of that edge outer.
    private var shortNeighbour: ScreenSnapshot {
        ScreenSnapshot(frame: CGRect(x: 1440, y: 300, width: 1280, height: 500))
    }

    func testOnlyTheOverlappingSegmentOfAnEdgeIsInternal() {
        let screens = [primary, shortNeighbour]
        XCTAssertFalse(ScreenEdgeResolver.isEdgeExposed(at: 500, of: 0, in: screens, side: .right))
        XCTAssertTrue(
            ScreenEdgeResolver.isEdgeExposed(at: 100, of: 0, in: screens, side: .right),
            "below the neighbour the primary's right edge is still an outer edge"
        )
        XCTAssertTrue(
            ScreenEdgeResolver.isEdgeExposed(at: 850, of: 0, in: screens, side: .right),
            "above the neighbour the primary's right edge is still an outer edge"
        )
    }

    func testPointerTriggersOnTheExposedPartOfAPartiallySharedEdge() {
        let screens = [primary, shortNeighbour]
        let edgeX = primary.frame.maxX - 2
        XCTAssertEqual(
            ScreenEdgeResolver.triggeredScreenIndex(
                at: CGPoint(x: edgeX, y: 100), screens: screens, side: .right, triggerWidth: 6
            ),
            0
        )
        XCTAssertNil(
            ScreenEdgeResolver.triggeredScreenIndex(
                at: CGPoint(x: edgeX, y: 500), screens: screens, side: .right, triggerWidth: 6
            ),
            "the shared segment must not reveal a panel"
        )
        XCTAssertEqual(
            ScreenEdgeResolver.triggeredScreenIndex(
                at: CGPoint(x: edgeX, y: 850), screens: screens, side: .right, triggerWidth: 6
            ),
            0
        )
    }

    func testSegmentBoundariesAreHalfOpen() {
        let screens = [primary, shortNeighbour]
        XCTAssertFalse(ScreenEdgeResolver.isEdgeExposed(at: 300, of: 0, in: screens, side: .right))
        XCTAssertTrue(ScreenEdgeResolver.isEdgeExposed(at: 800, of: 0, in: screens, side: .right))
    }

    func testATallerNeighbourLeavesNoExposedSegment() {
        let tall = ScreenSnapshot(frame: CGRect(x: 1440, y: -200, width: 1280, height: 1400))
        for y in [CGFloat(1), 450, 899] {
            XCTAssertFalse(ScreenEdgeResolver.isEdgeExposed(at: y, of: 0, in: [primary, tall], side: .right))
        }
    }

    func testOffsetNeighbourExposesTheLeftEdgeOfTheSecondDisplay() {
        // Neighbour sits to the right but is pushed down, so the primary's
        // right edge is shared only above y = 600.
        let offset = ScreenSnapshot(frame: CGRect(x: 1440, y: 600, width: 1280, height: 800))
        let screens = [primary, offset]
        XCTAssertTrue(ScreenEdgeResolver.isEdgeExposed(at: 200, of: 0, in: screens, side: .right))
        XCTAssertFalse(ScreenEdgeResolver.isEdgeExposed(at: 700, of: 0, in: screens, side: .right))
        XCTAssertFalse(ScreenEdgeResolver.isEdgeExposed(at: 700, of: 1, in: screens, side: .left))
        XCTAssertTrue(
            ScreenEdgeResolver.isEdgeExposed(at: 1200, of: 1, in: screens, side: .left),
            "above the primary the neighbour's left edge is outer"
        )
    }

    func testOutOfBoundsIndexIsNeverExposed() {
        XCTAssertFalse(ScreenEdgeResolver.isEdgeExposed(at: 450, of: 7, in: [primary], side: .right))
    }

    func testPointerInExternalEdgePicksThatDisplay() {
        let screens = [primary, rightNeighbour]
        let point = CGPoint(x: rightNeighbour.frame.maxX - 2, y: 500)
        XCTAssertEqual(
            ScreenEdgeResolver.triggeredScreenIndex(at: point, screens: screens, side: .right, triggerWidth: 6),
            1
        )
    }

    func testPointerCrossingTheInternalEdgeDoesNotTrigger() {
        let screens = [primary, rightNeighbour]
        let point = CGPoint(x: primary.frame.maxX - 2, y: 500)
        XCTAssertNil(
            ScreenEdgeResolver.triggeredScreenIndex(at: point, screens: screens, side: .right, triggerWidth: 6)
        )
    }

    func testPointerAwayFromAnyEdgeDoesNotTrigger() {
        XCTAssertNil(
            ScreenEdgeResolver.triggeredScreenIndex(
                at: CGPoint(x: 700, y: 400),
                screens: [primary],
                side: .right,
                triggerWidth: 6
            )
        )
    }

    func testSideChangeMovesTheEligibleEdge() {
        let screens = [leftNeighbour, primary]
        let leftMost = CGPoint(x: leftNeighbour.frame.minX + 1, y: 400)
        XCTAssertEqual(
            ScreenEdgeResolver.triggeredScreenIndex(at: leftMost, screens: screens, side: .left, triggerWidth: 6),
            0
        )
        XCTAssertNil(
            ScreenEdgeResolver.triggeredScreenIndex(at: leftMost, screens: screens, side: .right, triggerWidth: 6)
        )
    }

    func testWiderTriggerZoneCatchesAPointerFurtherIn() {
        let point = CGPoint(x: primary.frame.maxX - 12, y: 400)
        XCTAssertNil(
            ScreenEdgeResolver.triggeredScreenIndex(at: point, screens: [primary], side: .right, triggerWidth: 6)
        )
        XCTAssertEqual(
            ScreenEdgeResolver.triggeredScreenIndex(at: point, screens: [primary], side: .right, triggerWidth: 16),
            0
        )
    }
}
