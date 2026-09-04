import AppKit
import SwiftUI
import XCTest
@testable import SideNote

/// Switching tabs used to rebuild the editor, and the outgoing text view - still
/// the window's first responder until the transition finished - cleared the
/// focus the incoming one had just taken, so a tab click left nothing focused.
///
/// First-responder handoff does not settle inside a hosted unit test, so the
/// assertion here is on the cause rather than the symptom: one text view must
/// survive the selection change. Rebuilding it is what destroyed the focus. The
/// focus itself is checked at runtime, per `docs/VERIFICATION.md`.
@MainActor
final class NoteEditorFocusTests: XCTestCase {
    func testSwitchingNotesReusesTheSameBodyTextView() throws {
        let store = try NoteStore(inMemory: true)
        let suite = "focus-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = SideNoteController(settings: AppSettings(defaults: defaults), store: store)
        let first = try store.createNote(title: "A", body: "alpha")
        let second = try store.createNote(title: "B", body: "beta")
        controller.reload()

        let panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 600),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        defer { panel.orderOut(nil) }
        panel.contentView = NSHostingView(rootView: NoteCardHostView(controller: controller))
        panel.orderFrontRegardless()

        controller.select(first)
        let opened = try XCTUnwrap(bodyTextView(in: panel, showing: "alpha"), "the editor never rendered")
        XCTAssertGreaterThan(opened.bounds.width, 0, "the live editor must occupy visible horizontal space")
        XCTAssertGreaterThan(opened.bounds.height, 0, "the live editor must occupy visible vertical space")

        controller.select(second)
        let switched = try XCTUnwrap(bodyTextView(in: panel, showing: "beta"), "the editor never followed the tab")

        XCTAssertTrue(
            opened === switched,
            "a per-note view identity tears the focused text view down on every tab switch"
        )
    }

    /// Drives SwiftUI until the body editor shows `text`, then returns its text
    /// view. Polls a condition rather than sleeping a fixed amount, and gives up
    /// instead of hanging.
    private func bodyTextView(in panel: NSWindow, showing text: String) -> NSTextView? {
        for _ in 0..<250 {
            panel.contentView?.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
            if let view = Self.textViews(in: panel.contentView).first(where: { $0.string == text }) {
                return view
            }
        }
        return nil
    }

    private static func textViews(in view: NSView?) -> [NSTextView] {
        guard let view else { return [] }
        var found = (view as? NSTextView).map { [$0] } ?? []
        for sub in view.subviews { found += textViews(in: sub) }
        return found
    }
}
