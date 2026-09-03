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

    func testSingleDisplayHasTwoExternalEdges() {
        for side in PanelSide.allCases {
            XCTAssertTrue(ScreenEdgeResolver.isExternalEdge(of: 0, in: [primary], side: side))
        }
    }

    func testInternalSharedEdgeIsNotEligible() {
        let screens = [primary, rightNeighbour]
        XCTAssertFalse(
            ScreenEdgeResolver.isExternalEdge(of: 0, in: screens, side: .right),
            "the primary's right edge continues into the neighbouring display"
        )
        XCTAssertTrue(ScreenEdgeResolver.isExternalEdge(of: 0, in: screens, side: .left))
        XCTAssertTrue(ScreenEdgeResolver.isExternalEdge(of: 1, in: screens, side: .right))
        XCTAssertFalse(ScreenEdgeResolver.isExternalEdge(of: 1, in: screens, side: .left))
    }

    func testVerticallyDisjointDisplaysDoNotShareAnEdge() {
        let stacked = ScreenSnapshot(frame: CGRect(x: 1440, y: 2000, width: 1920, height: 1080))
        XCTAssertTrue(
            ScreenEdgeResolver.isExternalEdge(of: 0, in: [primary, stacked], side: .right),
            "a display that does not overlap vertically cannot swallow the edge"
        )
    }

    func testSmallGapBetweenDisplaysStillCountsAsInternal() {
        let gapped = ScreenSnapshot(frame: CGRect(x: 1441, y: 0, width: 1920, height: 1080))
        XCTAssertFalse(ScreenEdgeResolver.isExternalEdge(of: 0, in: [primary, gapped], side: .right))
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
