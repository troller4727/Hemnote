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
            panelWindowNumbers: [panelWindow],
            panelFrames: [panelFrame]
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
                panelWindowNumbers: [],
                panelFrames: [panelFrame]
            ),
            .outside,
            "a frame alone must not vouch for a window"
        )
    }

    /// The rail and the card are separate windows; a click in either is inside.
    func testEitherEdgeWindowCountsAsInside() {
        let cardWindow = 4290
        let cardFrame = CGRect(x: 1043, y: -400, width: 285, height: 300)
        for number in [panelWindow, cardWindow] {
            XCTAssertEqual(
                ClickClassifier.classify(
                    origin: .localWindow(number),
                    at: overlapPoint,
                    panelWindowNumbers: [panelWindow, cardWindow],
                    panelFrames: [panelFrame, cardFrame]
                ),
                .insidePanel
            )
        }
        XCTAssertEqual(
            ClickClassifier.classify(
                origin: .localWindow(settingsWindow),
                at: overlapPoint,
                panelWindowNumbers: [panelWindow, cardWindow],
                panelFrames: [panelFrame, cardFrame]
            ),
            .outside
        )
    }

    /// Another app's click falls back to geometry, and the card's own frame has
    /// to be part of that fallback.
    func testAnotherAppsClickOverTheCardIsInside() {
        let cardFrame = CGRect(x: 1043, y: -400, width: 285, height: 300)
        XCTAssertFalse(panelFrame.contains(CGPoint(x: 1100, y: -300)), "precondition: only the card covers this")
        XCTAssertEqual(
            ClickClassifier.classify(
                origin: .otherApplication,
                at: CGPoint(x: 1100, y: -300),
                panelWindowNumbers: [4271, 4290],
                panelFrames: [panelFrame, cardFrame]
            ),
            .insidePanel
        )
    }

    func testAZeroPanelWindowNumberNeverMatches() {
        XCTAssertEqual(
            ClickClassifier.classify(
                origin: .localWindow(0),
                at: overlapPoint,
                panelWindowNumbers: [0],
                panelFrames: [panelFrame]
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
                panelWindowNumbers: [],
                panelFrames: []
            ),
            .outside
        )
    }
}
