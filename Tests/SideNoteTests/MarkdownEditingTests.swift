import XCTest
@testable import SideNote

/// The footer's formatting controls are a pure string transformation, so every
/// caret rule is checked here rather than through a text view.
final class MarkdownEditingTests: XCTestCase {
    private func apply(
        _ insertion: MarkdownInsertion,
        _ text: String,
        _ selection: NSRange
    ) -> (text: String, selection: NSRange) {
        MarkdownEditing.applying(insertion, to: text, selection: selection)
    }

    private func caret(_ location: Int) -> NSRange { NSRange(location: location, length: 0) }

    // MARK: - Wrapping

    func testBoldWrapsTheSelectionAndKeepsItSelected() {
        let result = apply(.bold, "hello world", NSRange(location: 6, length: 5))
        XCTAssertEqual(result.text, "hello **world**")
        XCTAssertEqual(result.selection, NSRange(location: 8, length: 5))
        XCTAssertEqual((result.text as NSString).substring(with: result.selection), "world")
    }

    func testBoldWithNoSelectionLeavesTheCaretBetweenTheMarkers() {
        let result = apply(.bold, "ab", caret(1))
        XCTAssertEqual(result.text, "a****b")
        XCTAssertEqual(result.selection, caret(3))
    }

    func testItalicUsesASingleAsterisk() {
        let result = apply(.italic, "note", NSRange(location: 0, length: 4))
        XCTAssertEqual(result.text, "*note*")
        XCTAssertEqual(result.selection, NSRange(location: 1, length: 4))
    }

    func testInlineCodeUsesBackticks() {
        let result = apply(.inlineCode, "run make test", NSRange(location: 4, length: 9))
        XCTAssertEqual(result.text, "run `make test`")
        XCTAssertEqual(result.selection, NSRange(location: 5, length: 9))
    }

    func testWrappingAnAlreadyWrappedSelectionUnwrapsIt() {
        let bolded = apply(.bold, "hi", NSRange(location: 0, length: 2))
        let plain = apply(.bold, bolded.text, NSRange(location: 0, length: (bolded.text as NSString).length))
        XCTAssertEqual(plain.text, "hi")
        XCTAssertEqual(plain.selection, NSRange(location: 0, length: 2))
    }

    func testUnwrappingAnEmptyPairCollapsesIt() {
        let result = apply(.inlineCode, "``", NSRange(location: 0, length: 2))
        XCTAssertEqual(result.text, "")
        XCTAssertEqual(result.selection, caret(0))
    }

    // MARK: - Link

    func testLinkWithASelectionPutsTheCaretInTheUrlSlot() {
        let result = apply(.link, "see docs", NSRange(location: 4, length: 4))
        XCTAssertEqual(result.text, "see [docs]()")
        XCTAssertEqual(result.selection, caret(11))
        XCTAssertEqual((result.text as NSString).substring(from: result.selection.location), ")")
    }

    func testLinkWithNoSelectionPutsTheCaretInTheLabelSlot() {
        let result = apply(.link, "", caret(0))
        XCTAssertEqual(result.text, "[]()")
        XCTAssertEqual(result.selection, caret(1))
    }

    // MARK: - Line prefixes

    func testHeadingPrefixesTheCurrentLine() {
        let result = apply(.heading, "title\nbody", caret(2))
        XCTAssertEqual(result.text, "# title\nbody")
        XCTAssertEqual(result.selection, caret(4), "the caret follows the text it was sitting in")
    }

    func testHeadingOnAnEmptyDocumentLeavesTheCaretAfterTheMarker() {
        let result = apply(.heading, "", caret(0))
        XCTAssertEqual(result.text, "# ")
        XCTAssertEqual(result.selection, caret(2))
    }

    func testHeadingTogglesOffWhenTheLineAlreadyHasIt() {
        let result = apply(.heading, "# title\nbody", caret(4))
        XCTAssertEqual(result.text, "title\nbody")
        XCTAssertEqual(result.selection, caret(2))
    }

    func testBulletListPrefixesEverySelectedLine() {
        let result = apply(.bulletList, "one\ntwo\nthree", NSRange(location: 0, length: 7))
        XCTAssertEqual(result.text, "- one\n- two\nthree")
        XCTAssertEqual(result.selection, NSRange(location: 0, length: 11))
        XCTAssertEqual((result.text as NSString).substring(with: result.selection), "- one\n- two")
    }

    func testBulletListTogglesOffOnlyWhenEveryLineHasTheMarker() {
        let mixed = apply(.bulletList, "- one\ntwo", NSRange(location: 0, length: 9))
        XCTAssertEqual(mixed.text, "- - one\n- two", "a partly bulleted block gains markers")

        let allBulleted = apply(.bulletList, "- one\n- two", NSRange(location: 0, length: 11))
        XCTAssertEqual(allBulleted.text, "one\ntwo")
    }

    func testChecklistWritesAnUncheckedTaskMarker() {
        let result = apply(.checklist, "buy milk", caret(0))
        XCTAssertEqual(result.text, "- [ ] buy milk")
        XCTAssertEqual(result.selection, caret(6))
    }

    func testChecklistTogglesOff() {
        let result = apply(.checklist, "- [ ] buy milk", caret(6))
        XCTAssertEqual(result.text, "buy milk")
        XCTAssertEqual(result.selection, caret(0))
    }

    func testALinePrefixKeepsATrailingNewlineIntact() {
        let result = apply(.bulletList, "one\n", caret(0))
        XCTAssertEqual(result.text, "- one\n")
    }

    // MARK: - Robustness

    func testOutOfRangeSelectionsAreClampedInsteadOfCrashing() {
        for insertion in MarkdownInsertion.allCases {
            let result = apply(insertion, "abc", NSRange(location: 99, length: 40))
            XCTAssertTrue(result.text.contains("abc"), "\(insertion) must not corrupt the source")
            XCTAssertLessThanOrEqual(
                result.selection.location + result.selection.length,
                (result.text as NSString).length
            )
        }
    }

    func testEveryInsertionChangesAnEmptyDocument() {
        for insertion in MarkdownInsertion.allCases {
            let result = apply(insertion, "", caret(0))
            XCTAssertFalse(result.text.isEmpty, "\(insertion) inserted nothing")
        }
    }

    func testTheEditReplacesOnlyTheRangeItReports() {
        let text = "alpha\nbeta"
        let edit = MarkdownEditing.edit(.bulletList, in: text, selection: caret(7))
        XCTAssertEqual(edit.range, NSRange(location: 6, length: 4), "only the caret's line is rewritten")
        XCTAssertEqual(edit.replacement, "- beta")
    }

    func testTheFooterOffersEveryRequiredMarkdownControl() {
        XCTAssertEqual(
            Set(MarkdownInsertion.allCases),
            [.heading, .bold, .italic, .inlineCode, .bulletList, .checklist, .link]
        )
    }
}
