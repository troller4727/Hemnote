import XCTest
@testable import SideNote

/// Frame math for the tab rail. The compact card lives in
/// `PanelCardGeometryTests`.
final class PanelGeometryTests: XCTestCase {
    private let display = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let cardWidth: CGFloat = 285
    private let cardHeight: CGFloat = 300
    private let rail = PanelGeometry.railWidth
    private let inset = PanelGeometry.verticalInset

    /// A 25 pt menu bar and a bottom Dock: only the height is inset.
    private var bottomDock: ScreenSnapshot {
        ScreenSnapshot(
            frame: display,
            visibleFrame: CGRect(x: 0, y: 70, width: 1440, height: 805)
        )
    }

    /// Dock parked on the left: `visibleFrame.minX` is pushed inward by 79 pt.
    private var leftDock: ScreenSnapshot {
        ScreenSnapshot(
            frame: display,
            visibleFrame: CGRect(x: 79, y: 0, width: 1361, height: 875)
        )
    }

    /// Dock parked on the right: `visibleFrame.maxX` stops 79 pt short.
    private var rightDock: ScreenSnapshot {
        ScreenSnapshot(
            frame: display,
            visibleFrame: CGRect(x: 0, y: 0, width: 1361, height: 875)
        )
    }

    /// Enough tabs that the peek stack is taller than any screen used here, so
    /// the pre-existing frame assertions still see a non-degenerate window.
    private let noteCount = 12

    private func geometry(
        _ side: PanelSide,
        _ screen: ScreenSnapshot? = nil,
        noteCount: Int? = nil
    ) -> PanelGeometry {
        PanelGeometry(
            side: side,
            screen: screen ?? ScreenSnapshot(frame: display),
            cardWidth: cardWidth,
            cardHeight: cardHeight,
            noteCount: noteCount ?? self.noteCount
        )
    }

    // MARK: - Peekom-like compact geometry

    func testTabMetricsMatchTheCompactSpec() {
        XCTAssertEqual(PanelGeometry.railWidth, 32)
        XCTAssertEqual(PanelGeometry.tabHeight, 94)
        XCTAssertEqual(PanelGeometry.cornerRadius, 12)
        XCTAssertTrue((94...96).contains(PanelGeometry.tabHeight))
    }

    func testRailWindowIsTheTabColumnOnly() {
        XCTAssertEqual(geometry(.right, noteCount: 3).railVisibleFrame.width, rail)
        XCTAssertEqual(geometry(.left, noteCount: 3).railVisibleFrame.width, rail)
    }

    // MARK: - Horizontal edge

    func testRightRailHugsTheRightEdge() {
        let g = geometry(.right)
        XCTAssertEqual(g.railVisibleFrame.maxX, display.maxX)
        XCTAssertEqual(g.railVisibleFrame.minX, display.maxX - rail)
    }

    func testLeftRailHugsTheLeftEdge() {
        let g = geometry(.left)
        XCTAssertEqual(g.railVisibleFrame.minX, display.minX)
        XCTAssertEqual(g.railVisibleFrame.maxX, display.minX + rail)
    }

    func testHiddenRailSitsFullyOutsideTheEdge() {
        XCTAssertEqual(geometry(.right).railHiddenFrame.minX, display.maxX)
        XCTAssertEqual(geometry(.left).railHiddenFrame.maxX, display.minX)
    }

    func testHiddenAndVisibleRailShareSizeSoTheSlideIsPureTranslation() {
        for side in PanelSide.allCases {
            let g = geometry(side)
            XCTAssertEqual(g.railVisibleFrame.size, g.railHiddenFrame.size)
            XCTAssertEqual(g.railVisibleFrame.origin.y, g.railHiddenFrame.origin.y)
        }
    }

    func testLeftAndRightRailsAreMirrorImages() {
        let left = geometry(.left).railVisibleFrame
        let right = geometry(.right).railVisibleFrame
        XCTAssertEqual(left.minX - display.minX, display.maxX - right.maxX)
        XCTAssertEqual(left.size, right.size)
        XCTAssertEqual(left.origin.y, right.origin.y)
    }

    // MARK: - Horizontal edge vs. vertical usable frame

    func testVerticalPlacementComesFromTheUsableFrame() {
        let usable = bottomDock.visibleFrame
        let frame = geometry(.right, bottomDock, noteCount: 200).railVisibleFrame
        XCTAssertEqual(frame.minY, usable.minY + inset, "the rail must clear the Dock")
        XCTAssertEqual(frame.maxY, usable.maxY - inset, "the rail must clear the menu bar")
    }

    func testABottomDockDoesNotMoveTheHorizontalEdge() {
        XCTAssertEqual(geometry(.right, bottomDock).railVisibleFrame.maxX, display.maxX)
        XCTAssertEqual(geometry(.left, bottomDock).railVisibleFrame.minX, display.minX)
    }

    /// The trigger zone sits on the physical edge, so the rail must too.
    /// Anchoring to `visibleFrame.minX` would leave a 79 pt gap.
    func testLeftDockDoesNotPushTheLeftRailInward() {
        let g = geometry(.left, leftDock)
        XCTAssertEqual(g.railVisibleFrame.minX, display.minX)
        XCTAssertEqual(g.railHiddenFrame.maxX, display.minX)
        XCTAssertNotEqual(
            g.railVisibleFrame.minX,
            leftDock.visibleFrame.minX,
            "the rail must not anchor to the Dock-inset edge"
        )
    }

    func testLeftDockLeavesTheRightRailAtTheRightEdge() {
        let g = geometry(.right, leftDock)
        XCTAssertEqual(g.railVisibleFrame.maxX, display.maxX)
        XCTAssertEqual(g.railHiddenFrame.minX, display.maxX)
    }

    func testRightDockDoesNotPullTheRightRailInward() {
        let g = geometry(.right, rightDock)
        XCTAssertEqual(g.railVisibleFrame.maxX, display.maxX)
        XCTAssertEqual(g.railHiddenFrame.minX, display.maxX)
        XCTAssertNotEqual(
            g.railVisibleFrame.maxX,
            rightDock.visibleFrame.maxX,
            "the rail must not anchor to the Dock-inset edge"
        )
    }

    func testRightDockLeavesTheLeftRailAtTheLeftEdge() {
        let g = geometry(.left, rightDock)
        XCTAssertEqual(g.railVisibleFrame.minX, display.minX)
        XCTAssertEqual(g.railHiddenFrame.maxX, display.minX)
    }

    func testASideDockStillConstrainsTheHeight() {
        for screen in [leftDock, rightDock] {
            for side in PanelSide.allCases {
                let frame = geometry(side, screen, noteCount: 200).railVisibleFrame
                XCTAssertEqual(frame.minY, screen.visibleFrame.minY + inset)
                XCTAssertEqual(frame.maxY, screen.visibleFrame.maxY - inset)
            }
        }
    }

    /// The rail and the pointer trigger must agree on which x the edge is at.
    func testRailMeetsTheTriggerZoneUnderEveryDockPlacement() {
        for screen in [ScreenSnapshot(frame: display), bottomDock, leftDock, rightDock] {
            for side in PanelSide.allCases {
                let zone = ScreenEdgeResolver.triggerZone(for: screen.frame, side: side, triggerWidth: 6)
                let panel = geometry(side, screen).railVisibleFrame
                XCTAssertTrue(
                    panel.intersects(zone),
                    "the rail must cover the trigger strip for \(side) with visible frame \(screen.visibleFrame)"
                )
            }
        }
    }

    func testVerticalInsetNeverCollapsesAShortScreen() {
        let tiny = ScreenSnapshot(frame: CGRect(x: 0, y: 0, width: 400, height: 10))
        XCTAssertGreaterThan(geometry(.left, tiny).railVisibleFrame.height, 0)
    }

    func testSecondDisplayOffsetIsRespected() {
        let secondary = ScreenSnapshot(frame: CGRect(x: 1440, y: 0, width: 1920, height: 1080))
        XCTAssertEqual(geometry(.right, secondary).railVisibleFrame.maxX, secondary.frame.maxX)
    }

    func testASnapshotWithoutAnInsetTreatsBothFramesAlike() {
        let plain = ScreenSnapshot(frame: display)
        XCTAssertEqual(plain.visibleFrame, plain.frame)
        XCTAssertEqual(geometry(.right, plain).usableFrame, display)
        XCTAssertEqual(geometry(.right, plain).displayFrame, display)
    }

    // MARK: - Peeking shrink-wraps the tab stack

    private var availableHeight: CGFloat { display.height - inset * 2 }
    private var tabPitch: CGFloat { PanelGeometry.tabPitch }

    func testTabStackHeightGrowsOneTabAtATime() {
        XCTAssertEqual(PanelGeometry.tabStackHeight(noteCount: 0), 0)
        XCTAssertEqual(PanelGeometry.tabStackHeight(noteCount: 1), tabPitch)
        XCTAssertEqual(PanelGeometry.tabStackHeight(noteCount: 3), tabPitch * 3)
        XCTAssertEqual(PanelGeometry.tabStackHeight(noteCount: -1), 0, "a negative count is still empty")
    }

    func testNoNotesMeansNothingToPeekAt() {
        let g = geometry(.right, noteCount: 0)
        XCTAssertFalse(g.hasPeekContent, "edge hover must not show an empty window")
        XCTAssertEqual(g.peekHeight, 0)
        XCTAssertFalse(g.peekScrolls)
    }

    func testOneNotePeeksAtExactlyOneTab() {
        for side in PanelSide.allCases {
            let g = geometry(side, noteCount: 1)
            XCTAssertTrue(g.hasPeekContent)
            let frame = g.railVisibleFrame
            XCTAssertEqual(frame.height, tabPitch, "the window must shrink-wrap the single tab")
            XCTAssertLessThan(frame.height, availableHeight, "a one-tab peek is not full height")
            XCTAssertFalse(g.peekScrolls)
        }
    }

    func testAFewNotesPeekAtTheirCombinedHeight() {
        let g = geometry(.right, noteCount: 4)
        XCTAssertEqual(g.railVisibleFrame.height, tabPitch * 4)
        XCTAssertFalse(g.peekScrolls)
    }

    func testPeekIsTopAnchoredInsideTheUsableFrame() {
        for side in PanelSide.allCases {
            for screen in [ScreenSnapshot(frame: display), bottomDock, leftDock, rightDock] {
                let g = geometry(side, screen, noteCount: 2)
                let usable = screen.visibleFrame
                let frame = g.railVisibleFrame
                XCTAssertEqual(frame.maxY, usable.maxY - inset, "the tab stack hangs from the top")
                XCTAssertEqual(frame.height, tabPitch * 2, "and is only as tall as its two tabs")
                XCTAssertGreaterThan(
                    frame.minY,
                    usable.minY + inset,
                    "a two-tab peek must not reach the bottom of the usable frame"
                )
                XCTAssertEqual(g.railHiddenFrame.maxY, frame.maxY)
                XCTAssertEqual(g.railHiddenFrame.height, frame.height)
            }
        }
    }

    func testManyNotesCapThePeekToTheUsableHeightAndScroll() {
        let many = Int(ceil(availableHeight / tabPitch)) + 5
        let g = geometry(.right, noteCount: many)
        XCTAssertGreaterThan(PanelGeometry.tabStackHeight(noteCount: many), availableHeight)
        XCTAssertEqual(g.peekHeight, availableHeight, "the window must not grow past the usable frame")
        XCTAssertEqual(g.railVisibleFrame.height, availableHeight)
        XCTAssertTrue(g.peekScrolls, "the rail scrolls once the tabs no longer fit")
    }

    func testACappedPeekStillClearsTheMenuBarAndDock() {
        let g = geometry(.right, bottomDock, noteCount: 200)
        let usable = bottomDock.visibleFrame
        let frame = g.railVisibleFrame
        XCTAssertEqual(frame.maxY, usable.maxY - inset)
        XCTAssertEqual(frame.minY, usable.minY + inset)
    }

    func testPeekingMirrorsAcrossSides() {
        for count in [1, 4, 200] {
            let left = geometry(.left, leftDock, noteCount: count).railVisibleFrame
            let right = geometry(.right, leftDock, noteCount: count).railVisibleFrame
            XCTAssertEqual(left.size, right.size)
            XCTAssertEqual(left.origin.y, right.origin.y)
            XCTAssertEqual(left.minX - display.minX, display.maxX - right.maxX)
            XCTAssertEqual(left.minX, display.minX, "left tabs stay on the physical edge")
            XCTAssertEqual(right.maxX, display.maxX, "right tabs stay on the physical edge")
        }
    }

    func testPeekHiddenFrameIsAPureTranslationOfTheVisibleOne() {
        for count in [1, 4, 200] {
            for side in PanelSide.allCases {
                let g = geometry(side, leftDock, noteCount: count)
                XCTAssertEqual(g.railVisibleFrame.size, g.railHiddenFrame.size)
                XCTAssertEqual(g.railVisibleFrame.origin.y, g.railHiddenFrame.origin.y)
            }
        }
    }
}
