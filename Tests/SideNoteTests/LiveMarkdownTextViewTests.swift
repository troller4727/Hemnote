import AppKit
import SwiftUI
import XCTest
@testable import SideNote

/// The narrow AppKit half of the live Markdown body: applying the pure spans to
/// a real text storage, and turning a click into a checkbox toggle.
///
/// The span model itself is covered by `MarkdownStyleTests`; these are about the
/// things only a live `NSTextView` can be wrong about - the caret, the undo
/// stack, the typing attributes, and the model write.
@MainActor
final class LiveMarkdownTextViewTests: XCTestCase {
    private func makeTextView(_ text: String) -> LiveMarkdownTextView {
        let storage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: NSSize(width: 400, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layoutManager.addTextContainer(container)
        let textView = LiveMarkdownTextView(
            frame: NSRect(x: 0, y: 0, width: 400, height: 300),
            textContainer: container
        )
        textView.isEditable = true
        textView.allowsUndo = true
        textView.markdownInk = .labelColor
        textView.string = text
        textView.restyleMarkdown()
        return textView
    }

    private func font(_ textView: LiveMarkdownTextView, at index: Int) -> NSFont? {
        textView.textStorage?.attribute(.font, at: index, effectiveRange: nil) as? NSFont
    }

    private func traits(_ textView: LiveMarkdownTextView, at index: Int) -> NSFontDescriptor.SymbolicTraits {
        font(textView, at: index)?.fontDescriptor.symbolicTraits ?? []
    }

    // MARK: - The text stays the source

    func testStylingNeverChangesTheCharacters() {
        let source = "# 제목\n\n- [x] 완료 **굵게** `코드` [링크](https://x.test)\n\n> 인용\n\n---"
        let textView = makeTextView(source)
        XCTAssertEqual(textView.string, source)
        textView.restyleMarkdown()
        XCTAssertEqual(textView.string, source, "restyling twice must still leave the source verbatim")
    }

    func testRestylingAnEmptyDocumentIsHarmless() {
        let textView = makeTextView("")
        textView.restyleMarkdown()
        XCTAssertEqual(textView.string, "")
    }

    // MARK: - Attributes actually land

    func testAHeadingIsBiggerAndBold() throws {
        let textView = makeTextView("# Title\nplain")
        let heading = try XCTUnwrap(font(textView, at: 2))
        let plain = try XCTUnwrap(font(textView, at: 8))
        XCTAssertGreaterThan(heading.pointSize, plain.pointSize)
        XCTAssertTrue(traits(textView, at: 2).contains(.bold))
        XCTAssertEqual(plain.pointSize, MarkdownStyleApplier.baseSize)
    }

    func testTheHashItselfKeepsTheHeadingSizeButIsDimmed() throws {
        let textView = makeTextView("# Title")
        XCTAssertEqual(font(textView, at: 0)?.pointSize, font(textView, at: 2)?.pointSize)
        let hash = try XCTUnwrap(
            textView.textStorage?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        )
        let text = try XCTUnwrap(
            textView.textStorage?.attribute(.foregroundColor, at: 2, effectiveRange: nil) as? NSColor
        )
        XCTAssertNotEqual(hash, text, "a syntax marker must read as background")
    }

    func testBoldAndItalicLandOnTheirOwnRuns() {
        let textView = makeTextView("**b** *i* plain")
        XCTAssertTrue(traits(textView, at: 2).contains(.bold))
        XCTAssertTrue(traits(textView, at: 7).contains(.italic))
        XCTAssertTrue(traits(textView, at: 11).isEmpty)
    }

    func testCodeIsMonospacedAndKeepsAnEnclosingBoldWeight() throws {
        let textView = makeTextView("**a `c` b**")
        XCTAssertTrue(try XCTUnwrap(font(textView, at: 5)).fontName.lowercased().contains("mono"))
        XCTAssertTrue(traits(textView, at: 5).contains(.bold), "code inside bold must stay bold")
    }

    func testATaskMarkerIsGivenItsOwnPlate() throws {
        let textView = makeTextView("- [ ] milk")
        let plate = textView.textStorage?.attribute(.backgroundColor, at: 3, effectiveRange: nil) as? NSColor
        XCTAssertNotNil(plate, "the one clickable run has to read as a target")
        XCTAssertNil(textView.textStorage?.attribute(.backgroundColor, at: 7, effectiveRange: nil))
        XCTAssertTrue(traits(textView, at: 3).contains(.bold))
    }

    func testAFencedBlockIsMonospacedThroughout() throws {
        let textView = makeTextView("```\nlet x = 1\n```")
        XCTAssertTrue(try XCTUnwrap(font(textView, at: 6)).fontName.lowercased().contains("mono"))
    }

    /// Editing a heading back into a paragraph must take the heading look with
    /// it: the applier resets to base before it layers anything.
    func testStyleIsRemovedWhenTheSyntaxIsDeleted() throws {
        let textView = makeTextView("# Title")
        XCTAssertGreaterThan(try XCTUnwrap(font(textView, at: 2)).pointSize, MarkdownStyleApplier.baseSize)

        textView.textStorage?.replaceCharacters(in: NSRange(location: 0, length: 2), with: "")
        textView.restyleMarkdown()

        XCTAssertEqual(textView.string, "Title")
        XCTAssertEqual(font(textView, at: 0)?.pointSize, MarkdownStyleApplier.baseSize)
        XCTAssertTrue(traits(textView, at: 0).isEmpty)
        XCTAssertNil(textView.textStorage?.attribute(.backgroundColor, at: 0, effectiveRange: nil))
    }

    func testTheInkColourFollowsTheCardsPalette() throws {
        let textView = makeTextView("plain")
        textView.markdownInk = .systemRed
        textView.restyleMarkdown()
        XCTAssertEqual(
            textView.textStorage?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor,
            NSColor.systemRed
        )
    }

    // MARK: - What restyling must not disturb

    func testRestylingKeepsTheSelection() {
        let textView = makeTextView("# Title\n\n- [ ] milk")
        textView.setSelectedRange(NSRange(location: 2, length: 5))
        textView.restyleMarkdown()
        XCTAssertEqual(textView.selectedRange(), NSRange(location: 2, length: 5))
    }

    func testRestylingKeepsTheCaret() {
        let textView = makeTextView("**bold** tail")
        textView.setSelectedRange(NSRange(location: 9, length: 0))
        textView.restyleMarkdown()
        XCTAssertEqual(textView.selectedRange(), NSRange(location: 9, length: 0))
    }

    func testRestylingRegistersNoUndoAction() throws {
        let textView = makeTextView("# Title")
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        defer { window.orderOut(nil) }
        window.contentView?.addSubview(textView)
        let undoManager = try XCTUnwrap(textView.undoManager)
        undoManager.removeAllActions()

        textView.restyleMarkdown()

        XCTAssertFalse(undoManager.canUndo, "styling must never occupy a step of ⌘Z")
    }

    func testTypingAttributesGoBackToPlainAfterAHeading() throws {
        let textView = makeTextView("# Title")
        textView.setSelectedRange(NSRange(location: 7, length: 0))
        textView.restyleMarkdown()
        let typing = try XCTUnwrap(textView.typingAttributes[.font] as? NSFont)
        XCTAssertEqual(typing.pointSize, MarkdownStyleApplier.baseSize)
        XCTAssertTrue(typing.fontDescriptor.symbolicTraits.isEmpty)
    }

    /// A restyle in the middle of a Hangul composition would rewrite the marked
    /// text's own attributes and cancel it, so it must not happen at all.
    func testRestylingIsSkippedWhileAnInputMethodIsComposing() throws {
        let textView = makeTextView("")
        textView.setMarkedText("ㅎ", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 0, length: 0))
        XCTAssertTrue(textView.hasMarkedText())
        let before = textView.attributedString().copy() as? NSAttributedString

        textView.restyleMarkdown()

        XCTAssertEqual(textView.attributedString(), before)
        textView.unmarkText()
    }

    // MARK: - Toggling a box

    func testClickingAMarkerFlipsExactlyOneCharacter() {
        let textView = makeTextView("- [ ] 우유 사기\n- [ ] 우유 사기")
        XCTAssertTrue(clickMarker(in: textView, at: 3))
        XCTAssertEqual(textView.string, "- [x] 우유 사기\n- [ ] 우유 사기")
    }

    func testDuplicateItemsToggleIndependentlyInTheLiveView() {
        let textView = makeTextView("- [ ] call back\n- [ ] call back")
        XCTAssertTrue(clickMarker(in: textView, at: 19))
        XCTAssertEqual(textView.string, "- [ ] call back\n- [x] call back")
    }

    func testAToggleIsUndoable() throws {
        let textView = makeTextView("- [ ] milk")
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        defer { window.orderOut(nil) }
        window.contentView?.addSubview(textView)
        let undoManager = try XCTUnwrap(textView.undoManager)
        undoManager.removeAllActions()

        XCTAssertTrue(clickMarker(in: textView, at: 3))
        XCTAssertEqual(textView.string, "- [x] milk")
        XCTAssertTrue(undoManager.canUndo)
        undoManager.undo()
        XCTAssertEqual(textView.string, "- [ ] milk")
    }

    func testAToggleAutosavesOnceThroughTheOrdinaryTextChangePath() {
        let textView = makeTextView("- [ ] milk")
        let recorder = ChangeRecorder()
        textView.delegate = recorder
        defer { textView.delegate = nil }

        XCTAssertTrue(clickMarker(in: textView, at: 3))

        XCTAssertEqual(recorder.changes, ["- [x] milk"], "one change notification, not two and not zero")
    }

    func testAToggleIsRefusedOnAReadOnlyView() {
        let textView = makeTextView("- [ ] milk")
        textView.isEditable = false
        XCTAssertFalse(clickMarker(in: textView, at: 3))
        XCTAssertEqual(textView.string, "- [ ] milk")
    }

    func testAStaleMarkerOffsetWritesNothingInTheLiveView() {
        let textView = makeTextView("plain text here")
        XCTAssertFalse(clickMarker(in: textView, at: 3))
        XCTAssertEqual(textView.string, "plain text here")
    }

    /// `mouseDown` maps a point onto a character index and then calls
    /// `toggleTaskMarker(at:)`; the point mapping needs a real window and a real
    /// event, so it stays a runtime check, and every consequence of a hit is
    /// asserted here against the production method itself.
    private func clickMarker(in textView: LiveMarkdownTextView, at index: Int) -> Bool {
        textView.toggleTaskMarker(at: index)
    }

    private final class ChangeRecorder: NSObject, NSTextViewDelegate {
        var changes: [String] = []

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            changes.append(textView.string)
        }
    }
}
