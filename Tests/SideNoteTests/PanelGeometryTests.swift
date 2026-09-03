import XCTest
@testable import SideNote

final class PanelGeometryTests: XCTestCase {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let panelWidth: CGFloat = 380
    private let rail = PanelGeometry.railWidth
    private let inset = PanelGeometry.verticalInset

    private func geometry(_ side: PanelSide, screen: CGRect? = nil) -> PanelGeometry {
        PanelGeometry(side: side, screenFrame: screen ?? self.screen, panelWidth: panelWidth)
    }

    func testWidthsCoverRailOnlyAndRailPlusPanel() {
        XCTAssertEqual(geometry(.right).width(expanded: false), rail)
        XCTAssertEqual(geometry(.right).width(expanded: true), rail + panelWidth)
    }

    func testRightVisibleFramesHugTheRightEdge() {
        let g = geometry(.right)
        XCTAssertEqual(g.visibleFrame(expanded: false).maxX, screen.maxX)
        XCTAssertEqual(g.visibleFrame(expanded: false).minX, screen.maxX - rail)
        XCTAssertEqual(g.visibleFrame(expanded: true).minX, screen.maxX - rail - panelWidth)
        XCTAssertEqual(g.visibleFrame(expanded: true).maxX, screen.maxX)
    }

    func testLeftVisibleFramesHugTheLeftEdge() {
        let g = geometry(.left)
        XCTAssertEqual(g.visibleFrame(expanded: false).minX, screen.minX)
        XCTAssertEqual(g.visibleFrame(expanded: false).maxX, screen.minX + rail)
        XCTAssertEqual(g.visibleFrame(expanded: true).minX, screen.minX)
        XCTAssertEqual(g.visibleFrame(expanded: true).maxX, screen.minX + rail + panelWidth)
    }

    func testHiddenFramesSitFullyOutsideTheEdge() {
        for expanded in [false, true] {
            let right = geometry(.right).hiddenFrame(expanded: expanded)
            XCTAssertEqual(right.minX, screen.maxX, "right hidden must start at the edge")
            XCTAssertGreaterThanOrEqual(right.minX, screen.maxX)

            let left = geometry(.left).hiddenFrame(expanded: expanded)
            XCTAssertEqual(left.maxX, screen.minX, "left hidden must end at the edge")
            XCTAssertLessThanOrEqual(left.maxX, screen.minX)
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
        XCTAssertEqual(left.minX - screen.minX, screen.maxX - right.maxX)
        XCTAssertEqual(left.size, right.size)
        XCTAssertEqual(left.origin.y, right.origin.y)
    }

    func testVerticalPlacementStaysInsideTheUsableFrame() {
        let usable = CGRect(x: 0, y: 25, width: 1440, height: 830)
        let frame = geometry(.right, screen: usable).visibleFrame(expanded: true)
        XCTAssertEqual(frame.minY, usable.minY + inset)
        XCTAssertEqual(frame.maxY, usable.maxY - inset)
        XCTAssertTrue(usable.contains(CGRect(x: frame.minX, y: frame.minY, width: 1, height: frame.height)))
    }

    func testVerticalInsetNeverCollapsesAShortScreen() {
        let tiny = CGRect(x: 0, y: 0, width: 400, height: 10)
        let frame = geometry(.left, screen: tiny).visibleFrame(expanded: false)
        XCTAssertGreaterThan(frame.height, 0)
    }

    func testSecondDisplayOffsetIsRespected() {
        let secondary = CGRect(x: 1440, y: 0, width: 1920, height: 1080)
        let frame = geometry(.right, screen: secondary).visibleFrame(expanded: true)
        XCTAssertEqual(frame.maxX, secondary.maxX)
    }
}
