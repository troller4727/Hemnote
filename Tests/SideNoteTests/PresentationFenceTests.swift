import XCTest
@testable import SideNote

/// The dismiss animation's completion orders the panel out. A present that
/// starts before that completion runs must invalidate it, or a rapid
/// hide-then-reveal leaves the panel hidden with the state machine believing
/// it is visible.
final class PresentationFenceTests: XCTestCase {
    func testFirstTokenIsCurrent() {
        var fence = PresentationFence()
        let token = fence.next()
        XCTAssertTrue(fence.isCurrent(token))
    }

    func testANewPresentationInvalidatesAPendingDismissCompletion() {
        var fence = PresentationFence()
        let dismiss = fence.next()
        let present = fence.next()
        XCTAssertFalse(fence.isCurrent(dismiss), "the stale dismiss must not order the panel out")
        XCTAssertTrue(fence.isCurrent(present))
    }

    func testOnlyTheNewestTokenSurvivesARapidBurst() {
        var fence = PresentationFence()
        let tokens = (0..<5).map { _ in fence.next() }
        for stale in tokens.dropLast() {
            XCTAssertFalse(fence.isCurrent(stale))
        }
        XCTAssertTrue(fence.isCurrent(tokens.last!))
    }

    func testTokensAreMonotonicAndNeverReused() {
        var fence = PresentationFence()
        let tokens = (0..<20).map { _ in fence.next() }
        XCTAssertEqual(tokens, Array(1...20))
        XCTAssertEqual(Set(tokens).count, tokens.count)
    }

    func testAnUnissuedTokenIsNeverCurrent() {
        var fence = PresentationFence()
        _ = fence.next()
        XCTAssertFalse(fence.isCurrent(0))
        XCTAssertFalse(fence.isCurrent(99))
    }
}
