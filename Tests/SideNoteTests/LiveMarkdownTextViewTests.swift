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

    /// In preview the three characters hand their space to the drawn checkbox:
    /// they keep their monospaced width and are painted clear.
    func testATaskBoxInPreviewStepsAsideForItsDrawnCheckbox() throws {
        let textView = makeTextView("- [ ] milk")
        XCTAssertTrue(textView.isConcealed(at: 0), "a preview task shows no separate bullet")
        XCTAssertTrue(textView.isConcealed(at: 1), "the bullet's trailing space also takes no width")
        XCTAssertFalse(textView.isConcealed(at: 2), "the task box keeps the width used by the drawn square")
        XCTAssertEqual(
            textView.textStorage?.attribute(.foregroundColor, at: 3, effectiveRange: nil) as? NSColor,
            NSColor.clear
        )
        XCTAssertNil(textView.textStorage?.attribute(.backgroundColor, at: 3, effectiveRange: nil))
        XCTAssertTrue(try XCTUnwrap(font(textView, at: 3)).fontName.lowercased().contains("mono"))
        XCTAssertNotEqual(
            textView.textStorage?.attribute(.foregroundColor, at: 7, effectiveRange: nil) as? NSColor,
            NSColor.clear,
            "the item's own text is never hidden"
        )
    }

    /// On the line being edited the box is source again, so it gets back the
    /// plate that says it is the one clickable run.
    func testATaskMarkerOnTheEditedLineIsGivenItsOwnPlate() throws {
        let textView = makeTextView("- [ ] milk")
        textView.revealsCaretLine = true
        textView.setSelectedRange(NSRange(location: 8, length: 0))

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

    // MARK: - Conceal and reveal

    func testAMarkerOffTheEditedLineIsConcealedButStillInTheSource() {
        let textView = makeTextView("# Title\n- milk")
        XCTAssertTrue(textView.isConcealed(at: 0), "the # is hidden while the note reads as a document")
        XCTAssertFalse(textView.isConcealed(at: 2), "the heading's text is not")
        XCTAssertEqual(textView.string, "# Title\n- milk", "concealment removes a glyph, never a character")
    }

    func testTheCaretLineShowsItsRawMarkdownAgain() {
        let textView = makeTextView("# Title\n**bold**")
        textView.revealsCaretLine = true
        textView.setSelectedRange(NSRange(location: 10, length: 0))
        XCTAssertFalse(textView.isConcealed(at: 8), "the line being edited is source")
        XCTAssertTrue(textView.isConcealed(at: 0), "every other line stays in preview")
    }

    func testMovingTheCaretHandsTheSourceToTheNewLine() {
        let textView = makeTextView("# Title\n**bold**")
        textView.revealsCaretLine = true
        textView.setSelectedRange(NSRange(location: 10, length: 0))
        textView.setSelectedRange(NSRange(location: 2, length: 0))
        XCTAssertFalse(textView.isConcealed(at: 0))
        XCTAssertTrue(textView.isConcealed(at: 8))
    }

    func testLosingFocusPutsTheWholeNoteBackIntoPreview() {
        let textView = makeTextView("# Title")
        textView.revealsCaretLine = true
        textView.setSelectedRange(NSRange(location: 2, length: 0))
        XCTAssertFalse(textView.isConcealed(at: 0))

        textView.revealsCaretLine = false

        XCTAssertTrue(textView.isConcealed(at: 0))
        XCTAssertEqual(textView.string, "# Title")
    }

    func testConcealmentSurvivesEditingWithoutTouchingTheSource() {
        let textView = makeTextView("# Title")
        textView.textStorage?.replaceCharacters(in: NSRange(location: 7, length: 0), with: "\n**b**")
        textView.restyleMarkdown()
        XCTAssertEqual(textView.string, "# Title\n**b**")
        XCTAssertTrue(textView.isConcealed(at: 8))
        XCTAssertFalse(textView.isConcealed(at: 10))
    }

    /// The mechanism itself: a concealed character generates a `.null` glyph,
    /// which is what makes it take no width without being deleted.
    func testAConcealedMarkerGeneratesANullGlyph() throws {
        let textView = makeTextView("# Title")
        let layoutManager = try XCTUnwrap(textView.layoutManager)
        layoutManager.ensureLayout(for: try XCTUnwrap(textView.textContainer))

        XCTAssertEqual(layoutManager.propertyForGlyph(at: layoutManager.glyphIndexForCharacter(at: 0)), .null)
        XCTAssertNotEqual(layoutManager.propertyForGlyph(at: layoutManager.glyphIndexForCharacter(at: 2)), .null)
    }

    /// And that the hidden marker really is hidden: the line lays out no wider
    /// than the same heading without its hashes.
    func testAConcealedMarkerTakesNoWidth() throws {
        // A link label is underlined but keeps the base font, so the only width
        // the layout can lose is the brackets and the URL - which is all of it.
        let concealedWidth = try laidOutWidth(of: "[label](https://x.test)", revealing: false)
        let revealedWidth = try laidOutWidth(of: "[label](https://x.test)", revealing: true)
        XCTAssertLessThan(concealedWidth, revealedWidth, "the brackets and URL stop occupying the line")
        XCTAssertEqual(concealedWidth, try laidOutWidth(of: "label", revealing: false), accuracy: 0.5)
    }

    private func laidOutWidth(of source: String, revealing: Bool) throws -> CGFloat {
        let textView = makeTextView(source)
        if revealing {
            textView.revealsCaretLine = true
            textView.setSelectedRange(NSRange(location: 0, length: 0))
        }
        let layoutManager = try XCTUnwrap(textView.layoutManager)
        let container = try XCTUnwrap(textView.textContainer)
        layoutManager.ensureLayout(for: container)
        return layoutManager.boundingRect(
            forGlyphRange: NSRange(location: 0, length: layoutManager.numberOfGlyphs),
            in: container
        ).width
    }

    /// The checkbox is drawn over the three characters it stands for, so the
    /// square has to fit inside them and sit in their middle.
    func testTheDrawnCheckboxIsASquareCentredOnItsMarker() {
        let bounds = NSRect(x: 10, y: 20, width: 24, height: 16)
        let box = LiveMarkdownTextView.checkboxRect(in: bounds)
        XCTAssertEqual(box.width, box.height, accuracy: 0.001, "a checkbox is square")
        XCTAssertEqual(box.midX, bounds.midX, accuracy: 0.001)
        XCTAssertEqual(box.midY, bounds.midY, accuracy: 0.001)
        XCTAssertTrue(bounds.contains(box), "it never spills onto the item's text")
    }

    func testANarrowMarkerRectStillProducesASaneBox() {
        let box = LiveMarkdownTextView.checkboxRect(in: NSRect(x: 0, y: 0, width: 4, height: 16))
        XCTAssertEqual(box.width, 4, accuracy: 0.001, "width wins when it is the smaller side")
        XCTAssertTrue(NSRect(x: 0, y: 0, width: 4, height: 16).contains(box))
    }

    func testTheCompletedBoxUsesACheckmarkInAFlippedTextView() {
        let points = LiveMarkdownTextView.checkboxTickPoints(
            in: NSRect(x: 10, y: 20, width: 16, height: 16)
        )
        XCTAssertEqual(points.count, 3)
        XCTAssertGreaterThan(points[1].y, points[0].y, "the elbow is visually below the short stroke")
        XCTAssertLessThan(points[2].y, points[0].y, "the long stroke finishes visually above it")
        XCTAssertLessThan(points[0].x, points[1].x)
        XCTAssertLessThan(points[1].x, points[2].x)
    }

    /// Concealment must not move the click target: the box is still exactly the
    /// three source characters, whichever presentation the line is in.
    func testTheClickTargetIsTheSameConcealedOrRevealed() {
        let textView = makeTextView("- [ ] milk")
        XCTAssertTrue(clickMarker(in: textView, at: 3))
        XCTAssertEqual(textView.string, "- [x] milk")

        textView.revealsCaretLine = true
        textView.setSelectedRange(NSRange(location: 8, length: 0))
        XCTAssertTrue(clickMarker(in: textView, at: 3))
        XCTAssertEqual(textView.string, "- [ ] milk")
    }

    // MARK: - Enter

    func testEnterAfterATaskItemStartsAFreshUncheckedOne() {
        let textView = makeTextView("- [x] done")
        textView.setSelectedRange(NSRange(location: 10, length: 0))
        textView.insertNewline(nil)
        XCTAssertEqual(textView.string, "- [x] done\n- [ ] ")
        XCTAssertEqual(textView.selectedRange(), NSRange(location: 17, length: 0))
    }

    func testEnterOnAnEmptyItemLeavesTheList() {
        let textView = makeTextView("- milk\n- ")
        textView.setSelectedRange(NSRange(location: 9, length: 0))
        textView.insertNewline(nil)
        XCTAssertEqual(textView.string, "- milk\n")
        XCTAssertEqual(textView.selectedRange(), NSRange(location: 7, length: 0))
    }

    func testEnterInPlainProseIsAnOrdinaryNewline() {
        let textView = makeTextView("prose")
        textView.setSelectedRange(NSRange(location: 5, length: 0))
        textView.insertNewline(nil)
        XCTAssertEqual(textView.string, "prose\n")
    }

    func testEnterOverASelectionKeepsNativeBehavior() {
        let textView = makeTextView("- milk")
        textView.setSelectedRange(NSRange(location: 2, length: 4))
        textView.insertNewline(nil)
        XCTAssertEqual(textView.string, "- \n", "the selection is replaced, no item is started")
    }

    func testEnterIsRefusedOnAReadOnlyView() {
        let textView = makeTextView("- milk")
        textView.isEditable = false
        textView.setSelectedRange(NSRange(location: 6, length: 0))
        textView.insertNewline(nil)
        XCTAssertEqual(textView.string, "- milk")
    }

    func testAContinuedItemIsOneStepOfUndo() throws {
        let textView = makeTextView("- milk")
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        defer { window.orderOut(nil) }
        window.contentView?.addSubview(textView)
        textView.setSelectedRange(NSRange(location: 6, length: 0))
        let undoManager = try XCTUnwrap(textView.undoManager)
        undoManager.removeAllActions()

        textView.insertNewline(nil)
        XCTAssertEqual(textView.string, "- milk\n- ")

        XCTAssertTrue(undoManager.canUndo)
        undoManager.undo()
        XCTAssertEqual(textView.string, "- milk", "one ⌘Z takes back the whole continuation")
    }

    func testAContinuedItemAutosavesExactlyOnce() {
        let textView = makeTextView("- milk")
        textView.setSelectedRange(NSRange(location: 6, length: 0))
        let recorder = ChangeRecorder()
        textView.delegate = recorder
        defer { textView.delegate = nil }

        textView.insertNewline(nil)

        XCTAssertEqual(recorder.changes, ["- milk\n- "], "one change notification, not two and not zero")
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
