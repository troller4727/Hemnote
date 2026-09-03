import XCTest
@testable import SideNote

final class PanelGeometryTests: XCTestCase {
    private let display = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let panelWidth: CGFloat = 380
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
            panelWidth: panelWidth,
            noteCount: noteCount ?? self.noteCount
        )
    }

    func testWidthsCoverRailOnlyAndRailPlusPanel() {
        XCTAssertEqual(geometry(.right).width(expanded: false), rail)
        XCTAssertEqual(geometry(.right).width(expanded: true), rail + panelWidth)
    }

    func testRightVisibleFramesHugTheRightEdge() {
        let g = geometry(.right)
        XCTAssertEqual(g.visibleFrame(expanded: false).maxX, display.maxX)
        XCTAssertEqual(g.visibleFrame(expanded: false).minX, display.maxX - rail)
        XCTAssertEqual(g.visibleFrame(expanded: true).minX, display.maxX - rail - panelWidth)
        XCTAssertEqual(g.visibleFrame(expanded: true).maxX, display.maxX)
    }

    func testLeftVisibleFramesHugTheLeftEdge() {
        let g = geometry(.left)
        XCTAssertEqual(g.visibleFrame(expanded: false).minX, display.minX)
        XCTAssertEqual(g.visibleFrame(expanded: false).maxX, display.minX + rail)
        XCTAssertEqual(g.visibleFrame(expanded: true).minX, display.minX)
        XCTAssertEqual(g.visibleFrame(expanded: true).maxX, display.minX + rail + panelWidth)
    }

    func testHiddenFramesSitFullyOutsideTheEdge() {
        for expanded in [false, true] {
            let right = geometry(.right).hiddenFrame(expanded: expanded)
            XCTAssertEqual(right.minX, display.maxX, "right hidden must start at the edge")

            let left = geometry(.left).hiddenFrame(expanded: expanded)
            XCTAssertEqual(left.maxX, display.minX, "left hidden must end at the edge")
        }
    }

    func testHiddenAndVisibleFramesShareSizeSoTheSlideIsPureTranslation() {
        for side in PanelSide.allCases {
            for expanded in [false, true] {
                let g = geometry(side)
                XCTAssertEqual(g.visibleFrame(expanded: expanded).size, g.hiddenFrame(expanded: expanded).size)
            }
        }
    }

    func testLeftAndRightAreMirrorImages() {
        let left = geometry(.left).visibleFrame(expanded: true)
        let right = geometry(.right).visibleFrame(expanded: true)
        XCTAssertEqual(left.minX - display.minX, display.maxX - right.maxX)
        XCTAssertEqual(left.size, right.size)
        XCTAssertEqual(left.origin.y, right.origin.y)
    }

    // MARK: - Horizontal edge vs. vertical usable frame

    func testVerticalPlacementComesFromTheUsableFrame() {
        let usable = bottomDock.visibleFrame
        let frame = geometry(.right, bottomDock).visibleFrame(expanded: true)
        XCTAssertEqual(frame.minY, usable.minY + inset, "the panel must clear the Dock")
        XCTAssertEqual(frame.maxY, usable.maxY - inset, "the panel must clear the menu bar")
    }

    func testABottomDockDoesNotMoveTheHorizontalEdge() {
        XCTAssertEqual(geometry(.right, bottomDock).visibleFrame(expanded: true).maxX, display.maxX)
        XCTAssertEqual(geometry(.left, bottomDock).visibleFrame(expanded: true).minX, display.minX)
    }

    /// The trigger zone sits on the physical edge, so the panel must too.
    /// Anchoring to `visibleFrame.minX` would leave a 79 pt gap.
    func testLeftDockDoesNotPushTheLeftPanelInward() {
        let g = geometry(.left, leftDock)
        XCTAssertEqual(g.visibleFrame(expanded: false).minX, display.minX)
        XCTAssertEqual(g.visibleFrame(expanded: true).minX, display.minX)
        XCTAssertEqual(g.hiddenFrame(expanded: true).maxX, display.minX)
        XCTAssertNotEqual(
            g.visibleFrame(expanded: true).minX,
            leftDock.visibleFrame.minX,
            "the panel must not anchor to the Dock-inset edge"
        )
    }

    func testLeftDockLeavesTheRightPanelAtTheRightEdge() {
        let g = geometry(.right, leftDock)
        XCTAssertEqual(g.visibleFrame(expanded: true).maxX, display.maxX)
        XCTAssertEqual(g.hiddenFrame(expanded: true).minX, display.maxX)
    }

    func testRightDockDoesNotPullTheRightPanelInward() {
        let g = geometry(.right, rightDock)
        XCTAssertEqual(g.visibleFrame(expanded: false).maxX, display.maxX)
        XCTAssertEqual(g.visibleFrame(expanded: true).maxX, display.maxX)
        XCTAssertEqual(g.hiddenFrame(expanded: true).minX, display.maxX)
        XCTAssertNotEqual(
            g.visibleFrame(expanded: true).maxX,
            rightDock.visibleFrame.maxX,
            "the panel must not anchor to the Dock-inset edge"
        )
    }

    func testRightDockLeavesTheLeftPanelAtTheLeftEdge() {
        let g = geometry(.left, rightDock)
        XCTAssertEqual(g.visibleFrame(expanded: true).minX, display.minX)
        XCTAssertEqual(g.hiddenFrame(expanded: true).maxX, display.minX)
    }

    func testASideDockStillConstrainsTheHeight() {
        for screen in [leftDock, rightDock] {
            for side in PanelSide.allCases {
                let frame = geometry(side, screen).visibleFrame(expanded: true)
                XCTAssertEqual(frame.minY, screen.visibleFrame.minY + inset)
                XCTAssertEqual(frame.maxY, screen.visibleFrame.maxY - inset)
            }
        }
    }

    /// The panel and the pointer trigger must agree on which x the edge is at.
    func testPanelMeetsTheTriggerZoneUnderEveryDockPlacement() {
        for screen in [ScreenSnapshot(frame: display), bottomDock, leftDock, rightDock] {
            for side in PanelSide.allCases {
                let zone = ScreenEdgeResolver.triggerZone(for: screen.frame, side: side, triggerWidth: 6)
                let panel = geometry(side, screen).visibleFrame(expanded: false)
                XCTAssertTrue(
                    panel.intersects(zone),
                    "the rail must cover the trigger strip for \(side) with visible frame \(screen.visibleFrame)"
                )
            }
        }
    }

    func testVerticalInsetNeverCollapsesAShortScreen() {
        let tiny = ScreenSnapshot(frame: CGRect(x: 0, y: 0, width: 400, height: 10))
        XCTAssertGreaterThan(geometry(.left, tiny).visibleFrame(expanded: false).height, 0)
    }

    func testSecondDisplayOffsetIsRespected() {
        let secondary = ScreenSnapshot(frame: CGRect(x: 1440, y: 0, width: 1920, height: 1080))
        XCTAssertEqual(geometry(.right, secondary).visibleFrame(expanded: true).maxX, secondary.frame.maxX)
    }

    func testASnapshotWithoutAnInsetTreatsBothFramesAlike() {
        let plain = ScreenSnapshot(frame: display)
        XCTAssertEqual(plain.visibleFrame, plain.frame)
        XCTAssertEqual(geometry(.right, plain).usableFrame, display)
        XCTAssertEqual(geometry(.right, plain).displayFrame, display)
    }

    // MARK: - Peeking shrink-wraps the tab stack

    private var availableHeight: CGFloat { display.height - inset * 2 }
    private var tabPitch: CGFloat { PanelGeometry.tabHeight + PanelGeometry.tabSpacing }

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
            let frame = g.visibleFrame(expanded: false)
            XCTAssertEqual(frame.height, tabPitch, "the window must shrink-wrap the single tab")
            XCTAssertLessThan(frame.height, availableHeight, "a one-tab peek is not full height")
            XCTAssertFalse(g.peekScrolls)
        }
    }

    func testAFewNotesPeekAtTheirCombinedHeight() {
        let g = geometry(.right, noteCount: 4)
        XCTAssertEqual(g.visibleFrame(expanded: false).height, tabPitch * 4)
        XCTAssertFalse(g.peekScrolls)
    }

    func testPeekIsTopAnchoredInsideTheUsableFrame() {
        for side in PanelSide.allCases {
            for screen in [ScreenSnapshot(frame: display), bottomDock, leftDock, rightDock] {
                let g = geometry(side, screen, noteCount: 2)
                let usable = screen.visibleFrame
                let frame = g.visibleFrame(expanded: false)
                XCTAssertEqual(frame.maxY, usable.maxY - inset, "the tab stack hangs from the top")
                XCTAssertEqual(frame.height, tabPitch * 2, "and is only as tall as its two tabs")
                XCTAssertGreaterThan(
                    frame.minY,
                    usable.minY + inset,
                    "a two-tab peek must not reach the bottom of the usable frame"
                )
                XCTAssertEqual(g.hiddenFrame(expanded: false).maxY, frame.maxY)
                XCTAssertEqual(g.hiddenFrame(expanded: false).height, frame.height)
            }
        }
    }

    func testManyNotesCapThePeekToTheUsableHeightAndScroll() {
        let many = Int(ceil(availableHeight / tabPitch)) + 5
        let g = geometry(.right, noteCount: many)
        XCTAssertGreaterThan(PanelGeometry.tabStackHeight(noteCount: many), availableHeight)
        XCTAssertEqual(g.peekHeight, availableHeight, "the window must not grow past the usable frame")
        XCTAssertEqual(g.visibleFrame(expanded: false).height, availableHeight)
        XCTAssertTrue(g.peekScrolls, "the rail scrolls once the tabs no longer fit")
    }

    func testACappedPeekStillClearsTheMenuBarAndDock() {
        let g = geometry(.right, bottomDock, noteCount: 200)
        let usable = bottomDock.visibleFrame
        let frame = g.visibleFrame(expanded: false)
        XCTAssertEqual(frame.maxY, usable.maxY - inset)
        XCTAssertEqual(frame.minY, usable.minY + inset)
    }

    func testTheExpandedEditorKeepsTheFullUsableHeight() {
        for count in [1, 4, 200] {
            let frame = geometry(.right, bottomDock, noteCount: count).visibleFrame(expanded: true)
            XCTAssertEqual(frame.height, bottomDock.visibleFrame.height - inset * 2)
        }
    }

    func testPeekingMirrorsAcrossSides() {
        for count in [1, 4, 200] {
            let left = geometry(.left, leftDock, noteCount: count).visibleFrame(expanded: false)
            let right = geometry(.right, leftDock, noteCount: count).visibleFrame(expanded: false)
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
                XCTAssertEqual(g.visibleFrame(expanded: false).size, g.hiddenFrame(expanded: false).size)
                XCTAssertEqual(g.visibleFrame(expanded: false).origin.y, g.hiddenFrame(expanded: false).origin.y)
            }
        }
    }

    func testPeekWidthIsTheTabColumnOnly() {
        XCTAssertEqual(geometry(.right, noteCount: 3).visibleFrame(expanded: false).width, rail)
    }
}
