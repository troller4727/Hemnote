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

    /// The card for the tab at `index` under the default layout.
    private func card(_ g: PanelGeometry, _ index: Int) -> CGRect {
        g.cardVisibleFrame(tabPosition: g.defaultTabPosition(index: index))
    }

    private func hiddenCard(_ g: PanelGeometry, _ index: Int) -> CGRect {
        g.cardHiddenFrame(tabPosition: g.defaultTabPosition(index: index))
    }

    /// The tab window the card at `index` has to line up with.
    private func tab(_ g: PanelGeometry, _ index: Int) -> CGRect {
        g.tabVisibleFrame(position: g.defaultTabPosition(index: index))
    }

    // MARK: - Size

    func testTheCardKeepsItsCompactSizeInsteadOfFillingTheScreen() {
        for side in PanelSide.allCases {
            let g = geometry(side, noteCount: 5)
            let card = card(g, 0)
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
        let card = card(g, 0)
        XCTAssertEqual(card.height, g.availableHeight)
        XCTAssertEqual(card.maxY, bottomDock.visibleFrame.maxY - inset)
        XCTAssertEqual(card.minY, bottomDock.visibleFrame.minY + inset)
    }

    // MARK: - Alignment to the selected tab

    func testTheCardTopMeetsTheSelectedTabTop() {
        for side in PanelSide.allCases {
            let g = geometry(side, noteCount: 8)
            for index in 0..<4 {
                let card = card(g, index)
                XCTAssertEqual(
                    card.maxY,
                    tab(g, index).maxY,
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
                    card(g, 0).maxY,
                    tab(g, 0).maxY,
                    "the open card and its tab share a top edge"
                )
            }
        }
    }

    func testSelectingALowerTabMovesTheCardDownByOneTabPitch() {
        let g = geometry(.right, noteCount: 6)
        let first = card(g, 1)
        let second = card(g, 2)
        XCTAssertEqual(first.maxY - second.maxY, pitch)
        XCTAssertEqual(first.size, second.size)
    }

    // MARK: - Clamping

    func testACardForALowTabIsPushedBackInsideTheUsableFrame() {
        for screen in screens {
            for side in PanelSide.allCases {
                let g = geometry(side, screen, noteCount: 40)
                let card = card(g, 39)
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
                    let card = card(g, index)
                    XCTAssertGreaterThanOrEqual(card.minY, screen.visibleFrame.minY + inset)
                    XCTAssertLessThanOrEqual(card.maxY, screen.visibleFrame.maxY - inset)
                }
            }
        }
    }

    func testAnOutOfRangePositionIsClampedBeforeItReachesTheCard() {
        let g = geometry(.right, noteCount: 3)
        XCTAssertEqual(g.cardVisibleFrame(tabPosition: -5), g.cardVisibleFrame(tabPosition: 0))
        XCTAssertEqual(g.cardVisibleFrame(tabPosition: 99), g.cardVisibleFrame(tabPosition: 1))
        XCTAssertEqual(g.cardVisibleFrame(tabPosition: .nan), g.cardVisibleFrame(tabPosition: 0))
    }

    // MARK: - Note counts

    func testWithOneNoteTheCardSitsAtTheTopTabOnBothEdges() {
        for side in PanelSide.allCases {
            let g = geometry(side, noteCount: 1)
            let card = card(g, 0)
            XCTAssertEqual(card.maxY, tab(g, 0).maxY)
            XCTAssertEqual(tab(g, 0).height, PanelGeometry.tabHeight, "one note still peeks at one tab")
        }
    }

    /// No notes means no card is ever presented, but the math must stay sane
    /// rather than dividing by an empty stack.
    func testWithNoNotesTheGeometryStillProducesAValidCardRect() {
        let g = geometry(.right, noteCount: 0)
        XCTAssertFalse(g.hasPeekContent)
        let card = card(g, 0)
        XCTAssertEqual(card.height, cardHeight)
        XCTAssertEqual(card.maxY, tab(g, 0).maxY)
    }

    func testManyNotesStillPlaceEveryCardBesideTheTabColumn() {
        let g = geometry(.right, noteCount: 200)
        for index in [0, 5, 50, 199] {
            XCTAssertEqual(card(g, index).maxX, display.maxX - rail)
        }
    }

    // MARK: - Edges and mirroring

    func testTheCardAbutsItsTabOnBothEdges() {
        for side in PanelSide.allCases {
            let g = geometry(side, noteCount: 5)
            let card = card(g, 2)
            let rail = tab(g, 2)
            if side == .right {
                XCTAssertEqual(card.maxX, rail.minX, "the card meets its tab, with no gap")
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
                let left = card(geometry(.left, leftDock, noteCount: count), index)
                let right = card(geometry(.right, leftDock, noteCount: count), index)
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
                let visible = card(g, index)
                let hidden = hiddenCard(g, index)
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

    // MARK: - Following a moved tab

    /// The card is aligned to *one* tab, so it must land on that tab's top edge
    /// at every placement the tab can be dragged to, on both edges and every
    /// screen shape. A card no taller than a tab is short enough that the bottom
    /// clamp never has to lift it off its tab; that clamp has its own tests
    /// below.
    func testTheCardLandsOnItsTabAtEveryPlacement() {
        for screen in screens {
            for side in PanelSide.allCases {
                for position in [0.0, 0.17, 0.5, 0.83, 1.0] {
                    let g = geometry(side, screen, noteCount: 4, cardHeight: PanelGeometry.tabHeight)
                    XCTAssertEqual(
                        g.cardVisibleFrame(tabPosition: position).maxY,
                        g.tabVisibleFrame(position: position).maxY,
                        "a tab at \(position) on \(side) lost its card"
                    )
                }
            }
        }
    }

    /// Dragging one tab must not drag the card of a different note: the card
    /// frame is a function of the selected tab's placement alone.
    func testTheCardIgnoresEveryTabButTheSelectedOne() {
        let g = geometry(.right, noteCount: 4, cardHeight: PanelGeometry.tabHeight)
        let selected = g.defaultTabPosition(index: 1)
        let before = g.cardVisibleFrame(tabPosition: selected)
        // Whatever any other tab does, the same selected placement gives the
        // same card.
        XCTAssertEqual(g.cardVisibleFrame(tabPosition: selected), before)
        XCTAssertNotEqual(g.cardVisibleFrame(tabPosition: g.defaultTabPosition(index: 2)), before)
    }

    /// The default layout is the old whole-rail one, so the card still follows
    /// every tab of a rail placed anywhere on the edge.
    func testTheCardFollowsTheDefaultLayoutToEveryRailPlacement() {
        for screen in screens {
            for side in PanelSide.allCases {
                for position in [0.0, 0.5, 1.0] {
                    let g = geometry(side, screen, noteCount: 4, cardHeight: PanelGeometry.tabHeight, railPosition: position)
                    for index in 0..<4 {
                        XCTAssertEqual(
                            card(g, index).maxY,
                            tab(g, index).maxY,
                            "tab \(index) on \(side) at \(position) lost its card"
                        )
                    }
                }
            }
        }
    }

    func testMovingATabMovesItsOpenCardByTheSameAmount() {
        let top = geometry(.right, noteCount: 3, railPosition: 0)
        let bottom = geometry(.right, noteCount: 3, railPosition: 1)
        let railDrop = tab(top, 0).maxY - tab(bottom, 0).maxY
        let cardDrop = card(top, 0).maxY - card(bottom, 0).maxY
        XCTAssertGreaterThan(railDrop, 0)
        XCTAssertEqual(cardDrop, railDrop)
        XCTAssertEqual(card(top, 0).size, card(bottom, 0).size)
    }

    func testTheCardStaysInsideTheUsableFrameHoweverTheTabIsPlaced() {
        for screen in screens {
            for side in PanelSide.allCases {
                for position in [0.0, 0.25, 0.5, 0.75, 1.0] {
                    let g = geometry(side, screen, noteCount: 6, cardHeight: 500, railPosition: position)
                    for index in 0..<6 {
                        let card = card(g, index)
                        XCTAssertGreaterThanOrEqual(card.minY, screen.visibleFrame.minY + inset)
                        XCTAssertLessThanOrEqual(card.maxY, screen.visibleFrame.maxY - inset)
                    }
                }
            }
        }
    }

    /// A card taller than the room below a bottom-placed rail is pushed back up
    /// rather than hanging off the screen; it keeps its full height.
    func testATallCardOnABottomPlacedTabIsPushedUpNotShrunk() {
        let g = geometry(.right, noteCount: 2, cardHeight: 500, railPosition: 1)
        let card = card(g, 0)
        XCTAssertEqual(card.height, 500)
        XCTAssertGreaterThan(card.maxY, tab(g, 0).maxY, "the clamp lifted the card off its tab")
        XCTAssertEqual(card.minY, display.minY + inset)
    }

    func testAMovedTabDoesNotMoveTheCardSideways() {
        for side in PanelSide.allCases {
            for position in [0.0, 0.4, 1.0] {
                let g = geometry(side, noteCount: 3, railPosition: position)
                let card = card(g, 1)
                if side == .right {
                    XCTAssertEqual(card.maxX, display.maxX - rail)
                } else {
                    XCTAssertEqual(card.minX, display.minX + rail)
                }
                XCTAssertEqual(hiddenCard(g, 1).origin.y, card.origin.y)
                XCTAssertEqual(hiddenCard(g, 1).size, card.size)
            }
        }
    }

    /// Every window is shrink-wrapped, so together they cover far less of the
    /// screen than one window spanning their union would.
    func testTheShrinkWrappedWindowsCoverLessThanTheirBoundingUnion() {
        let g = geometry(.right, noteCount: 12)
        let frames = (0..<12).map { tab(g, $0) } + [card(g, 0)]
        let union = frames.dropFirst().reduce(frames[0]) { $0.union($1) }
        let painted = frames.reduce(0) { $0 + $1.width * $1.height }
        XCTAssertLessThan(
            painted,
            union.width * union.height,
            "a single union window would add a transparent region that swallows clicks"
        )
    }
}
