import XCTest
@testable import SideNote

/// Frame math for the note tab windows. Per-tab placement lives in
/// `TabPositionTests`; the compact card lives in `PanelCardGeometryTests`.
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

    /// The window of the tab at `index` under the default layout - the placement
    /// every note starts from before anyone drags it.
    private func tab(_ g: PanelGeometry, _ index: Int = 0) -> CGRect {
        g.tabVisibleFrame(position: g.defaultTabPosition(index: index))
    }

    private func hiddenTab(_ g: PanelGeometry, _ index: Int = 0) -> CGRect {
        g.tabHiddenFrame(position: g.defaultTabPosition(index: index))
    }

    // MARK: - Compact geometry

    func testTabMetricsMatchTheCompactSpec() {
        XCTAssertEqual(PanelGeometry.railWidth, 32)
        XCTAssertEqual(PanelGeometry.tabHeight, 94)
        XCTAssertEqual(PanelGeometry.cornerRadius, 12)
        XCTAssertTrue((94...96).contains(PanelGeometry.tabHeight))
    }

    /// Every tab is its own window, exactly one tab big. A window any taller
    /// would put transparent pixels on the edge that still swallow clicks.
    func testATabWindowIsExactlyOneTab() {
        for side in PanelSide.allCases {
            for count in [1, 3, 12, 200] {
                let g = geometry(side, noteCount: count)
                for index in [0, count / 2, count - 1] {
                    XCTAssertEqual(tab(g, index).width, rail)
                    XCTAssertEqual(tab(g, index).height, PanelGeometry.tabHeight)
                }
            }
        }
    }

    // MARK: - Horizontal edge

    func testRightTabsHugTheRightEdge() {
        let g = geometry(.right)
        XCTAssertEqual(tab(g).maxX, display.maxX)
        XCTAssertEqual(tab(g).minX, display.maxX - rail)
    }

    func testLeftTabsHugTheLeftEdge() {
        let g = geometry(.left)
        XCTAssertEqual(tab(g).minX, display.minX)
        XCTAssertEqual(tab(g).maxX, display.minX + rail)
    }

    func testHiddenTabSitsFullyOutsideTheEdge() {
        XCTAssertEqual(hiddenTab(geometry(.right)).minX, display.maxX)
        XCTAssertEqual(hiddenTab(geometry(.left)).maxX, display.minX)
    }

    func testHiddenAndVisibleTabsShareSizeSoTheSlideIsPureTranslation() {
        for side in PanelSide.allCases {
            let g = geometry(side)
            for index in [0, 5, 11] {
                XCTAssertEqual(tab(g, index).size, hiddenTab(g, index).size)
                XCTAssertEqual(tab(g, index).origin.y, hiddenTab(g, index).origin.y)
            }
        }
    }

    /// A dismiss hides each tab from wherever it actually is, so the hidden
    /// frame is derived from any frame, not only from a computed placement.
    func testOffEdgeMovesOnlyTheHorizontalOrigin() {
        for side in PanelSide.allCases {
            let g = geometry(side)
            let anywhere = CGRect(x: 400, y: 321, width: rail, height: PanelGeometry.tabHeight)
            let hidden = g.offEdge(anywhere)
            XCTAssertEqual(hidden.size, anywhere.size)
            XCTAssertEqual(hidden.origin.y, anywhere.origin.y)
            if side == .right {
                XCTAssertEqual(hidden.minX, display.maxX)
            } else {
                XCTAssertEqual(hidden.maxX, display.minX)
            }
        }
    }

    func testLeftAndRightTabsAreMirrorImages() {
        let left = tab(geometry(.left))
        let right = tab(geometry(.right))
        XCTAssertEqual(left.minX - display.minX, display.maxX - right.maxX)
        XCTAssertEqual(left.size, right.size)
        XCTAssertEqual(left.origin.y, right.origin.y)
    }

    // MARK: - Horizontal edge vs. vertical usable frame

    func testVerticalPlacementComesFromTheUsableFrame() {
        let usable = bottomDock.visibleFrame
        let g = geometry(.right, bottomDock, noteCount: 200)
        XCTAssertEqual(tab(g, 0).maxY, usable.maxY - inset, "the top tab must clear the menu bar")
        XCTAssertEqual(tab(g, 199).minY, usable.minY + inset, "the bottom tab must clear the Dock")
    }

    func testABottomDockDoesNotMoveTheHorizontalEdge() {
        XCTAssertEqual(tab(geometry(.right, bottomDock)).maxX, display.maxX)
        XCTAssertEqual(tab(geometry(.left, bottomDock)).minX, display.minX)
    }

    /// The trigger zone sits on the physical edge, so the tabs must too.
    /// Anchoring to `visibleFrame.minX` would leave a 79 pt gap.
    func testLeftDockDoesNotPushTheLeftTabsInward() {
        let g = geometry(.left, leftDock)
        XCTAssertEqual(tab(g).minX, display.minX)
        XCTAssertEqual(hiddenTab(g).maxX, display.minX)
        XCTAssertNotEqual(
            tab(g).minX,
            leftDock.visibleFrame.minX,
            "the tabs must not anchor to the Dock-inset edge"
        )
    }

    func testLeftDockLeavesTheRightTabsAtTheRightEdge() {
        let g = geometry(.right, leftDock)
        XCTAssertEqual(tab(g).maxX, display.maxX)
        XCTAssertEqual(hiddenTab(g).minX, display.maxX)
    }

    func testRightDockDoesNotPullTheRightTabsInward() {
        let g = geometry(.right, rightDock)
        XCTAssertEqual(tab(g).maxX, display.maxX)
        XCTAssertEqual(hiddenTab(g).minX, display.maxX)
        XCTAssertNotEqual(
            tab(g).maxX,
            rightDock.visibleFrame.maxX,
            "the tabs must not anchor to the Dock-inset edge"
        )
    }

    func testRightDockLeavesTheLeftTabsAtTheLeftEdge() {
        let g = geometry(.left, rightDock)
        XCTAssertEqual(tab(g).minX, display.minX)
        XCTAssertEqual(hiddenTab(g).maxX, display.minX)
    }

    func testASideDockStillConstrainsTheHeight() {
        for screen in [leftDock, rightDock] {
            for side in PanelSide.allCases {
                let g = geometry(side, screen, noteCount: 200)
                XCTAssertEqual(tab(g, 199).minY, screen.visibleFrame.minY + inset)
                XCTAssertEqual(tab(g, 0).maxY, screen.visibleFrame.maxY - inset)
            }
        }
    }

    /// The tabs and the pointer trigger must agree on which x the edge is at.
    func testTabsMeetTheTriggerZoneUnderEveryDockPlacement() {
        for screen in [ScreenSnapshot(frame: display), bottomDock, leftDock, rightDock] {
            for side in PanelSide.allCases {
                let zone = ScreenEdgeResolver.triggerZone(for: screen.frame, side: side, triggerWidth: 6)
                XCTAssertTrue(
                    tab(geometry(side, screen)).intersects(zone),
                    "a tab must cover the trigger strip for \(side) with visible frame \(screen.visibleFrame)"
                )
            }
        }
    }

    func testVerticalInsetNeverCollapsesAShortScreen() {
        let tiny = ScreenSnapshot(frame: CGRect(x: 0, y: 0, width: 400, height: 10))
        let g = geometry(.left, tiny)
        XCTAssertEqual(g.tabSlack, 0, "a box shorter than one tab offers no travel")
        XCTAssertEqual(tab(g).height, PanelGeometry.tabHeight, "the tab keeps its size rather than collapsing")
    }

    func testSecondDisplayOffsetIsRespected() {
        let secondary = ScreenSnapshot(frame: CGRect(x: 1440, y: 0, width: 1920, height: 1080))
        XCTAssertEqual(tab(geometry(.right, secondary)).maxX, secondary.frame.maxX)
    }

    func testASnapshotWithoutAnInsetTreatsBothFramesAlike() {
        let plain = ScreenSnapshot(frame: display)
        XCTAssertEqual(plain.visibleFrame, plain.frame)
        XCTAssertEqual(geometry(.right, plain).usableFrame, display)
        XCTAssertEqual(geometry(.right, plain).displayFrame, display)
    }

    // MARK: - Peeking paints one window per note

    private var availableHeight: CGFloat { display.height - inset * 2 }
    private var tabPitch: CGFloat { PanelGeometry.tabPitch }

    func testTabStackHeightGrowsOneTabAtATime() {
        XCTAssertEqual(PanelGeometry.tabStackHeight(noteCount: 0), 0)
        XCTAssertEqual(PanelGeometry.tabStackHeight(noteCount: 1), tabPitch)
        XCTAssertEqual(PanelGeometry.tabStackHeight(noteCount: 3), tabPitch * 3)
        XCTAssertEqual(PanelGeometry.tabStackHeight(noteCount: -1), 0, "a negative count is still empty")
    }

    func testNoNotesMeansNothingToPeekAt() {
        XCTAssertFalse(geometry(.right, noteCount: 0).hasPeekContent, "edge hover must not show an empty window")
    }

    func testOneNotePeeksAtExactlyOneTab() {
        for side in PanelSide.allCases {
            let g = geometry(side, noteCount: 1)
            XCTAssertTrue(g.hasPeekContent)
            let frame = tab(g)
            XCTAssertEqual(frame.height, PanelGeometry.tabHeight, "the window must shrink-wrap the single tab")
            XCTAssertLessThan(frame.height, availableHeight, "a one-tab peek is not full height")
        }
    }

    /// The default layout is the old single rail, tab for tab: consecutive tabs
    /// are one pitch apart and the first hangs from the top of the usable box.
    func testTheDefaultLayoutIsTheOldStackedRail() {
        for side in PanelSide.allCases {
            for screen in [ScreenSnapshot(frame: display), bottomDock, leftDock, rightDock] {
                let g = geometry(side, screen, noteCount: 4)
                XCTAssertEqual(tab(g, 0).maxY, screen.visibleFrame.maxY - inset, "the stack hangs from the top")
                for index in 1..<4 {
                    XCTAssertEqual(
                        tab(g, index - 1).maxY - tab(g, index).maxY,
                        tabPitch,
                        accuracy: 0.0001,
                        "tab \(index) must sit one pitch below tab \(index - 1)"
                    )
                }
            }
        }
    }

    /// The old rail scrolled once the tabs stopped fitting. Independent windows
    /// cannot scroll, so they spread over the whole travel instead - every tab
    /// still inside the usable box and none of them buried.
    func testMoreNotesThanFitSpreadInsteadOfPilingUp() {
        let many = Int(ceil(availableHeight / tabPitch)) + 5
        let g = geometry(.right, noteCount: many)
        XCTAssertGreaterThan(PanelGeometry.tabStackHeight(noteCount: many), availableHeight)
        XCTAssertEqual(g.defaultTabPosition(index: 0), 0)
        XCTAssertEqual(g.defaultTabPosition(index: many - 1), 1)
        var previous = CGFloat.greatestFiniteMagnitude
        for index in 0..<many {
            let frame = tab(g, index)
            XCTAssertLessThan(frame.maxY, previous, "tab \(index) must sit below its predecessor")
            previous = frame.maxY
            XCTAssertGreaterThanOrEqual(frame.minY, display.minY + inset)
            XCTAssertLessThanOrEqual(frame.maxY, display.maxY - inset)
        }
    }

    func testEveryDefaultTabStaysInsideTheUsableBox() {
        for screen in [ScreenSnapshot(frame: display), bottomDock, leftDock, rightDock] {
            for side in PanelSide.allCases {
                for count in [1, 4, 12, 200] {
                    let g = geometry(side, screen, noteCount: count)
                    for index in 0..<count {
                        let frame = tab(g, index)
                        XCTAssertGreaterThanOrEqual(frame.minY, screen.visibleFrame.minY + inset)
                        XCTAssertLessThanOrEqual(frame.maxY, screen.visibleFrame.maxY - inset)
                    }
                }
            }
        }
    }

    func testPeekingMirrorsAcrossSides() {
        for count in [1, 4, 200] {
            for index in [0, count - 1] {
                let left = tab(geometry(.left, leftDock, noteCount: count), index)
                let right = tab(geometry(.right, leftDock, noteCount: count), index)
                XCTAssertEqual(left.size, right.size)
                XCTAssertEqual(left.origin.y, right.origin.y)
                XCTAssertEqual(left.minX - display.minX, display.maxX - right.maxX)
                XCTAssertEqual(left.minX, display.minX, "left tabs stay on the physical edge")
                XCTAssertEqual(right.maxX, display.maxX, "right tabs stay on the physical edge")
            }
        }
    }
}
