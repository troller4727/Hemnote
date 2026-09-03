import XCTest
@testable import SideNote

/// Vertical placement of the whole rail: where a normalized position puts the
/// tab stack, what a drag turns into, and the reorder arithmetic that replaced
/// the `List` row drag.
final class RailPositionTests: XCTestCase {
    private let display = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let inset = PanelGeometry.verticalInset
    private var pitch: CGFloat { PanelGeometry.tabPitch }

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
        position: Double = 0,
        cardHeight: CGFloat = 300
    ) -> PanelGeometry {
        PanelGeometry(
            side: side,
            screen: screen ?? ScreenSnapshot(frame: display),
            cardWidth: 285,
            cardHeight: cardHeight,
            noteCount: noteCount,
            railPosition: position
        )
    }

    private var screens: [ScreenSnapshot] {
        [ScreenSnapshot(frame: display), bottomDock, small]
    }

    // MARK: - Top, middle, bottom

    func testTheDefaultIsStillTheTop() {
        XCTAssertEqual(PanelGeometry.defaultRailPosition, 0)
        let g = geometry()
        XCTAssertEqual(g.railPosition, 0)
        XCTAssertEqual(g.railVisibleFrame.maxY, display.maxY - inset, "the default must not move the rail")
    }

    func testTopMiddleAndBottomLandWhereTheyShould() {
        let top = geometry(position: 0).railVisibleFrame
        let middle = geometry(position: 0.5).railVisibleFrame
        let bottom = geometry(position: 1).railVisibleFrame

        XCTAssertEqual(top.maxY, display.maxY - inset)
        XCTAssertEqual(bottom.minY, display.minY + inset)
        XCTAssertEqual(middle.midY, (top.midY + bottom.midY) / 2, accuracy: 0.001)
        XCTAssertEqual(top.size, middle.size)
        XCTAssertEqual(top.size, bottom.size)
    }

    func testTheRailMovesDownAsThePositionGrows() {
        var previous = CGFloat.greatestFiniteMagnitude
        for step in stride(from: 0.0, through: 1.0, by: 0.1) {
            let top = geometry(position: step).railVisibleFrame.maxY
            XCTAssertLessThan(top, previous, "position \(step) must sit below the one before it")
            previous = top
        }
    }

    func testTheHorizontalEdgeAndSizeAreUntouchedByThePosition() {
        for side in PanelSide.allCases {
            for position in [0.0, 0.4, 1.0] {
                let g = geometry(side, position: position)
                let visible = g.railVisibleFrame
                XCTAssertEqual(visible.width, PanelGeometry.railWidth)
                XCTAssertEqual(visible.height, pitch * 3)
                if side == .right {
                    XCTAssertEqual(visible.maxX, display.maxX)
                    XCTAssertEqual(g.railHiddenFrame.minX, display.maxX)
                } else {
                    XCTAssertEqual(visible.minX, display.minX)
                    XCTAssertEqual(g.railHiddenFrame.maxX, display.minX)
                }
                XCTAssertEqual(g.railHiddenFrame.origin.y, visible.origin.y, "the slide stays a pure translation")
            }
        }
    }

    func testLeftAndRightStillMirrorAtEveryPosition() {
        for position in [0.0, 0.25, 0.5, 1.0] {
            let left = geometry(.left, bottomDock, position: position).railVisibleFrame
            let right = geometry(.right, bottomDock, position: position).railVisibleFrame
            XCTAssertEqual(left.size, right.size)
            XCTAssertEqual(left.origin.y, right.origin.y)
            XCTAssertEqual(left.minX - display.minX, display.maxX - right.maxX)
        }
    }

    // MARK: - Clamping

    func testTheRailNeverLeavesTheUsableBox() {
        for screen in screens {
            for side in PanelSide.allCases {
                for count in [1, 3, 8] {
                    for position in [0.0, 0.33, 0.5, 0.87, 1.0] {
                        let g = geometry(side, screen, noteCount: count, position: position)
                        let frame = g.railVisibleFrame
                        XCTAssertGreaterThanOrEqual(
                            frame.minY,
                            screen.visibleFrame.minY + inset,
                            "\(count) tabs at \(position) fell off the bottom of \(screen.visibleFrame)"
                        )
                        XCTAssertLessThanOrEqual(frame.maxY, screen.visibleFrame.maxY - inset)
                    }
                }
            }
        }
    }

    func testAnOutOfRangeOrBrokenPositionIsClampedBeforeItReachesAFrame() {
        XCTAssertEqual(geometry(position: -3).railPosition, 0)
        XCTAssertEqual(geometry(position: 42).railPosition, 1)
        XCTAssertEqual(geometry(position: .nan).railPosition, PanelGeometry.defaultRailPosition)
        XCTAssertEqual(geometry(position: .infinity).railPosition, PanelGeometry.defaultRailPosition)
        XCTAssertEqual(geometry(position: -3).railVisibleFrame, geometry(position: 0).railVisibleFrame)
        XCTAssertEqual(geometry(position: 42).railVisibleFrame, geometry(position: 1).railVisibleFrame)
    }

    func testTabsThatFillTheHeightLeaveNoRoomToMove() {
        let many = Int(ceil((display.height - inset * 2) / pitch)) + 5
        let top = geometry(noteCount: many, position: 0)
        let bottom = geometry(noteCount: many, position: 1)
        XCTAssertEqual(top.railSlack, 0, "a full stack has nowhere to go")
        XCTAssertTrue(top.peekScrolls)
        XCTAssertEqual(top.railVisibleFrame, bottom.railVisibleFrame, "movement must degrade to zero, not overflow")
    }

    func testAFullScreenTallStackIsExactlyTheZeroSlackBoundary() {
        let exact = Int((display.height - inset * 2) / pitch)
        XCTAssertEqual(PanelGeometry.tabStackHeight(noteCount: exact), 800)
        XCTAssertEqual(geometry(noteCount: exact).railSlack, 76, "76 pt of room is still 76 pt of travel")
        XCTAssertGreaterThan(
            geometry(noteCount: exact, position: 0).railVisibleFrame.maxY,
            geometry(noteCount: exact, position: 1).railVisibleFrame.maxY
        )
    }

    // MARK: - Drag arithmetic

    func testDraggingDownIncreasesThePositionByTheFractionOfTheSlack() {
        let g = geometry(noteCount: 3)
        XCTAssertEqual(g.railSlack, 576)
        XCTAssertEqual(g.railPosition(draggedBy: 288, from: 0), 0.5, accuracy: 0.0001)
        XCTAssertEqual(g.railPosition(draggedBy: 576, from: 0), 1, accuracy: 0.0001)
        XCTAssertEqual(g.railPosition(draggedBy: -288, from: 1), 0.5, accuracy: 0.0001)
    }

    func testADragPastEitherEndStopsAtTheEnd() {
        let g = geometry(noteCount: 3)
        XCTAssertEqual(g.railPosition(draggedBy: 10_000, from: 0.5), 1)
        XCTAssertEqual(g.railPosition(draggedBy: -10_000, from: 0.5), 0)
    }

    func testADragWithNoSlackKeepsThePositionItStartedFrom() {
        let many = geometry(noteCount: 200, position: 0.4)
        XCTAssertEqual(many.railSlack, 0)
        XCTAssertEqual(many.railPosition(draggedBy: 400, from: 0.4), 0.4)
        XCTAssertEqual(many.railPosition(draggedBy: -400, from: 0.4), 0.4)
    }

    func testADragOfNothingLeavesThePositionAlone() {
        let g = geometry(noteCount: 3)
        XCTAssertEqual(g.railPosition(draggedBy: 0, from: 0.3), 0.3, accuracy: 0.0001)
    }

    /// The same physical drag has to travel further on a display with more free
    /// room, which is exactly what a normalized position buys.
    func testTheSameDragCoversTheSameFractionOnAnyDisplay() {
        for screen in screens {
            let g = geometry(.right, screen, noteCount: 2)
            let halfway = g.railPosition(draggedBy: g.railSlack / 2, from: 0)
            XCTAssertEqual(halfway, 0.5, accuracy: 0.0001)
        }
    }

    // MARK: - Surviving a display change

    func testAStoredPositionStaysProportionalOnADifferentDisplay() {
        for position in [0.0, 0.5, 1.0] {
            let big = geometry(.right, ScreenSnapshot(frame: display), position: position)
            let smallScreen = geometry(.right, small, position: position)
            XCTAssertNotEqual(big.railSlack, smallScreen.railSlack, "the two displays offer different travel")
            // The same stored fraction consumes the same fraction of each.
            XCTAssertEqual(consumedFraction(of: big), position, accuracy: 0.0001)
            XCTAssertEqual(consumedFraction(of: smallScreen), position, accuracy: 0.0001)
        }
    }

    func testABottomDockShrinksTheTravelWithoutChangingTheFraction() {
        let plain = geometry(.right, ScreenSnapshot(frame: display), position: 1)
        let docked = geometry(.right, bottomDock, position: 1)
        XCTAssertGreaterThan(plain.railSlack, docked.railSlack, "the Dock eats travel")
        XCTAssertEqual(docked.railVisibleFrame.minY, bottomDock.visibleFrame.minY + inset)
        XCTAssertEqual(plain.railVisibleFrame.minY, display.minY + inset)
    }

    /// How far down its own slack a geometry has actually moved the rail.
    private func consumedFraction(of g: PanelGeometry) -> Double {
        guard g.railSlack > 0 else { return 0 }
        let top = g.usableFrame.maxY - inset
        return Double((top - g.railVisibleFrame.maxY) / g.railSlack)
    }

    // MARK: - The rail's own layout

    /// `RailView` lays the tabs out as a `VStack` with `tabSpacing` between them
    /// and half a gap at each end. That has to add up to the height
    /// `PanelGeometry` sizes the window to, or the tabs and the card drift apart
    /// by half a gap per tab.
    func testTheTabStackLaysOutToExactlyTheWindowHeight() {
        for count in 1...10 {
            let laidOut = CGFloat(count) * PanelGeometry.tabHeight
                + CGFloat(count - 1) * PanelGeometry.tabSpacing
                + PanelGeometry.tabSpacing
            XCTAssertEqual(laidOut, PanelGeometry.tabStackHeight(noteCount: count), "\(count) tabs")
        }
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
