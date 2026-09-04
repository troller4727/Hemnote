import Foundation
import XCTest
@testable import SideNote

/// Enter inside a list: what the pure model says the edit is.
///
/// Everything here is a function of source plus caret - no text view, no AppKit
/// - so the rules are pinned independently of how the keystroke is delivered.
/// `LiveMarkdownTextViewTests` covers the delivery.
final class MarkdownListContinuationTests: XCTestCase {
    /// The resulting source and caret, or `nil` when Enter should stay native.
    private func pressingEnter(_ text: String, at caret: Int) -> (text: String, caret: Int)? {
        guard let edit = MarkdownEditing.listContinuation(
            in: text,
            selection: NSRange(location: caret, length: 0)
        ) else { return nil }
        let updated = (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
        XCTAssertEqual(edit.selection.length, 0, "Enter never leaves a selection behind")
        return (updated, edit.selection.location)
    }

    private func end(of text: String) -> Int { (text as NSString).length }

    // MARK: - Continuing an item

    func testABulletStartsTheNextBullet() throws {
        let result = try XCTUnwrap(pressingEnter("- milk", at: 6))
        XCTAssertEqual(result.text, "- milk\n- ")
        XCTAssertEqual(result.caret, 9)
    }

    func testStarAndPlusMarkersAreRepeatedVerbatim() throws {
        XCTAssertEqual(try XCTUnwrap(pressingEnter("* milk", at: 6)).text, "* milk\n* ")
        XCTAssertEqual(try XCTUnwrap(pressingEnter("+ milk", at: 6)).text, "+ milk\n+ ")
    }

    func testIndentationIsCarriedOntoTheNewItem() throws {
        let source = "  - milk"
        let result = try XCTUnwrap(pressingEnter(source, at: end(of: source)))
        XCTAssertEqual(result.text, "  - milk\n  - ")
        XCTAssertEqual(result.caret, 13)
    }

    func testAnUncheckedTaskContinuesAsAnUncheckedTask() throws {
        let result = try XCTUnwrap(pressingEnter("- [ ] milk", at: 10))
        XCTAssertEqual(result.text, "- [ ] milk\n- [ ] ")
        XCTAssertEqual(result.caret, 17)
    }

    /// The whole point of a checklist: finishing an item starts an unfinished
    /// one, never a second finished one.
    func testACheckedTaskStartsAFreshUncheckedTask() throws {
        XCTAssertEqual(try XCTUnwrap(pressingEnter("- [x] done", at: 10)).text, "- [x] done\n- [ ] ")
        XCTAssertEqual(try XCTUnwrap(pressingEnter("- [X] done", at: 10)).text, "- [X] done\n- [ ] ")
    }

    func testAnIndentedTaskKeepsBothItsIndentAndItsBox() throws {
        let source = "   - [x] done"
        let result = try XCTUnwrap(pressingEnter(source, at: end(of: source)))
        XCTAssertEqual(result.text, "   - [x] done\n   - [ ] ")
    }

    func testAnOrderedItemCountsOn() throws {
        XCTAssertEqual(try XCTUnwrap(pressingEnter("1. one", at: 6)).text, "1. one\n2. ")
    }

    func testTheParenthesisDelimiterIsKept() throws {
        XCTAssertEqual(try XCTUnwrap(pressingEnter("1) one", at: 6)).text, "1) one\n2) ")
    }

    func testMultiDigitOrdinalsIncrementAsNumbers() throws {
        XCTAssertEqual(try XCTUnwrap(pressingEnter("9. nine", at: 7)).text, "9. nine\n10. ")
        XCTAssertEqual(try XCTUnwrap(pressingEnter("10. ten", at: 7)).text, "10. ten\n11. ")
        XCTAssertEqual(try XCTUnwrap(pressingEnter("99. many", at: 8)).text, "99. many\n100. ")
    }

    func testAnItemInTheMiddleOfANoteContinuesInPlace() throws {
        let source = "intro\n- milk\ntail"
        let result = try XCTUnwrap(pressingEnter(source, at: 12))
        XCTAssertEqual(result.text, "intro\n- milk\n- \ntail")
        XCTAssertEqual(result.caret, 15)
    }

    /// A caret inside the item's text splits it, exactly as a plain newline
    /// would - with the marker in front of the remainder.
    func testACaretInsideTheTextSplitsTheItem() throws {
        let result = try XCTUnwrap(pressingEnter("- milkshake", at: 6))
        XCTAssertEqual(result.text, "- milk\n- shake")
        XCTAssertEqual(result.caret, 9)
    }

    // MARK: - Leaving the list

    func testAnEmptyBulletDropsItsMarkerInsteadOfMakingAnother() throws {
        let result = try XCTUnwrap(pressingEnter("- milk\n- ", at: 9))
        XCTAssertEqual(result.text, "- milk\n")
        XCTAssertEqual(result.caret, 7)
    }

    func testAnEmptyTaskItemDropsItsWholePrefix() throws {
        let result = try XCTUnwrap(pressingEnter("- [ ] ", at: 6))
        XCTAssertEqual(result.text, "")
        XCTAssertEqual(result.caret, 0)
    }

    func testAnEmptyNumberedItemDropsItsMarker() throws {
        XCTAssertEqual(try XCTUnwrap(pressingEnter("1. one\n2. ", at: 10)).text, "1. one\n")
    }

    /// Trailing whitespace is not text: the item is still empty, and the spaces
    /// go with the marker.
    func testAnItemHoldingOnlySpacesIsStillEmpty() throws {
        let source = "- [ ]    "
        let result = try XCTUnwrap(pressingEnter(source, at: end(of: source)))
        XCTAssertEqual(result.text, "")
    }

    func testLeavingAnIndentedItemClearsItsIndentToo() throws {
        let source = "- a\n  - "
        let result = try XCTUnwrap(pressingEnter(source, at: end(of: source)))
        XCTAssertEqual(result.text, "- a\n")
        XCTAssertEqual(result.caret, 4)
    }

    // MARK: - What Enter must leave alone

    func testPlainProseIsLeftToTheSystem() {
        XCTAssertNil(pressingEnter("just a sentence", at: 15))
    }

    func testAnEmptyDocumentIsLeftToTheSystem() {
        XCTAssertNil(pressingEnter("", at: 0))
    }

    func testAHeadingIsNotAList() {
        XCTAssertNil(pressingEnter("# Title", at: 7))
    }

    func testAQuoteIsNotAList() {
        XCTAssertNil(pressingEnter("> quoted", at: 8))
    }

    func testARuleIsNotAList() {
        XCTAssertNil(pressingEnter("---", at: 3))
    }

    /// Replacing a selection with a newline is ordinary editing; AppKit already
    /// does the right thing and undo already describes it correctly.
    func testASelectionIsLeftToTheSystem() {
        XCTAssertNil(MarkdownEditing.listContinuation(
            in: "- milk",
            selection: NSRange(location: 2, length: 4)
        ))
    }

    func testACaretInsideTheMarkerIsLeftToTheSystem() {
        XCTAssertNil(pressingEnter("- milk", at: 1))
        XCTAssertNil(pressingEnter("- [ ] milk", at: 4))
    }

    func testListLookingTextInsideAFenceIsNotContinued() {
        XCTAssertNil(pressingEnter("```\n- milk\n```", at: 10))
        XCTAssertNil(pressingEnter("```\n1. one\n```", at: 10))
    }

    func testAListAfterAClosedFenceContinuesAgain() throws {
        let source = "```\ncode\n```\n- milk"
        let result = try XCTUnwrap(pressingEnter(source, at: end(of: source)))
        XCTAssertEqual(result.text, "```\ncode\n```\n- milk\n- ")
    }

    // MARK: - Offsets

    func testCRLFLinesKeepTheirOffsets() throws {
        let source = "- a\r\n- b"
        let result = try XCTUnwrap(pressingEnter(source, at: end(of: source)))
        XCTAssertEqual(result.text, "- a\r\n- b\n- ")
        XCTAssertEqual(result.caret, 11)
    }

    func testAnEmptyItemAfterACRLFLineDropsOnlyItsOwnLine() throws {
        let source = "- a\r\n- "
        let result = try XCTUnwrap(pressingEnter(source, at: end(of: source)))
        XCTAssertEqual(result.text, "- a\r\n")
    }

    func testAnEmojiEarlierInTheNoteDoesNotShiftTheEdit() throws {
        let source = "- 🗒️ 메모"
        let caret = end(of: source)
        let result = try XCTUnwrap(pressingEnter(source, at: caret))
        XCTAssertEqual(result.text, source + "\n- ")
        XCTAssertEqual(result.caret, caret + 3)
    }

    func testAnEmojiOnAnEarlierLineDoesNotShiftTheNextItem() throws {
        let source = "- 🗒️\n- [x] 완료"
        let caret = end(of: source)
        let result = try XCTUnwrap(pressingEnter(source, at: caret))
        XCTAssertEqual(result.text, source + "\n- [ ] ")
    }

    /// The model reads the source and never writes it; the caller performs the
    /// only write there is.
    func testTheSourceIsNeverMutated() {
        let source = "- [x] done"
        _ = MarkdownEditing.listContinuation(in: source, selection: NSRange(location: 10, length: 0))
        XCTAssertEqual(source, "- [x] done")
    }

    func testACaretPastTheEndIsClamped() throws {
        let result = try XCTUnwrap(pressingEnter("- milk", at: 900))
        XCTAssertEqual(result.text, "- milk\n- ")
    }
}
