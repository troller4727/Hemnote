import XCTest
@testable import SideNote

/// The compact card: aligned to the selected tab, clamped inside the visible
/// screen, mirrored across both edges, and never full height.
final class PanelCardGeometryTests: XCTestCase {
    private let display = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let cardWidth: CGFloat = 285
    private let cardHeight: CGFloat = 300
    private let rail = PanelGeometry.railWidth
    private let inset = PanelGeometry.verticalInset
    private var pitch: CGFloat { PanelGeometry.tabPitch }

    private var bottomDock: ScreenSnapshot {
        ScreenSnapshot(
            frame: display,
            visibleFrame: CGRect(x: 0, y: 70, width: 1440, height: 805)
        )
    }

    private var leftDock: ScreenSnapshot {
        ScreenSnapshot(
            frame: display,
            visibleFrame: CGRect(x: 79, y: 0, width: 1361, height: 875)
        )
    }

    private func geometry(
        _ side: PanelSide,
        _ screen: ScreenSnapshot? = nil,
        noteCount: Int,
        cardHeight: CGFloat? = nil,
        railPosition: Double = 0
    ) -> PanelGeometry {
        PanelGeometry(
            side: side,
            screen: screen ?? ScreenSnapshot(frame: display),
            cardWidth: cardWidth,
            cardHeight: cardHeight ?? self.cardHeight,
            noteCount: noteCount,
            railPosition: railPosition
        )
    }

    private var screens: [ScreenSnapshot] {
        [ScreenSnapshot(frame: display), bottomDock, leftDock]
    }

    // MARK: - Size

    func testTheCardKeepsItsCompactSizeInsteadOfFillingTheScreen() {
        for side in PanelSide.allCases {
            let g = geometry(side, noteCount: 5)
            let card = g.cardVisibleFrame(selectedIndex: 0)
            XCTAssertEqual(card.width, cardWidth)
            XCTAssertEqual(card.height, cardHeight)
            XCTAssertLessThan(card.height, g.availableHeight, "the card is not a full-height editor")
        }
    }

    @MainActor
    func testTheDefaultCardIsCompactOnBothAxes() {
        let width = AppSettings.defaultPanelWidth
        let height = AppSettings.defaultCardHeight
        XCTAssertTrue((280.0...320.0).contains(width), "default card width \(width) is not compact")
        XCTAssertTrue((280.0...320.0).contains(height), "default card height \(height) is not compact")
    }

    func testACardTallerThanTheScreenIsCappedToTheUsableBox() {
        let g = geometry(.right, bottomDock, noteCount: 3, cardHeight: 5_000)
        let card = g.cardVisibleFrame(selectedIndex: 0)
        XCTAssertEqual(card.height, g.availableHeight)
        XCTAssertEqual(card.maxY, bottomDock.visibleFrame.maxY - inset)
        XCTAssertEqual(card.minY, bottomDock.visibleFrame.minY + inset)
    }

    // MARK: - Alignment to the selected tab

    func testTheCardTopMeetsTheSelectedTabTop() {
        for side in PanelSide.allCases {
            let g = geometry(side, noteCount: 8)
            for index in 0..<4 {
                let card = g.cardVisibleFrame(selectedIndex: index)
                XCTAssertEqual(
                    card.maxY,
                    g.railTopY - CGFloat(index) * pitch,
                    "card for tab \(index) on \(side) must start at that tab"
                )
            }
        }
    }

    func testTheFirstTabsCardStartsAtTheTopOfTheTabStack() {
        for screen in screens {
            for side in PanelSide.allCases {
                let g = geometry(side, screen, noteCount: 4)
                XCTAssertEqual(
                    g.cardVisibleFrame(selectedIndex: 0).maxY,
                    g.railVisibleFrame.maxY,
                    "the open card and the tab stack share a top edge"
                )
            }
        }
    }

    func testSelectingALowerTabMovesTheCardDownByOneTabPitch() {
        let g = geometry(.right, noteCount: 6)
        let first = g.cardVisibleFrame(selectedIndex: 1)
        let second = g.cardVisibleFrame(selectedIndex: 2)
        XCTAssertEqual(first.maxY - second.maxY, pitch)
        XCTAssertEqual(first.size, second.size)
    }

    // MARK: - Clamping

    func testACardForALowTabIsPushedBackInsideTheUsableFrame() {
        for screen in screens {
            for side in PanelSide.allCases {
                let g = geometry(side, screen, noteCount: 40)
                let card = g.cardVisibleFrame(selectedIndex: 39)
                XCTAssertGreaterThanOrEqual(
                    card.minY,
                    screen.visibleFrame.minY + inset,
                    "the card must not run off the bottom of \(screen.visibleFrame)"
                )
                XCTAssertLessThanOrEqual(card.maxY, screen.visibleFrame.maxY - inset)
                XCTAssertEqual(card.height, cardHeight, "clamping moves the card, it does not shrink it")
            }
        }
    }

    func testEveryTabsCardStaysInsideTheUsableFrameOnBothEdges() {
        for screen in screens {
            for side in PanelSide.allCases {
                let g = geometry(side, screen, noteCount: 60)
                for index in 0..<60 {
                    let card = g.cardVisibleFrame(selectedIndex: index)
                    XCTAssertGreaterThanOrEqual(card.minY, screen.visibleFrame.minY + inset)
                    XCTAssertLessThanOrEqual(card.maxY, screen.visibleFrame.maxY - inset)
                }
            }
        }
    }

    func testAnOutOfRangeIndexIsClampedToTheTabsThatExist() {
        let g = geometry(.right, noteCount: 3)
        XCTAssertEqual(g.cardVisibleFrame(selectedIndex: -5), g.cardVisibleFrame(selectedIndex: 0))
        XCTAssertEqual(g.cardVisibleFrame(selectedIndex: 99), g.cardVisibleFrame(selectedIndex: 2))
    }

    // MARK: - Note counts

    func testWithOneNoteTheCardSitsAtTheTopTabOnBothEdges() {
        for side in PanelSide.allCases {
            let g = geometry(side, noteCount: 1)
            let card = g.cardVisibleFrame(selectedIndex: 0)
            XCTAssertEqual(card.maxY, g.railTopY)
            XCTAssertEqual(g.railVisibleFrame.height, pitch, "one note still peeks at one tab")
        }
    }

    /// No notes means no card is ever presented, but the math must stay sane
    /// rather than dividing by an empty stack.
    func testWithNoNotesTheGeometryStillProducesAValidCardRect() {
        let g = geometry(.right, noteCount: 0)
        XCTAssertFalse(g.hasPeekContent)
        let card = g.cardVisibleFrame(selectedIndex: 0)
        XCTAssertEqual(card.height, cardHeight)
        XCTAssertEqual(card.maxY, g.railTopY)
    }

    func testManyNotesStillPlaceEveryCardBesideTheRail() {
        let g = geometry(.right, noteCount: 200)
        for index in [0, 5, 50, 199] {
            XCTAssertEqual(g.cardVisibleFrame(selectedIndex: index).maxX, display.maxX - rail)
        }
    }

    // MARK: - Edges and mirroring

    func testTheCardAbutsTheRailOnBothEdges() {
        for side in PanelSide.allCases {
            let g = geometry(side, noteCount: 5)
            let card = g.cardVisibleFrame(selectedIndex: 2)
            let rail = g.railVisibleFrame
            if side == .right {
                XCTAssertEqual(card.maxX, rail.minX, "the card meets the tab column, with no gap")
                XCTAssertEqual(card.minX, display.maxX - self.rail - cardWidth)
            } else {
                XCTAssertEqual(card.minX, rail.maxX)
                XCTAssertEqual(card.maxX, display.minX + self.rail + cardWidth)
            }
        }
    }

    func testCardsMirrorAcrossSides() {
        for count in [1, 5, 200] {
            for index in [0, 1, count - 1] {
                let left = geometry(.left, leftDock, noteCount: count).cardVisibleFrame(selectedIndex: index)
                let right = geometry(.right, leftDock, noteCount: count).cardVisibleFrame(selectedIndex: index)
                XCTAssertEqual(left.size, right.size)
                XCTAssertEqual(left.origin.y, right.origin.y)
                XCTAssertEqual(left.minX - display.minX, display.maxX - right.maxX)
            }
        }
    }

    func testTheHiddenCardIsFullyOutsideTheEdgeAndAPureTranslation() {
        for side in PanelSide.allCases {
            let g = geometry(side, noteCount: 6)
            for index in [0, 3, 5] {
                let visible = g.cardVisibleFrame(selectedIndex: index)
                let hidden = g.cardHiddenFrame(selectedIndex: index)
                XCTAssertEqual(visible.size, hidden.size)
                XCTAssertEqual(visible.origin.y, hidden.origin.y)
                if side == .right {
                    XCTAssertEqual(hidden.minX, display.maxX, "a hidden card starts at the edge")
                } else {
                    XCTAssertEqual(hidden.maxX, display.minX, "a hidden card ends at the edge")
                }
            }
        }
    }

    // MARK: - Following a moved rail

    /// The card is aligned to its tab, so moving the rail must move the card by
    /// exactly the same amount - otherwise the open note detaches from its tab.
    /// A one-pitch card is short enough that the bottom clamp never has to lift
    /// it off its tab; that clamp has its own tests below.
    func testTheCardFollowsTheRailToEveryPlacement() {
        for screen in screens {
            for side in PanelSide.allCases {
                for position in [0.0, 0.5, 1.0] {
                    let g = geometry(side, screen, noteCount: 4, cardHeight: pitch, railPosition: position)
                    for index in 0..<4 {
                        XCTAssertEqual(
                            g.cardVisibleFrame(selectedIndex: index).maxY,
                            g.railVisibleFrame.maxY - CGFloat(index) * pitch,
                            "tab \(index) on \(side) at \(position) lost its card"
                        )
                    }
                }
            }
        }
    }

    func testMovingTheRailMovesTheOpenCardByTheSameAmount() {
        let top = geometry(.right, noteCount: 3, railPosition: 0)
        let bottom = geometry(.right, noteCount: 3, railPosition: 1)
        let railDrop = top.railVisibleFrame.maxY - bottom.railVisibleFrame.maxY
        let cardDrop = top.cardVisibleFrame(selectedIndex: 0).maxY - bottom.cardVisibleFrame(selectedIndex: 0).maxY
        XCTAssertGreaterThan(railDrop, 0)
        XCTAssertEqual(cardDrop, railDrop)
        XCTAssertEqual(top.cardVisibleFrame(selectedIndex: 0).size, bottom.cardVisibleFrame(selectedIndex: 0).size)
    }

    func testTheCardStaysInsideTheUsableFrameHoweverTheRailIsPlaced() {
        for screen in screens {
            for side in PanelSide.allCases {
                for position in [0.0, 0.25, 0.5, 0.75, 1.0] {
                    let g = geometry(side, screen, noteCount: 6, cardHeight: 500, railPosition: position)
                    for index in 0..<6 {
                        let card = g.cardVisibleFrame(selectedIndex: index)
                        XCTAssertGreaterThanOrEqual(card.minY, screen.visibleFrame.minY + inset)
                        XCTAssertLessThanOrEqual(card.maxY, screen.visibleFrame.maxY - inset)
                    }
                }
            }
        }
    }

    /// A card taller than the room below a bottom-placed rail is pushed back up
    /// rather than hanging off the screen; it keeps its full height.
    func testATallCardOnABottomPlacedRailIsPushedUpNotShrunk() {
        let g = geometry(.right, noteCount: 2, cardHeight: 500, railPosition: 1)
        let card = g.cardVisibleFrame(selectedIndex: 0)
        XCTAssertEqual(card.height, 500)
        XCTAssertGreaterThan(card.maxY, g.railVisibleFrame.maxY, "the clamp lifted the card off its tab")
        XCTAssertEqual(card.minY, display.minY + inset)
    }

    func testAMovedRailDoesNotMoveTheCardSideways() {
        for side in PanelSide.allCases {
            for position in [0.0, 0.4, 1.0] {
                let g = geometry(side, noteCount: 3, railPosition: position)
                let card = g.cardVisibleFrame(selectedIndex: 1)
                if side == .right {
                    XCTAssertEqual(card.maxX, display.maxX - rail)
                } else {
                    XCTAssertEqual(card.minX, display.minX + rail)
                }
                XCTAssertEqual(g.cardHiddenFrame(selectedIndex: 1).origin.y, card.origin.y)
                XCTAssertEqual(g.cardHiddenFrame(selectedIndex: 1).size, card.size)
            }
        }
    }

    /// The two windows are shrink-wrapped, so together they cover far less of
    /// the screen than one window spanning their union would.
    func testTheTwoWindowsCoverLessThanTheirBoundingUnion() {
        let g = geometry(.right, noteCount: 12)
        let rail = g.railVisibleFrame
        let card = g.cardVisibleFrame(selectedIndex: 0)
        let union = rail.union(card)
        let painted = rail.width * rail.height + card.width * card.height
        XCTAssertLessThan(
            painted,
            union.width * union.height,
            "a single union window would add a transparent region that swallows clicks"
        )
    }
}
