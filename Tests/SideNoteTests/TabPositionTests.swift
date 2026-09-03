import XCTest
@testable import SideNote

/// Independent vertical placement of a single note tab: where a normalized
/// position puts it, what a drag turns into, what happens when a drop would bury
/// it under another tab, what a note that has never been dragged inherits, and
/// the reorder arithmetic that lives beside it.
final class TabPositionTests: XCTestCase {
    private let display = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let inset = PanelGeometry.verticalInset
    private var pitch: CGFloat { PanelGeometry.tabPitch }
    private var tabHeight: CGFloat { PanelGeometry.tabHeight }

    /// A 25 pt menu bar and a bottom Dock.
    private var bottomDock: ScreenSnapshot {
        ScreenSnapshot(frame: display, visibleFrame: CGRect(x: 0, y: 70, width: 1440, height: 805))
    }

    /// A much shorter external display, to prove the stored fraction travels.
    private var small: ScreenSnapshot {
        ScreenSnapshot(frame: CGRect(x: 1440, y: 0, width: 1280, height: 720))
    }

    private func geometry(
        _ side: PanelSide = .right,
        _ screen: ScreenSnapshot? = nil,
        noteCount: Int = 3,
        railPosition: Double = 0,
        cardHeight: CGFloat = 300
    ) -> PanelGeometry {
        PanelGeometry(
            side: side,
            screen: screen ?? ScreenSnapshot(frame: display),
            cardWidth: 285,
            cardHeight: cardHeight,
            noteCount: noteCount,
            railPosition: railPosition
        )
    }

    private var screens: [ScreenSnapshot] {
        [ScreenSnapshot(frame: display), bottomDock, small]
    }

    // MARK: - Top, middle, bottom

    func testTheDefaultIsStillTheTop() {
        XCTAssertEqual(PanelGeometry.defaultRailPosition, 0)
        let g = geometry()
        XCTAssertEqual(g.defaultTabPosition(index: 0), 0)
        XCTAssertEqual(
            g.tabVisibleFrame(position: 0).maxY,
            display.maxY - inset,
            "the default must leave the first tab where it always was"
        )
    }

    func testTopMiddleAndBottomLandWhereTheyShould() {
        let g = geometry()
        let top = g.tabVisibleFrame(position: 0)
        let middle = g.tabVisibleFrame(position: 0.5)
        let bottom = g.tabVisibleFrame(position: 1)

        XCTAssertEqual(top.maxY, display.maxY - inset)
        XCTAssertEqual(bottom.minY, display.minY + inset)
        XCTAssertEqual(middle.midY, (top.midY + bottom.midY) / 2, accuracy: 0.001)
        XCTAssertEqual(top.size, middle.size)
        XCTAssertEqual(top.size, bottom.size)
    }

    func testATabMovesDownAsItsPositionGrows() {
        let g = geometry()
        var previous = CGFloat.greatestFiniteMagnitude
        for step in stride(from: 0.0, through: 1.0, by: 0.1) {
            let top = g.tabVisibleFrame(position: step).maxY
            XCTAssertLessThan(top, previous, "position \(step) must sit below the one before it")
            previous = top
        }
    }

    func testTheHorizontalEdgeAndSizeAreUntouchedByThePosition() {
        for side in PanelSide.allCases {
            for position in [0.0, 0.4, 1.0] {
                let g = geometry(side)
                let visible = g.tabVisibleFrame(position: position)
                XCTAssertEqual(visible.width, PanelGeometry.railWidth)
                XCTAssertEqual(visible.height, tabHeight)
                if side == .right {
                    XCTAssertEqual(visible.maxX, display.maxX)
                    XCTAssertEqual(g.tabHiddenFrame(position: position).minX, display.maxX)
                } else {
                    XCTAssertEqual(visible.minX, display.minX)
                    XCTAssertEqual(g.tabHiddenFrame(position: position).maxX, display.minX)
                }
                XCTAssertEqual(
                    g.tabHiddenFrame(position: position).origin.y,
                    visible.origin.y,
                    "the slide stays a pure translation"
                )
            }
        }
    }

    func testLeftAndRightStillMirrorAtEveryPosition() {
        for position in [0.0, 0.25, 0.5, 1.0] {
            let left = geometry(.left, bottomDock).tabVisibleFrame(position: position)
            let right = geometry(.right, bottomDock).tabVisibleFrame(position: position)
            XCTAssertEqual(left.size, right.size)
            XCTAssertEqual(left.origin.y, right.origin.y)
            XCTAssertEqual(left.minX - display.minX, display.maxX - right.maxX)
        }
    }

    // MARK: - Clamping

    func testATabNeverLeavesTheUsableBox() {
        for screen in screens {
            for side in PanelSide.allCases {
                for position in [0.0, 0.33, 0.5, 0.87, 1.0] {
                    let frame = geometry(side, screen).tabVisibleFrame(position: position)
                    XCTAssertGreaterThanOrEqual(
                        frame.minY,
                        screen.visibleFrame.minY + inset,
                        "a tab at \(position) fell off the bottom of \(screen.visibleFrame)"
                    )
                    XCTAssertLessThanOrEqual(frame.maxY, screen.visibleFrame.maxY - inset)
                }
            }
        }
    }

    func testAnOutOfRangeOrBrokenPositionIsClampedBeforeItReachesAFrame() {
        let g = geometry()
        XCTAssertEqual(PanelGeometry.clampPosition(-3), 0)
        XCTAssertEqual(PanelGeometry.clampPosition(42), 1)
        XCTAssertEqual(PanelGeometry.clampPosition(.nan), PanelGeometry.defaultRailPosition)
        XCTAssertEqual(PanelGeometry.clampPosition(.infinity), PanelGeometry.defaultRailPosition)
        XCTAssertEqual(g.tabVisibleFrame(position: -3), g.tabVisibleFrame(position: 0))
        XCTAssertEqual(g.tabVisibleFrame(position: 42), g.tabVisibleFrame(position: 1))
        XCTAssertEqual(g.tabVisibleFrame(position: .nan), g.tabVisibleFrame(position: 0))
    }

    /// A usable box shorter than one tab has no room to move a tab through, so
    /// the movement degrades to zero rather than pushing the tab off screen.
    func testAScreenTooShortForOneTabLeavesNoRoomToMove() {
        let tiny = ScreenSnapshot(frame: CGRect(x: 0, y: 0, width: 400, height: 60))
        let g = geometry(.right, tiny)
        XCTAssertEqual(g.tabSlack, 0, "a box shorter than a tab has nowhere to go")
        XCTAssertEqual(
            g.tabVisibleFrame(position: 0),
            g.tabVisibleFrame(position: 1),
            "movement must degrade to zero, not overflow"
        )
    }

    /// A single tab's travel does not shrink as notes are added - that is the
    /// point of independent placement. It is a property of the screen only.
    func testTheTravelIsTheSameNoMatterHowManyNotesExist() {
        let expected = display.height - inset * 2 - tabHeight
        for count in [1, 3, 40, 500] {
            XCTAssertEqual(geometry(noteCount: count).tabSlack, expected)
        }
    }

    // MARK: - Drag arithmetic

    func testDraggingDownIncreasesThePositionByTheFractionOfTheSlack() {
        let g = geometry()
        XCTAssertEqual(g.tabSlack, 782)
        XCTAssertEqual(g.tabPosition(draggedBy: 391, from: 0), 0.5, accuracy: 0.0001)
        XCTAssertEqual(g.tabPosition(draggedBy: 782, from: 0), 1, accuracy: 0.0001)
        XCTAssertEqual(g.tabPosition(draggedBy: -391, from: 1), 0.5, accuracy: 0.0001)
    }

    func testADragPastEitherEndStopsAtTheEnd() {
        let g = geometry()
        XCTAssertEqual(g.tabPosition(draggedBy: 10_000, from: 0.5), 1)
        XCTAssertEqual(g.tabPosition(draggedBy: -10_000, from: 0.5), 0)
    }

    func testADragWithNoSlackKeepsThePositionItStartedFrom() {
        let g = geometry(.right, ScreenSnapshot(frame: CGRect(x: 0, y: 0, width: 400, height: 60)))
        XCTAssertEqual(g.tabSlack, 0)
        XCTAssertEqual(g.tabPosition(draggedBy: 400, from: 0.4), 0.4)
        XCTAssertEqual(g.tabPosition(draggedBy: -400, from: 0.4), 0.4)
    }

    func testADragOfNothingLeavesThePositionAlone() {
        XCTAssertEqual(geometry().tabPosition(draggedBy: 0, from: 0.3), 0.3, accuracy: 0.0001)
    }

    /// A non-finite distance is not a drag anyone made; it falls back to the
    /// default rather than to an arbitrary end of the travel. A merely huge one
    /// is a real drag and clamps to the end.
    func testABrokenDragDistanceCannotStrandATab() {
        let g = geometry()
        XCTAssertEqual(g.tabPosition(draggedBy: .nan, from: 0.3), PanelGeometry.defaultRailPosition)
        XCTAssertEqual(g.tabPosition(draggedBy: .infinity, from: 0.3), PanelGeometry.defaultRailPosition)
        XCTAssertEqual(g.tabPosition(draggedBy: 1e300, from: 0.3), 1)
        XCTAssertEqual(g.tabPosition(draggedBy: -1e300, from: 0.3), 0)
    }

    /// The same physical drag has to travel further on a display with more free
    /// room, which is exactly what a normalized position buys.
    func testTheSameDragCoversTheSameFractionOnAnyDisplay() {
        for screen in screens {
            let g = geometry(.right, screen)
            XCTAssertEqual(g.tabPosition(draggedBy: g.tabSlack / 2, from: 0), 0.5, accuracy: 0.0001)
        }
    }

    // MARK: - Surviving a display change

    func testAStoredPositionStaysProportionalOnADifferentDisplay() {
        for position in [0.0, 0.5, 1.0] {
            let big = geometry(.right, ScreenSnapshot(frame: display))
            let smallScreen = geometry(.right, small)
            XCTAssertNotEqual(big.tabSlack, smallScreen.tabSlack, "the two displays offer different travel")
            XCTAssertEqual(consumedFraction(of: big, at: position), position, accuracy: 0.0001)
            XCTAssertEqual(consumedFraction(of: smallScreen, at: position), position, accuracy: 0.0001)
        }
    }

    func testABottomDockShrinksTheTravelWithoutChangingTheFraction() {
        let plain = geometry(.right, ScreenSnapshot(frame: display))
        let docked = geometry(.right, bottomDock)
        XCTAssertGreaterThan(plain.tabSlack, docked.tabSlack, "the Dock eats travel")
        XCTAssertEqual(docked.tabVisibleFrame(position: 1).minY, bottomDock.visibleFrame.minY + inset)
        XCTAssertEqual(plain.tabVisibleFrame(position: 1).minY, display.minY + inset)
    }

    /// How far down its own slack a geometry has actually moved a tab.
    private func consumedFraction(of g: PanelGeometry, at position: Double) -> Double {
        guard g.tabSlack > 0 else { return 0 }
        let top = g.usableFrame.maxY - inset
        return Double((top - g.tabVisibleFrame(position: position).maxY) / g.tabSlack)
    }

    // MARK: - Independence

    /// One tab's frame is a function of its own position and nothing else. This
    /// is the whole change: dragging a tab may not shift its neighbours.
    func testOneTabsFrameDependsOnNothingButItsOwnPosition() {
        for count in [1, 2, 12, 200] {
            for position in [0.0, 0.31, 1.0] {
                XCTAssertEqual(
                    geometry(noteCount: count).tabVisibleFrame(position: position),
                    geometry(noteCount: 3).tabVisibleFrame(position: position),
                    "\(count) notes changed where a tab at \(position) sits"
                )
            }
        }
    }

    // MARK: - The default layout notes inherit

    /// A note that has never been dragged sits exactly where the old one-window
    /// rail put it: the stack hangs from the rail's own placement and each tab
    /// is one pitch below the previous one.
    func testTheDefaultLayoutReproducesTheOldRailExactly() {
        for screen in screens {
            for railPosition in [0.0, 0.5, 1.0] {
                let g = geometry(.right, screen, noteCount: 4, railPosition: railPosition)
                let available = g.availableHeight
                let railSlack = max(0, available - PanelGeometry.tabStackHeight(noteCount: 4))
                let railTop = screen.visibleFrame.maxY - inset - railSlack * CGFloat(railPosition)
                for index in 0..<4 {
                    XCTAssertEqual(
                        g.tabVisibleFrame(position: g.defaultTabPosition(index: index)).maxY,
                        railTop - CGFloat(index) * pitch,
                        accuracy: 0.0001,
                        "tab \(index) at rail \(railPosition) on \(screen.visibleFrame) moved"
                    )
                }
            }
        }
    }

    func testASingleNoteInheritsTheRailPlacementItself() {
        for railPosition in [0.0, 0.4, 1.0] {
            XCTAssertEqual(geometry(noteCount: 1, railPosition: railPosition).defaultTabPosition(index: 0), railPosition)
        }
    }

    func testAnOutOfRangeIndexIsClampedToTheNotesThatExist() {
        let g = geometry(noteCount: 3)
        XCTAssertEqual(g.defaultTabPosition(index: -5), g.defaultTabPosition(index: 0))
        XCTAssertEqual(g.defaultTabPosition(index: 99), g.defaultTabPosition(index: 2))
    }

    /// The old rail scrolled once the stack outgrew the screen. Separate windows
    /// cannot scroll, so the default spreads them over the whole travel instead
    /// of stacking tabs on top of each other where nobody can reach them.
    func testMoreNotesThanFitSpreadOverTheWholeTravel() {
        let many = Int(ceil((display.height - inset * 2) / pitch)) + 5
        let g = geometry(noteCount: many)
        XCTAssertEqual(g.defaultTabPosition(index: 0), 0)
        XCTAssertEqual(g.defaultTabPosition(index: many - 1), 1)
        for index in 1..<many {
            XCTAssertGreaterThan(
                g.defaultTabPosition(index: index),
                g.defaultTabPosition(index: index - 1),
                "tab \(index) must not land on top of tab \(index - 1)"
            )
        }
    }

    func testTheDefaultLayoutIsDeterministic() {
        for count in [1, 5, 60] {
            let first = (0..<count).map { geometry(noteCount: count).defaultTabPosition(index: $0) }
            let again = (0..<count).map { geometry(noteCount: count).defaultTabPosition(index: $0) }
            XCTAssertEqual(first, again)
        }
    }

    // MARK: - A drop stays reachable

    private var exposure: Double {
        Double(PanelGeometry.minimumTabExposure / geometry().tabSlack)
    }

    func testADropOnEmptyRoomStaysExactlyWhereItLanded() {
        let g = geometry()
        XCTAssertEqual(g.resolvedTabPosition(0.5, avoiding: []), 0.5)
        XCTAssertEqual(g.resolvedTabPosition(0.5, avoiding: [0.0, 1.0]), 0.5)
    }

    func testADropDirectlyOnAnotherTabIsNudgedClearOfIt() {
        let g = geometry()
        let resolved = g.resolvedTabPosition(0.5, avoiding: [0.5])
        XCTAssertNotEqual(resolved, 0.5)
        XCTAssertEqual(abs(resolved - 0.5), exposure, accuracy: 0.0001, "nudged by exactly one exposure")
        XCTAssertGreaterThanOrEqual(
            abs(g.tabVisibleFrame(position: resolved).maxY - g.tabVisibleFrame(position: 0.5).maxY),
            PanelGeometry.minimumTabExposure - 0.001,
            "a nudged tab must leave a clickable strip showing"
        )
    }

    func testANearMissIsNudgedToTheNearestFreeSideNotAcrossTheStack() {
        let g = geometry()
        // Dropped just below an occupied tab: the free slot below is closer than
        // the one above, so that is where it goes.
        let resolved = g.resolvedTabPosition(0.5 + exposure / 4, avoiding: [0.5])
        XCTAssertEqual(resolved, 0.5 + exposure, accuracy: 0.0001)
    }

    func testADropBetweenTwoTightNeighboursFindsRoomBeyondThem() {
        let g = geometry()
        let taken = [0.5, 0.5 + exposure / 2]
        let resolved = g.resolvedTabPosition(0.5 + exposure / 4, avoiding: taken)
        for occupied in taken {
            XCTAssertGreaterThanOrEqual(
                abs(resolved - occupied),
                exposure - 0.0001,
                "the drop landed under a tab it had room to clear"
            )
        }
    }

    func testAResolvedDropStaysInsideTheUsableBox() {
        let g = geometry()
        for desired in [0.0, 0.02, 0.5, 0.98, 1.0] {
            let resolved = g.resolvedTabPosition(desired, avoiding: [desired])
            XCTAssertGreaterThanOrEqual(resolved, 0)
            XCTAssertLessThanOrEqual(resolved, 1)
            let frame = g.tabVisibleFrame(position: resolved)
            XCTAssertGreaterThanOrEqual(frame.minY, display.minY + inset)
            XCTAssertLessThanOrEqual(frame.maxY, display.maxY - inset)
        }
    }

    /// "Where room permits": once the edge is packed there is nowhere clear to
    /// go, and the drop is honoured rather than being flung somewhere random.
    func testADropOnACompletelyFullEdgeIsLeftWhereItLanded() {
        let g = geometry()
        let packed = stride(from: 0.0, through: 1.0, by: exposure / 3).map { $0 }
        XCTAssertEqual(g.resolvedTabPosition(0.5, avoiding: packed), 0.5)
    }

    func testResolutionIsDeterministicAndSymmetricalOnATie() {
        let g = geometry()
        let taken = [0.5]
        let first = g.resolvedTabPosition(0.5, avoiding: taken)
        XCTAssertEqual(first, g.resolvedTabPosition(0.5, avoiding: taken))
        XCTAssertEqual(first, 0.5 - exposure, accuracy: 0.0001, "a tie resolves upward")
    }

    func testResolutionCannotBeBrokenByAJunkPosition() {
        let g = geometry()
        XCTAssertEqual(g.resolvedTabPosition(.nan, avoiding: [0.5]), PanelGeometry.defaultRailPosition)
        XCTAssertTrue((0.0...1.0).contains(g.resolvedTabPosition(0.5, avoiding: [.nan, .infinity])))
    }

    // MARK: - Reordering by drag

    func testDraggingATabDownByOnePitchMovesItOneRowDown() {
        XCTAssertEqual(PanelGeometry.reorderRow(from: 1, draggedBy: pitch, count: 5), 2)
        XCTAssertEqual(PanelGeometry.reorderRow(from: 1, draggedBy: pitch * 2, count: 5), 3)
    }

    func testDraggingATabUpMovesItTowardTheTop() {
        XCTAssertEqual(PanelGeometry.reorderRow(from: 3, draggedBy: -pitch * 2, count: 5), 1)
        XCTAssertEqual(PanelGeometry.reorderRow(from: 3, draggedBy: -pitch, count: 5), 2)
    }

    func testAShortReorderDragRoundsToTheNearestRow() {
        XCTAssertEqual(PanelGeometry.reorderRow(from: 2, draggedBy: 40, count: 5), 2, "less than half a pitch stays put")
        XCTAssertEqual(PanelGeometry.reorderRow(from: 2, draggedBy: 60, count: 5), 3)
    }

    func testAReorderDragStopsAtTheEndsOfTheStack() {
        XCTAssertEqual(PanelGeometry.reorderRow(from: 0, draggedBy: -5_000, count: 5), 0)
        XCTAssertEqual(PanelGeometry.reorderRow(from: 4, draggedBy: 5_000, count: 5), 4)
        XCTAssertEqual(PanelGeometry.reorderRow(from: 0, draggedBy: 0, count: 0), 0, "an empty stack has no rows")
        XCTAssertEqual(PanelGeometry.reorderRow(from: 2, draggedBy: .infinity, count: 5), 2)
        XCTAssertEqual(PanelGeometry.reorderRow(from: 2, draggedBy: .nan, count: 5), 2)
        XCTAssertEqual(PanelGeometry.reorderRow(from: 2, draggedBy: 1e300, count: 5), 4, "a huge drag must clamp, not trap")
    }

    /// `Array.move(fromOffsets:toOffset:)` indexes the list before the row is
    /// removed, so the offset is not the destination row.
    func testTheMoveOffsetLandsTheTabOnTheRowTheDragChose() {
        for from in 0..<5 {
            for to in 0..<5 {
                var rows = ["a", "b", "c", "d", "e"]
                let moved = rows[from]
                rows.move(
                    fromOffsets: IndexSet(integer: from),
                    toOffset: PanelGeometry.moveOffset(from: from, to: to)
                )
                XCTAssertEqual(rows.firstIndex(of: moved), to, "moving row \(from) to \(to)")
            }
        }
    }
}
