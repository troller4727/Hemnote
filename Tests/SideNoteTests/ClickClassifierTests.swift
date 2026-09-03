import XCTest
@testable import SideNote

/// The pure decision behind outside-click handling, isolated from monitors.
final class ClickClassifierTests: XCTestCase {
    private let panelFrame = CGRect(x: 1328, y: -1038, width: 426, height: 1026)
    private let panelWindow = 4271
    private let settingsWindow = 4318
    private let overlapPoint = CGPoint(x: 1500, y: -700)

    /// The common case: the panel is on screen with a known window number.
    private func classify(_ origin: ClickOrigin, at point: CGPoint? = nil) -> ClickClassification {
        ClickClassifier.classify(
            origin: origin,
            at: point ?? overlapPoint,
            panelWindowNumber: panelWindow,
            panelFrame: panelFrame
        )
    }

    func testWindowIdentityBeatsGeometryForOverlappingWindows() {
        XCTAssertTrue(panelFrame.contains(overlapPoint), "precondition: the frames really overlap here")
        XCTAssertEqual(classify(.localWindow(settingsWindow)), .outside)
        XCTAssertEqual(classify(.localWindow(panelWindow)), .insidePanel)
    }

    func testGeometryIsNotConsultedForAMatchingWindow() {
        XCTAssertEqual(
            classify(.localWindow(panelWindow), at: CGPoint(x: -9999, y: -9999)),
            .insidePanel
        )
    }

    func testGeometryIsNotConsultedForANonMatchingWindow() {
        XCTAssertEqual(
            classify(.localWindow(settingsWindow), at: CGPoint(x: -9999, y: -9999)),
            .outside
        )
    }

    func testAWindowlessLocalEventIsOutside() {
        XCTAssertEqual(classify(.localWindow(0)), .outside)
    }

    func testALocalClickIsNeverInsideWhenNoPanelWindowIsKnown() {
        XCTAssertEqual(
            ClickClassifier.classify(
                origin: .localWindow(panelWindow),
                at: overlapPoint,
                panelWindowNumber: nil,
                panelFrame: panelFrame
            ),
            .outside,
            "a frame alone must not vouch for a window"
        )
    }

    func testAZeroPanelWindowNumberNeverMatches() {
        XCTAssertEqual(
            ClickClassifier.classify(
                origin: .localWindow(0),
                at: overlapPoint,
                panelWindowNumber: 0,
                panelFrame: panelFrame
            ),
            .outside
        )
    }

    func testAnotherAppsClickFallsBackToGeometry() {
        XCTAssertEqual(classify(.otherApplication), .insidePanel)
        XCTAssertEqual(classify(.otherApplication, at: CGPoint(x: 200, y: -700)), .outside)
    }

    func testAnotherAppsClickIsOutsideWhenNoPanelIsOnScreen() {
        XCTAssertEqual(
            ClickClassifier.classify(
                origin: .otherApplication,
                at: overlapPoint,
                panelWindowNumber: nil,
                panelFrame: nil
            ),
            .outside
        )
    }
}
