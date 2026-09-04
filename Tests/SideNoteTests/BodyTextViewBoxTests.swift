import AppKit
import SwiftUI
import XCTest
@testable import SideNote

/// The bridge between the pure `MarkdownEditing` transform and the live
/// `NSTextView`. The transform itself is covered by `MarkdownEditingTests`;
/// this checks that the caret really lands where the transform asked.
@MainActor
final class BodyTextViewBoxTests: XCTestCase {
    private func makeBox(_ text: String, selection: NSRange) -> (BodyTextViewBox, NSTextView) {
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
        textView.isEditable = true
        textView.string = text
        textView.setSelectedRange(selection)
        let box = BodyTextViewBox()
        box.textView = textView
        return (box, textView)
    }

    func testInsertingBoldWrapsTheLiveSelection() {
        let (box, textView) = makeBox("hello world", selection: NSRange(location: 6, length: 5))
        XCTAssertEqual(box.insert(.bold), "hello **world**")
        XCTAssertEqual(textView.string, "hello **world**")
        XCTAssertEqual(textView.selectedRange(), NSRange(location: 8, length: 5))
    }

    func testInsertingAChecklistRewritesOnlyTheCaretsLine() {
        let (box, textView) = makeBox("one\ntwo", selection: NSRange(location: 5, length: 0))
        XCTAssertEqual(box.insert(.checklist), "one\n- [ ] two")
        XCTAssertEqual(textView.selectedRange(), NSRange(location: 11, length: 0))
    }

    func testInsertingALinkLeavesTheCaretInTheUrlSlot() {
        let (box, textView) = makeBox("docs", selection: NSRange(location: 0, length: 4))
        XCTAssertEqual(box.insert(.link), "[docs]()")
        XCTAssertEqual(textView.selectedRange(), NSRange(location: 7, length: 0))
    }

    /// The edit goes through the normal text-input path, not a raw storage
    /// swap, so ⌘Z still gets the user back to what they typed.
    func testInsertingIsUndoable() throws {
        let (box, textView) = makeBox("note", selection: NSRange(location: 0, length: 4))
        textView.allowsUndo = true
        // A text view takes its undo manager from its window, so it needs one.
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 200),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        defer { window.orderOut(nil) }
        window.contentView?.addSubview(textView)
        let undoManager = try XCTUnwrap(textView.undoManager)
        undoManager.removeAllActions()
        XCTAssertEqual(box.insert(.italic), "*note*")
        XCTAssertTrue(undoManager.canUndo, "the insertion registered no undo action")
        undoManager.undo()
        XCTAssertEqual(textView.string, "note")
    }

    func testInsertingDoesNothingWithoutAnEditor() {
        let box = BodyTextViewBox()
        XCTAssertNil(box.insert(.bold), "the footer must not raise before the card has an editor")
    }

    func testInsertingDoesNothingIntoAReadOnlyTextView() {
        let (box, textView) = makeBox("note", selection: NSRange(location: 0, length: 0))
        textView.isEditable = false
        XCTAssertNil(box.insert(.bold))
        XCTAssertEqual(textView.string, "note")
    }

    func testEveryInsertionSurvivesTheRoundTripThroughAppKit() {
        for insertion in MarkdownInsertion.allCases {
            let (box, textView) = makeBox("draft", selection: NSRange(location: 0, length: 5))
            let expected = MarkdownEditing.applying(insertion, to: "draft", selection: NSRange(location: 0, length: 5))
            XCTAssertEqual(box.insert(insertion), expected.text, "\(insertion)")
            XCTAssertEqual(textView.selectedRange(), expected.selection, "\(insertion)")
        }
    }
}

/// `MarkdownTextView` stays alive across tab switches to preserve focus. Its
/// delegate must nevertheless follow the newly selected note's binding.
@MainActor
final class MarkdownTextViewCoordinatorTests: XCTestCase {
    func testCoordinatorWritesToTheCurrentNotesBindingAfterATabSwitch() {
        var first = "first"
        var second = "second"
        let firstBinding = Binding(
            get: { first },
            set: { first = $0 }
        )
        let secondBinding = Binding(
            get: { second },
            set: { second = $0 }
        )
        let coordinator = MarkdownTextView.Coordinator(text: firstBinding)
        let textView = NSTextView()

        coordinator.update(text: secondBinding)
        textView.string = "typed in second note"
        coordinator.textDidChange(Notification(name: NSText.didChangeNotification, object: textView))

        XCTAssertEqual(first, "first", "the previously selected note must not be overwritten")
        XCTAssertEqual(second, "typed in second note")
    }
}
