import XCTest
@testable import SideNote

final class MarkdownParserTests: XCTestCase {
    func testEmptySourceHasNoBlocks() {
        XCTAssertTrue(MarkdownParser.parse("").isEmpty)
        XCTAssertTrue(MarkdownParser.parse("\n\n   \n").isEmpty)
    }

    func testHeadingLevelsOneThroughSix() {
        for level in 1...6 {
            let hashes = String(repeating: "#", count: level)
            XCTAssertEqual(
                MarkdownParser.parse("\(hashes) 제목"),
                [.heading(level: level, text: "제목")]
            )
        }
    }

    func testSevenHashesIsNotAHeading() {
        XCTAssertEqual(MarkdownParser.parse("####### nope"), [.paragraph("####### nope")])
    }

    func testAHashWithoutASpaceIsNotAHeading() {
        XCTAssertEqual(MarkdownParser.parse("#hashtag"), [.paragraph("#hashtag")])
    }

    func testClosingHashesAreTrimmed() {
        XCTAssertEqual(MarkdownParser.parse("## Title ##"), [.heading(level: 2, text: "Title")])
    }

    func testSoftWrappedLinesJoinIntoOneParagraph() {
        XCTAssertEqual(
            MarkdownParser.parse("one\ntwo\n\nthree"),
            [.paragraph("one two"), .paragraph("three")]
        )
    }

    func testInlineMarkupIsLeftInTheParagraphSource() {
        XCTAssertEqual(
            MarkdownParser.parse("**bold** and *italic* and `code` and [link](https://example.com)"),
            [.paragraph("**bold** and *italic* and `code` and [link](https://example.com)")]
        )
    }

    func testUnorderedListsAcceptAllThreeMarkers() {
        for marker in ["-", "*", "+"] {
            XCTAssertEqual(
                MarkdownParser.parse("\(marker) one\n\(marker) two"),
                [.unorderedList([.plain("one"), .plain("two")])]
            )
        }
    }

    func testOrderedListKeepsItsStartingNumber() {
        XCTAssertEqual(
            MarkdownParser.parse("3. three\n4. four"),
            [.orderedList(start: 3, items: ["three", "four"])]
        )
        XCTAssertEqual(
            MarkdownParser.parse("1) one\n2) two"),
            [.orderedList(start: 1, items: ["one", "two"])]
        )
    }

    func testABlankLineEndsAList() {
        XCTAssertEqual(
            MarkdownParser.parse("- one\n\nafter"),
            [.unorderedList([.plain("one")]), .paragraph("after")]
        )
    }

    func testBlockQuoteKeepsItsLines() {
        XCTAssertEqual(
            MarkdownParser.parse("> first\n> second\nplain"),
            [.quote(["first", "second"]), .paragraph("plain")]
        )
    }

    func testAnEmptyQuoteLineIsPreserved() {
        XCTAssertEqual(MarkdownParser.parse(">"), [.quote([""])])
    }

    func testFencedCodeKeepsWhitespaceAndSkipsMarkup() {
        let source = "```swift\nlet x = 1\n\n  # not a heading\n```"
        XCTAssertEqual(
            MarkdownParser.parse(source),
            [.codeBlock(language: "swift", code: "let x = 1\n\n  # not a heading")]
        )
    }

    func testFencedCodeWithoutALanguage() {
        XCTAssertEqual(
            MarkdownParser.parse("```\nplain\n```"),
            [.codeBlock(language: nil, code: "plain")]
        )
    }

    func testTildeFenceIsNotClosedByBackticks() {
        XCTAssertEqual(
            MarkdownParser.parse("~~~\n```\n~~~"),
            [.codeBlock(language: nil, code: "```")]
        )
    }

    func testAnUnterminatedFenceRunsToTheEnd() {
        XCTAssertEqual(
            MarkdownParser.parse("```\nstill code"),
            [.codeBlock(language: nil, code: "still code")]
        )
    }

    func testHorizontalRules() {
        for rule in ["---", "***", "___", "- - -", "*****"] {
            XCTAssertEqual(MarkdownParser.parse(rule), [.rule], "\(rule) should be a rule")
        }
    }

    func testTwoDashesAreNotARule() {
        XCTAssertEqual(MarkdownParser.parse("--"), [.paragraph("--")])
    }

    func testUpToThreeLeadingSpacesStayAtBlockLevel() {
        XCTAssertEqual(MarkdownParser.parse("   # 제목"), [.heading(level: 1, text: "제목")])
        XCTAssertEqual(MarkdownParser.parse("    # 제목"), [.paragraph("# 제목")])
    }

    func testAMixedDocumentParsesInOrder() {
        let source = """
        # Title

        Intro **line**.

        - a
        - b

        1. first
        2. second

        > quoted

        ```
        code
        ```

        ---

        Tail.
        """
        XCTAssertEqual(MarkdownParser.parse(source), [
            .heading(level: 1, text: "Title"),
            .paragraph("Intro **line**."),
            .unorderedList([.plain("a"), .plain("b")]),
            .orderedList(start: 1, items: ["first", "second"]),
            .quote(["quoted"]),
            .codeBlock(language: nil, code: "code"),
            .rule,
            .paragraph("Tail.")
        ])
    }

    func testParsingIsDeterministicAndLeavesTheSourceAlone() {
        let source = "# A\n\n- b\n\n> c"
        let first = MarkdownParser.parse(source)
        XCTAssertEqual(first, MarkdownParser.parse(source))
        XCTAssertEqual(source, "# A\n\n- b\n\n> c")
    }

    func testIdentifiedBlocksKeepDocumentOrder() {
        let identified = MarkdownBlock.identified(MarkdownParser.parse("# A\n\nB"))
        XCTAssertEqual(identified.map(\.id), [0, 1])
        XCTAssertEqual(identified.map(\.block), [.heading(level: 1, text: "A"), .paragraph("B")])
    }

    func testInlineRenderingDropsTheMarkupItConsumes() {
        let attributed = NotePreviewView.inline("**bold** text")
        XCTAssertEqual(String(attributed.characters), "bold text")
    }

    func testInlineRenderingSurvivesMalformedSource() {
        let attributed = NotePreviewView.inline("[unclosed](")
        XCTAssertFalse(String(attributed.characters).isEmpty)
    }
}

final class NoteEditorModeTests: XCTestCase {
    func testANewEditorStartsInEditMode() {
        XCTAssertEqual(NoteEditorModeState().mode, .edit)
    }

    func testOpeningANoteStartsInEditModeSoTypingWorks() {
        var state = NoteEditorModeState()
        state.select(noteID: UUID())
        XCTAssertEqual(state.mode, .edit)
    }

    func testSwitchingNotesReturnsToEditMode() {
        var state = NoteEditorModeState()
        let first = UUID()
        state.select(noteID: first)
        state.show(.preview)
        XCTAssertEqual(state.mode, .preview)

        state.select(noteID: UUID())
        XCTAssertEqual(state.mode, .edit, "a different note must open ready for typing")
    }

    func testReselectingTheSameNoteKeepsThePreview() {
        var state = NoteEditorModeState()
        let id = UUID()
        state.select(noteID: id)
        state.show(.preview)
        state.select(noteID: id)
        XCTAssertEqual(state.mode, .preview, "a redundant selection must not fight the user")
    }

    func testModeCanBeToggledBothWays() {
        var state = NoteEditorModeState()
        state.show(.preview)
        XCTAssertEqual(state.mode, .preview)
        state.show(.edit)
        XCTAssertEqual(state.mode, .edit)
    }

    func testBothModesAreOffered() {
        XCTAssertEqual(NoteEditorMode.allCases, [.edit, .preview])
        XCTAssertFalse(NoteEditorMode.edit.localizedTitle.isEmpty)
        XCTAssertFalse(NoteEditorMode.preview.localizedTitle.isEmpty)
    }
}
