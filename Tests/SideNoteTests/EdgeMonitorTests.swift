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

    override func setUp() {
        super.setUp()
        events = []
        side = .right
        panelFrame = nil
        monitor = EdgeMonitor()
        let screens = [primary, neighbour]
        monitor.screensProvider = { screens }
        monitor.configurationProvider = { [unowned self] in
            EdgeMonitor.Configuration(side: self.side, triggerWidth: 6)
        }
        monitor.panelFrameProvider = { [unowned self] in self.panelFrame }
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

extension EdgeMonitorTests {
    func testClickInsideTheVisiblePanelIsNotAnOutsideClick() {
        panelFrame = CGRect(x: 3000, y: 100, width: 426, height: 800)
        monitor.handleClick(at: CGPoint(x: 3100, y: 400))
        XCTAssertEqual(events, [], "typing or picking a tab must never schedule a hide")
    }

    func testClickInAnotherSideNoteWindowCountsAsOutside() {
        // The Settings window is ours but is not the panel; before the local
        // click monitor existed this click was invisible to the state machine.
        panelFrame = CGRect(x: 3000, y: 100, width: 426, height: 800)
        monitor.handleClick(at: CGPoint(x: 800, y: 400))
        XCTAssertEqual(events, [.clickedOutside])
    }

    func testClickJustOutsideThePanelEdgeCountsAsOutside() {
        panelFrame = CGRect(x: 3000, y: 100, width: 426, height: 800)
        monitor.handleClick(at: CGPoint(x: 2999, y: 400))
        XCTAssertEqual(events, [.clickedOutside])
    }

    func testClickWhileThePanelIsHiddenIsReportedAsOutside() {
        panelFrame = nil
        monitor.handleClick(at: CGPoint(x: 700, y: 400))
        XCTAssertEqual(events, [.clickedOutside])
    }

    func testOutsideClicksAreNotDeduplicatedLikePointerZones() {
        panelFrame = CGRect(x: 3000, y: 100, width: 426, height: 800)
        monitor.handleClick(at: CGPoint(x: 800, y: 400))
        monitor.handleClick(at: CGPoint(x: 810, y: 410))
        XCTAssertEqual(events, [.clickedOutside, .clickedOutside])
    }
}
