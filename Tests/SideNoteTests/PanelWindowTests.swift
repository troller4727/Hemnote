import AppKit
import XCTest
@testable import SideNote

/// A borderless NSPanel refuses key status by default, which leaves the editor
/// unable to receive keystrokes after a tab click and reports no focused window
/// to accessibility clients.
final class PanelWindowTests: XCTestCase {
    private func makePanel() -> KeyablePanel {
        KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 600),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
    }

    func testBorderlessPanelCanStillBecomeKey() {
        XCTAssertTrue(makePanel().canBecomeKey)
    }

    func testPanelCanBecomeMainSoAccessibilityReportsAFocusedWindow() {
        XCTAssertTrue(makePanel().canBecomeMain)
    }

    func testPlainBorderlessPanelWouldNotBecomeKey() {
        let plain = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 600),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        XCTAssertFalse(plain.canBecomeKey, "this is the defect KeyablePanel exists to fix")
    }

    /// The override is only useful if AppKit actually grants key status.
    @MainActor
    func testMakeKeyActuallyGrantsKeyStatusToOurPanel() throws {
        // A nonactivating panel cannot make a background test host active.
        // Xcode's UI runner provides that premise; headless `xcodebuild` does
        // not, so skip instead of making the result depend on the frontmost app.
        guard NSApp.isActive else {
            throw XCTSkip("requires a foreground AppKit test host")
        }
        let panel = makePanel()
        defer { panel.orderOut(nil) }
        panel.contentView = NSTextView(frame: NSRect(x: 0, y: 0, width: 400, height: 600))
        panel.makeKeyAndOrderFront(nil)
        XCTAssertTrue(panel.isKeyWindow, "the editor cannot receive keystrokes without key status")
        XCTAssertNotNil(panel.firstResponder)
    }

    /// Click classification keys off this number, so it must be real and unique.
    @MainActor
    func testOnScreenPanelsHaveDistinctNonZeroWindowNumbers() {
        let panel = makePanel()
        let other = makePanel()
        defer {
            panel.orderOut(nil)
            other.orderOut(nil)
        }
        panel.orderFrontRegardless()
        other.orderFrontRegardless()
        XCTAssertGreaterThan(panel.windowNumber, 0)
        XCTAssertNotEqual(panel.windowNumber, other.windowNumber, "overlapping windows must be distinguishable")
    }

    func testPanelKeepsTheNonActivatingStyleSoPeekingDoesNotActivateTheApp() {
        XCTAssertTrue(makePanel().styleMask.contains(.nonactivatingPanel))
    }
}
