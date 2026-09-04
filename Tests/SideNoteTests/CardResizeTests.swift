import XCTest
@testable import SideNote

/// The pure arithmetic behind the card's corner grip, and the frame it lands on.
///
/// The grip sits at the card's lower *inward* corner, which mirrors with the
/// panel side, so almost every claim here is asserted on both edges.
@MainActor
final class CardResizeTests: XCTestCase {
    private let widths = CGFloat(AppSettings.panelWidthRange.lowerBound)...CGFloat(AppSettings.panelWidthRange.upperBound)
    private let heights = CGFloat(AppSettings.cardHeightRange.lowerBound)...CGFloat(AppSettings.cardHeightRange.upperBound)
    private let start = CGSize(width: 300, height: 350)

    private func geometry(
        side: PanelSide,
        screen: ScreenSnapshot = ScreenSnapshot(frame: CGRect(x: 0, y: 0, width: 1440, height: 900))
    ) -> PanelGeometry {
        PanelGeometry(side: side, screen: screen, cardWidth: 300, cardHeight: 350, noteCount: 3)
    }

    private func resized(_ side: PanelSide, _ dx: CGFloat, _ dy: CGFloat) -> CGSize {
        geometry(side: side).resizedCard(
            from: start,
            byScreenDelta: CGSize(width: dx, height: dy),
            widthRange: widths,
            heightRange: heights
        )
    }

    // MARK: - Direction

    func testOnTheRightEdgeDraggingInwardWidensTheCard() {
        // Inward is leftward, which `NSEvent.mouseLocation` reports as -x.
        XCTAssertEqual(resized(.right, -40, 0).width, 340)
        XCTAssertEqual(resized(.right, 15, 0).width, 285, "and dragging outward narrows it")
    }

    func testOnTheLeftEdgeDraggingInwardWidensTheCard() {
        // Inward is rightward: the same gesture, mirrored.
        XCTAssertEqual(resized(.left, 40, 0).width, 340)
        XCTAssertEqual(resized(.left, -15, 0).width, 285, "and dragging outward narrows it")
    }

    func testDraggingDownHeightensTheCardOnBothEdges() {
        // Screen y grows upward, so a downward drag is -y.
        for side in PanelSide.allCases {
            XCTAssertEqual(resized(side, 0, -60).height, 410, "\(side)")
            XCTAssertEqual(resized(side, 0, 60).height, 290, "\(side)")
        }
    }

    func testTheTwoEdgesAreExactMirrorsOfEachOther() {
        for dx in stride(from: CGFloat(-200), through: 200, by: 50) {
            for dy in stride(from: CGFloat(-200), through: 200, by: 50) {
                XCTAssertEqual(resized(.left, dx, dy), resized(.right, -dx, dy))
            }
        }
    }

    func testAStationaryDragChangesNothing() {
        for side in PanelSide.allCases {
            XCTAssertEqual(resized(side, 0, 0), start, "\(side)")
        }
    }

    // MARK: - Clamping

    func testTheSettingsRangesAreTheOuterLimits() {
        for side in PanelSide.allCases {
            let huge = resized(side, side == .left ? 5000 : -5000, -5000)
            XCTAssertEqual(huge.width, widths.upperBound, "\(side)")
            XCTAssertEqual(huge.height, heights.upperBound, "\(side)")

            let tiny = resized(side, side == .left ? -5000 : 5000, 5000)
            XCTAssertEqual(tiny.width, widths.lowerBound, "\(side)")
            XCTAssertEqual(tiny.height, heights.lowerBound, "\(side)")
        }
    }

    func testTheScreenCapsTheCardBelowTheSettingsMaximum() {
        // A small display: the usable box is shorter than the 700 pt maximum and
        // the room beside the tab column is narrower than the 600 pt one.
        let small = ScreenSnapshot(frame: CGRect(x: 0, y: 0, width: 420, height: 500))
        for side in PanelSide.allCases {
            let grown = geometry(side: side, screen: small).resizedCard(
                from: start,
                byScreenDelta: CGSize(width: side == .left ? 5000 : -5000, height: -5000),
                widthRange: widths,
                heightRange: heights
            )
            XCTAssertEqual(grown.width, 420 - PanelGeometry.railWidth, "\(side)")
            XCTAssertLessThan(grown.height, heights.upperBound, "\(side)")
            XCTAssertEqual(grown.height, geometry(side: side, screen: small).availableHeight, "\(side)")
        }
    }

    func testADisplayTooSmallForTheMinimumCardCollapsesRatherThanInverts() {
        // The range must stay valid: an inverted `lower...upper` traps.
        let sliver = ScreenSnapshot(frame: CGRect(x: 0, y: 0, width: 120, height: 90))
        for side in PanelSide.allCases {
            let limits = geometry(side: side, screen: sliver)
                .cardLimits(widthRange: widths, heightRange: heights)
            XCTAssertLessThanOrEqual(limits.width.lowerBound, limits.width.upperBound, "\(side)")
            XCTAssertLessThanOrEqual(limits.height.lowerBound, limits.height.upperBound, "\(side)")
            XCTAssertGreaterThan(limits.width.upperBound, 0, "\(side)")
            XCTAssertGreaterThan(limits.height.upperBound, 0, "\(side)")

            let resized = geometry(side: side, screen: sliver).resizedCard(
                from: start,
                byScreenDelta: CGSize(width: -30, height: -30),
                widthRange: widths,
                heightRange: heights
            )
            XCTAssertLessThanOrEqual(resized.width, 120 - PanelGeometry.railWidth, "\(side)")
        }
    }

    func testABrokenDragDistanceCannotProduceAnInvalidSize() {
        for delta in [CGFloat.nan, .infinity, -.infinity] {
            for side in PanelSide.allCases {
                let size = resized(side, delta, delta)
                XCTAssertTrue(size.width.isFinite && size.height.isFinite, "\(delta) \(side)")
                XCTAssertGreaterThanOrEqual(size.width, widths.lowerBound)
                XCTAssertGreaterThanOrEqual(size.height, heights.lowerBound)
            }
        }
    }

    func testResizingIsPureAndRepeatable() {
        XCTAssertEqual(resized(.right, -33, -77), resized(.right, -33, -77))
    }

    // MARK: - The frame the resized card lands on

    /// The card is nailed to the screen edge and to its tab's top. Resizing must
    /// move only the inward and lower edges.
    func testResizingKeepsTheCardOnItsEdgeAndOnItsTab() {
        for side in PanelSide.allCases {
            let before = geometry(side: side)
            let after = PanelGeometry(
                side: side,
                screen: before.screen,
                cardWidth: 420,
                cardHeight: 350,
                noteCount: 3
            )
            let a = before.cardVisibleFrame(tabPosition: 0.2)
            let b = after.cardVisibleFrame(tabPosition: 0.2)
            XCTAssertEqual(a.maxY, b.maxY, "the card's top still meets its tab")
            switch side {
            case .right:
                XCTAssertEqual(a.maxX, b.maxX, accuracy: 0.0001, "the outer edge is nailed to the screen")
                XCTAssertLessThan(b.minX, a.minX, "a wider card grows inward")
            case .left:
                XCTAssertEqual(a.minX, b.minX, accuracy: 0.0001, "the outer edge is nailed to the screen")
                XCTAssertGreaterThan(b.maxX, a.maxX, "a wider card grows inward")
            }
        }
    }

    func testAResizedCardStillStaysInsideTheUsableFrame() {
        let screens = [
            ScreenSnapshot(frame: CGRect(x: 0, y: 0, width: 1440, height: 900)),
            ScreenSnapshot(
                frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
                visibleFrame: CGRect(x: 0, y: 70, width: 1440, height: 800)
            )
        ]
        for screen in screens {
            for side in PanelSide.allCases {
                for position in [0.0, 0.5, 1.0] {
                    let base = geometry(side: side, screen: screen)
                    let size = base.resizedCard(
                        from: start,
                        byScreenDelta: CGSize(width: side == .left ? 900 : -900, height: -900),
                        widthRange: widths,
                        heightRange: heights
                    )
                    let frame = PanelGeometry(
                        side: side,
                        screen: screen,
                        cardWidth: size.width,
                        cardHeight: size.height,
                        noteCount: 3
                    ).cardVisibleFrame(tabPosition: position)
                    XCTAssertTrue(
                        screen.visibleFrame.insetBy(dx: -0.001, dy: -0.001).contains(frame),
                        "\(side) at \(position) produced \(frame)"
                    )
                }
            }
        }
    }
}
