import XCTest
@testable import SideNote

/// Drives `EdgeMonitor` through its injected providers, so pointer
/// classification is tested without installing real event monitors.
@MainActor
final class EdgeMonitorTests: XCTestCase {
    private let primary = ScreenSnapshot(frame: CGRect(x: 0, y: 0, width: 1440, height: 900))
    private let neighbour = ScreenSnapshot(frame: CGRect(x: 1440, y: 0, width: 1920, height: 1080))

    private var monitor: EdgeMonitor!
    private var events: [PanelEvent] = []
    private var side: PanelSide = .right
    private var panelFrame: CGRect?
    private var panelWindowNumber: Int?

    override func setUp() {
        super.setUp()
        events = []
        side = .right
        panelFrame = nil
        panelWindowNumber = nil
        monitor = EdgeMonitor()
        let screens = [primary, neighbour]
        monitor.screensProvider = { screens }
        monitor.configurationProvider = { [unowned self] in
            EdgeMonitor.Configuration(side: self.side, triggerWidth: 6)
        }
        monitor.panelFramesProvider = { [unowned self] in self.panelFrame.map { [$0] } ?? [] }
        monitor.panelWindowNumbersProvider = { [unowned self] in self.panelWindowNumber.map { [$0] } ?? [] }
        monitor.onEvent = { [unowned self] in self.events.append($0) }
    }

    override func tearDown() {
        monitor = nil
        super.tearDown()
    }

    func testEnteringTheOuterEdgeEmitsATriggerAndRecordsTheDisplay() {
        monitor.update(for: CGPoint(x: neighbour.frame.maxX - 2, y: 400))
        XCTAssertEqual(events, [.pointerEnteredTriggerZone])
        XCTAssertEqual(monitor.triggeredScreen, neighbour)
    }

    func testInternalEdgeBetweenDisplaysNeverTriggers() {
        monitor.update(for: CGPoint(x: primary.frame.maxX - 2, y: 400))
        XCTAssertEqual(events, [], "already outside; no zone change, no event")
        XCTAssertNil(monitor.triggeredScreen)
    }

    func testLeavingTheEdgeEmitsExactlyOnce() {
        monitor.update(for: CGPoint(x: neighbour.frame.maxX - 2, y: 400))
        monitor.update(for: CGPoint(x: primary.frame.maxX - 2, y: 400))
        XCTAssertEqual(events, [.pointerEnteredTriggerZone, .pointerLeftEverything])
    }

    func testEventsFireOnlyWhenTheZoneChanges() {
        let inZone = CGPoint(x: neighbour.frame.maxX - 2, y: 400)
        monitor.update(for: inZone)
        monitor.update(for: CGPoint(x: neighbour.frame.maxX - 3, y: 700))
        XCTAssertEqual(events, [.pointerEnteredTriggerZone], "staying in the zone must not restart timers")

        monitor.update(for: CGPoint(x: 700, y: 400))
        monitor.update(for: CGPoint(x: 720, y: 420))
        XCTAssertEqual(events, [.pointerEnteredTriggerZone, .pointerLeftEverything])
    }

    func testPointerOverTheVisiblePanelReportsThePanelZone() {
        panelFrame = CGRect(x: 3000, y: 100, width: 426, height: 800)
        monitor.update(for: CGPoint(x: 3100, y: 400))
        XCTAssertEqual(events, [.pointerEnteredPanel])
    }

    func testThePanelWinsOverAnOverlappingTriggerZone() {
        panelFrame = CGRect(x: neighbour.frame.maxX - 426, y: 100, width: 426, height: 800)
        monitor.update(for: CGPoint(x: neighbour.frame.maxX - 2, y: 400))
        XCTAssertEqual(events, [.pointerEnteredPanel])
    }

    func testChangingSideMovesTheLiveTriggerZone() {
        let leftEdge = CGPoint(x: primary.frame.minX + 1, y: 400)
        monitor.update(for: leftEdge)
        XCTAssertEqual(events, [], "the right-side setting ignores the left edge")

        side = .left
        monitor.update(for: leftEdge)
        XCTAssertEqual(events, [.pointerEnteredTriggerZone], "the new side is live immediately")
        XCTAssertEqual(monitor.triggeredScreen, primary)
    }

    func testMonitorStartsIdle() {
        XCTAssertFalse(monitor.isRunning)
    }
}

// MARK: - Outside-click classification

/// Geometry taken from the live repro: SideNote's Settings window opened on
/// top of the visible panel, and a real click inside Settings was suppressed
/// because the screen point also fell inside the panel's frame.
extension EdgeMonitorTests {
    private var overlappingPanelFrame: CGRect {
        CGRect(x: 1328, y: -1038, width: 426, height: 1026)
    }

    private var pointInsideBothWindows: CGPoint {
        CGPoint(x: 1500, y: -700)
    }

    private static let panelWindow = 4271
    private static let settingsWindow = 4318

    private func withVisiblePanel() {
        panelFrame = overlappingPanelFrame
        panelWindowNumber = Self.panelWindow
    }

    func testClickInAnOverlappingSideNoteWindowHidesThePanel() {
        withVisiblePanel()
        XCTAssertTrue(
            overlappingPanelFrame.contains(pointInsideBothWindows),
            "precondition: the click point really is inside the panel's frame"
        )
        monitor.handleClick(origin: .localWindow(Self.settingsWindow), at: pointInsideBothWindows)
        XCTAssertEqual(
            events,
            [.clickedOutside],
            "a click delivered to Settings is outside the panel however much the frames overlap"
        )
    }

    func testClickDeliveredToThePanelWindowIsInside() {
        withVisiblePanel()
        monitor.handleClick(origin: .localWindow(Self.panelWindow), at: pointInsideBothWindows)
        XCTAssertEqual(events, [], "typing or picking a tab must never schedule a hide")
    }

    func testClickInThePanelWindowIsInsideEvenWhileItsFrameLagsMidAnimation() {
        withVisiblePanel()
        // The animator's frame can trail the presented position; the window the
        // event was delivered to is the authority.
        monitor.handleClick(origin: .localWindow(Self.panelWindow), at: CGPoint(x: 10, y: 10))
        XCTAssertEqual(events, [])
    }

    func testClickInAMenuOrWindowlessLocalEventIsOutside() {
        withVisiblePanel()
        monitor.handleClick(origin: .localWindow(0), at: pointInsideBothWindows)
        XCTAssertEqual(events, [.clickedOutside])
    }

    func testLocalClickWhileThePanelIsHiddenIsOutside() {
        panelFrame = nil
        panelWindowNumber = nil
        monitor.handleClick(origin: .localWindow(Self.settingsWindow), at: pointInsideBothWindows)
        XCTAssertEqual(events, [.clickedOutside])
    }

    func testLocalClickIsNeverInsideWhenNoPanelWindowIsKnown() {
        panelFrame = overlappingPanelFrame
        panelWindowNumber = nil
        monitor.handleClick(origin: .localWindow(Self.panelWindow), at: pointInsideBothWindows)
        XCTAssertEqual(events, [.clickedOutside], "a frame alone must not vouch for a window")
    }

    // MARK: Clicks from other applications

    func testAnotherAppsClickOverThePanelIsTreatedConservatively() {
        withVisiblePanel()
        monitor.handleClick(origin: .otherApplication, at: pointInsideBothWindows)
        XCTAssertEqual(events, [], "window identity is unavailable, so do not hide on an overlap")
    }

    func testAnotherAppsClickAwayFromThePanelHidesIt() {
        withVisiblePanel()
        monitor.handleClick(origin: .otherApplication, at: CGPoint(x: 200, y: -700))
        XCTAssertEqual(events, [.clickedOutside])
    }

    func testAnotherAppsClickJustOutsideThePanelEdgeHidesIt() {
        withVisiblePanel()
        monitor.handleClick(origin: .otherApplication, at: CGPoint(x: 1327, y: -700))
        XCTAssertEqual(events, [.clickedOutside])
    }

    func testAnotherAppsClickWhileThePanelIsHiddenIsOutside() {
        panelFrame = nil
        panelWindowNumber = nil
        monitor.handleClick(origin: .otherApplication, at: CGPoint(x: 700, y: 400))
        XCTAssertEqual(events, [.clickedOutside])
    }

    func testOutsideClicksAreNotDeduplicatedLikePointerZones() {
        withVisiblePanel()
        monitor.handleClick(origin: .localWindow(Self.settingsWindow), at: pointInsideBothWindows)
        monitor.handleClick(origin: .localWindow(Self.settingsWindow), at: pointInsideBothWindows)
        XCTAssertEqual(events, [.clickedOutside, .clickedOutside])
    }
}
