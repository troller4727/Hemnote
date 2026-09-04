import Foundation
import XCTest
@testable import SideNote

/// Which characters the preview presentation hides, as a pure function of the
/// source and the selection.
///
/// Concealment is a *display* decision over the verbatim source: every range
/// here is an offset into the string that was passed in, and the string is never
/// rewritten. `LiveMarkdownTextViewTests` covers the glyph suppression itself.
final class MarkdownConcealmentTests: XCTestCase {
    private func concealed(_ source: String, caret: Int? = nil) -> [NSRange] {
        MarkdownStyler.concealedRanges(
            in: source,
            revealing: caret.map { NSRange(location: $0, length: 0) }
        )
    }

    private func hides(_ source: String, caret: Int? = nil, _ index: Int) -> Bool {
        concealed(source, caret: caret).contains { NSLocationInRange(index, $0) }
    }

    // MARK: - An unfocused note is all preview

    func testEveryMarkerIsConcealedWithNoSelection() {
        XCTAssertEqual(concealed("# Title"), [NSRange(location: 0, length: 2)])
    }

    func testEmphasisDelimitersAreConcealed() {
        XCTAssertEqual(
            concealed("**b** *i*"),
            [
                NSRange(location: 0, length: 2),
                NSRange(location: 3, length: 2),
                NSRange(location: 6, length: 1),
                NSRange(location: 8, length: 1),
            ]
        )
    }

    func testAQuoteMarkerIsConcealed() {
        XCTAssertTrue(hides("> quoted", 0))
        XCTAssertFalse(hides("> quoted", 2), "the quoted text itself stays")
    }

    func testBackticksAreConcealedButTheCodeIsNot() {
        XCTAssertTrue(hides("`code`", 0))
        XCTAssertTrue(hides("`code`", 5))
        XCTAssertFalse(hides("`code`", 1))
    }

    func testALinkHidesItsBracketsAndItsTarget() {
        XCTAssertFalse(hides("[label](https://x.test)", 1), "the label is what a reader wants")
        XCTAssertTrue(hides("[label](https://x.test)", 0))
        XCTAssertTrue(hides("[label](https://x.test)", 6), "the ] and ( go together")
        XCTAssertTrue(hides("[label](https://x.test)", 12), "the URL is not prose")
        XCTAssertTrue(hides("[label](https://x.test)", 22))
    }

    func testNoTextCharacterIsEverConcealed() {
        let source = "# Title"
        for index in 2..<7 {
            XCTAssertFalse(hides(source, index), "character \(index) is the heading's own text")
        }
    }

    // MARK: - The edited line stays raw

    func testTheCaretLineKeepsItsSource() {
        let source = "# Title\n**bold**"
        XCTAssertFalse(hides(source, caret: 10, 8), "the caret's line is source again")
        XCTAssertTrue(hides(source, caret: 10, 0), "every other line stays in preview")
    }

    func testMovingTheCaretMovesWhichLineIsRaw() {
        let source = "# Title\n**bold**"
        XCTAssertTrue(hides(source, caret: 2, 8))
        XCTAssertFalse(hides(source, caret: 2, 0))
    }

    func testACaretAtTheVeryStartOfALineRevealsIt() {
        XCTAssertFalse(hides("# Title", caret: 0, 0))
    }

    func testACaretAtTheEndOfALineRevealsIt() {
        XCTAssertFalse(hides("# Title", caret: 7, 0))
    }

    func testASelectionRevealsEveryLineItTouches() {
        let source = "# A\n# B\n# C"
        let ranges = MarkdownStyler.concealedRanges(
            in: source,
            revealing: NSRange(location: 2, length: 4)
        )
        XCTAssertEqual(ranges, [NSRange(location: 8, length: 2)], "only the untouched third line hides")
    }

    func testAnOutOfRangeSelectionIsClampedRatherThanCrashing() {
        XCTAssertEqual(
            MarkdownStyler.concealedRanges(in: "# Title", revealing: NSRange(location: 900, length: 40)),
            [],
            "a stale caret past the end reveals the last line, it does not raise"
        )
    }

    // MARK: - What must never be concealed

    /// Concealing a fence would leave a blank line where the block's edge is,
    /// and an unclosed fence would disappear while it is being typed.
    func testAFenceLineIsNeverConcealed() {
        XCTAssertEqual(concealed("```\nlet x = 1\n```"), [])
        XCTAssertEqual(concealed("```swift\nlet x = 1\n"), [], "an unclosed fence stays visible")
    }

    func testMarkdownInsideAFenceIsNeverConcealed() {
        XCTAssertEqual(concealed("```\n# not a heading\n**not bold**\n```"), [])
    }

    /// A preview task shows only its drawn square: the bullet disappears, while
    /// the three task-box characters keep their width so the square has
    /// somewhere to sit and its click target stays put.
    func testATaskPreviewConcealsItsBulletButKeepsTheBoxWidth() {
        let source = "- [x] done"
        XCTAssertTrue(hides(source, 0), "the task bullet is absent from preview")
        XCTAssertTrue(hides(source, 1), "the task bullet's trailing space is absent from preview")
        for index in 2..<5 {
            XCTAssertFalse(hides(source, index), "character \(index) carries the drawn checkbox")
        }
        XCTAssertEqual(concealed(source), [NSRange(location: 0, length: 2)])
    }

    func testATaskBulletReturnsOnTheRevealedEditingLine() {
        XCTAssertEqual(
            MarkdownStyler.concealedRanges(
                in: "- [ ] edit me",
                revealing: NSRange(location: 7, length: 0)
            ),
            []
        )
    }

    func testAListBulletIsNotConcealed() {
        XCTAssertEqual(concealed("- milk"), [])
        XCTAssertEqual(concealed("1. one"), [])
    }

    func testAHorizontalRuleIsNotConcealed() {
        XCTAssertEqual(concealed("---"), [])
    }

    // MARK: - Offsets

    func testAnEmojiEarlierInTheNoteDoesNotShiftAConcealedRange() {
        let source = "🗒️ **bold**"
        let emojiLength = ("🗒️" as NSString).length
        XCTAssertEqual(
            concealed(source),
            [
                NSRange(location: emojiLength + 1, length: 2),
                NSRange(location: emojiLength + 7, length: 2),
            ]
        )
    }

    func testACRLFEarlierInTheNoteDoesNotShiftAConcealedRange() {
        XCTAssertEqual(concealed("a\r\n# Title"), [NSRange(location: 3, length: 2)])
    }

    func testTheSourceIsNeverRewritten() {
        let source = "# Title\n- [ ] milk"
        _ = concealed(source)
        XCTAssertEqual(source, "# Title\n- [ ] milk")
    }

    func testAnEmptyDocumentConcealsNothing() {
        XCTAssertEqual(concealed(""), [])
    }
}
