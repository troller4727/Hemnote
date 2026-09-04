import XCTest
@testable import SideNote

/// The pure source-to-span model behind the live Markdown body.
///
/// Every assertion here is about *ranges over the untouched source*: the body
/// is always the verbatim Markdown, so a styling bug is always a range bug.
final class MarkdownStyleTests: XCTestCase {

    // MARK: - Nothing to style

    func testEmptySourceHasNoSpans() {
        XCTAssertTrue(MarkdownStyler.spans(in: "").isEmpty)
        XCTAssertTrue(MarkdownStyler.spans(in: "\n\n   \n").isEmpty)
    }

    func testPlainProseIsLeftUnstyled() {
        XCTAssertTrue(MarkdownStyler.spans(in: "just a sentence, nothing more").isEmpty)
    }

    func testStylingNeverRewritesTheSource() {
        let source = "# T\n\n- [ ] a\n\n**b** `c` [d](e)\n\n> q\n\n---"
        let before = source
        _ = MarkdownStyler.spans(in: source)
        XCTAssertEqual(source, before, "the source is the model; styling may only describe it")
        XCTAssertEqual(MarkdownStyler.spans(in: source), MarkdownStyler.spans(in: before))
    }

    func testTheScanIsDeterministic() {
        let source = "## A *b* `c`\n- [x] d"
        XCTAssertEqual(MarkdownStyler.spans(in: source), MarkdownStyler.spans(in: source))
    }

    // MARK: - Headings

    func testHeadingLevelsOneThroughSix() {
        for level in 1...6 {
            let hashes = String(repeating: "#", count: level)
            let source = "\(hashes) 제목"
            XCTAssertEqual(MarkdownStyler.spans(in: source), [
                MarkdownStyleSpan(.heading(level: level), NSRange(location: 0, length: level + 3)),
                MarkdownStyleSpan(.syntax, NSRange(location: 0, length: level + 1))
            ])
        }
    }

    func testAHeadingCoversItsOwnHashesSoTheWholeLineGrows() {
        let spans = MarkdownStyler.spans(in: "# Title")
        XCTAssertEqual(spans.first, MarkdownStyleSpan(.heading(level: 1), NSRange(location: 0, length: 7)))
        XCTAssertEqual(spans.last, MarkdownStyleSpan(.syntax, NSRange(location: 0, length: 2)))
    }

    func testSevenHashesIsNotAHeading() {
        XCTAssertTrue(MarkdownStyler.spans(in: "####### nope").isEmpty)
    }

    func testAHashWithoutASpaceIsNotAHeading() {
        XCTAssertTrue(MarkdownStyler.spans(in: "#hashtag").isEmpty)
    }

    func testABareHashIsStillAHeading() {
        XCTAssertEqual(MarkdownStyler.spans(in: "##"), [
            MarkdownStyleSpan(.heading(level: 2), NSRange(location: 0, length: 2)),
            MarkdownStyleSpan(.syntax, NSRange(location: 0, length: 2))
        ])
    }

    func testUpToThreeLeadingSpacesStayAtBlockLevel() {
        XCTAssertEqual(MarkdownStyler.spans(in: "   # x").first?.role, .heading(level: 1))
        XCTAssertTrue(MarkdownStyler.spans(in: "    # x").isEmpty, "four spaces is not block level")
    }

    func testInlineMarkupInsideAHeadingStillStyles() {
        let spans = MarkdownStyler.spans(in: "# a *b*")
        XCTAssertEqual(spans.map(\.role), [.heading(level: 1), .syntax, .italic, .syntax, .syntax])
        XCTAssertEqual(spans[2].range, NSRange(location: 4, length: 3))
    }

    // MARK: - Rules

    func testHorizontalRules() {
        for rule in ["---", "***", "___", "- - -", "*****"] {
            XCTAssertEqual(
                MarkdownStyler.spans(in: rule),
                [MarkdownStyleSpan(.rule, NSRange(location: 0, length: (rule as NSString).length))],
                rule
            )
        }
    }

    func testTwoDashesAreNotARule() {
        XCTAssertTrue(MarkdownStyler.spans(in: "--").isEmpty)
    }

    func testARuleWinsOverAListMarker() {
        XCTAssertEqual(MarkdownStyler.spans(in: "- - -").map(\.role), [.rule])
    }

    // MARK: - Quotes

    func testABlockQuoteDimsItsMarkerAndStylesItsText() {
        XCTAssertEqual(MarkdownStyler.spans(in: "> quoted"), [
            MarkdownStyleSpan(.quote, NSRange(location: 0, length: 8)),
            MarkdownStyleSpan(.syntax, NSRange(location: 0, length: 2))
        ])
    }

    func testAQuoteMarkerWithoutASpaceIsStillAQuote() {
        XCTAssertEqual(MarkdownStyler.spans(in: ">x"), [
            MarkdownStyleSpan(.quote, NSRange(location: 0, length: 2)),
            MarkdownStyleSpan(.syntax, NSRange(location: 0, length: 1))
        ])
    }

    func testAnEmptyQuoteLineIsStillAQuote() {
        XCTAssertEqual(MarkdownStyler.spans(in: ">").map(\.role), [.quote, .syntax])
    }

    // MARK: - Lists

    func testEveryUnorderedMarkerIsStyled() {
        for marker in ["-", "*", "+"] {
            XCTAssertEqual(
                MarkdownStyler.spans(in: "\(marker) item"),
                [MarkdownStyleSpan(.listMarker, NSRange(location: 0, length: 2))],
                marker
            )
        }
    }

    func testAnOrderedMarkerIsStyledThroughItsSpace() {
        XCTAssertEqual(
            MarkdownStyler.spans(in: "12. item"),
            [MarkdownStyleSpan(.listMarker, NSRange(location: 0, length: 4))]
        )
        XCTAssertEqual(
            MarkdownStyler.spans(in: "1) item"),
            [MarkdownStyleSpan(.listMarker, NSRange(location: 0, length: 3))]
        )
    }

    func testEmphasisAtLineStartIsNotAListMarker() {
        XCTAssertEqual(MarkdownStyler.spans(in: "*italic*").map(\.role), [.italic, .syntax, .syntax])
    }

    func testALineOfDigitsWithoutADelimiterIsNotAList() {
        XCTAssertTrue(MarkdownStyler.spans(in: "2024 was a year").isEmpty)
        XCTAssertTrue(MarkdownStyler.spans(in: "1.no space").isEmpty)
    }

    func testListItemTextStillStylesItsInlineMarkup() {
        let spans = MarkdownStyler.spans(in: "- **bold**")
        XCTAssertEqual(spans.map(\.role), [.listMarker, .bold, .syntax, .syntax])
        XCTAssertEqual(spans[1].range, NSRange(location: 2, length: 8))
    }

    // MARK: - Task items

    func testATaskBoxIsStyledAsItsOwnThreeCharacterRun() {
        XCTAssertEqual(MarkdownStyler.spans(in: "- [ ] buy milk"), [
            MarkdownStyleSpan(.listMarker, NSRange(location: 0, length: 2)),
            MarkdownStyleSpan(.taskMarker(isChecked: false), NSRange(location: 2, length: 3))
        ])
        XCTAssertEqual(
            MarkdownStyler.spans(in: "- [x] buy milk").last,
            MarkdownStyleSpan(.taskMarker(isChecked: true), NSRange(location: 2, length: 3))
        )
    }

    func testAnUppercaseBoxAlsoReadsAsChecked() {
        XCTAssertEqual(MarkdownStyler.taskMarkers(in: "- [X] done").first?.isChecked, true)
    }

    func testEveryUnorderedMarkerCanCarryABox() {
        for marker in ["-", "*", "+"] {
            XCTAssertEqual(
                MarkdownStyler.taskMarkers(in: "\(marker) [ ] task"),
                [MarkdownTaskMarker(isChecked: false, markerOffset: 3)],
                marker
            )
        }
    }

    func testAnOrdinaryBulletCarriesNoBox() {
        XCTAssertTrue(MarkdownStyler.taskMarkers(in: "- plain\n- also plain").isEmpty)
    }

    func testAnOrderedItemIsNeverATaskItem() {
        XCTAssertTrue(MarkdownStyler.taskMarkers(in: "1. [ ] not a task").isEmpty)
    }

    func testTextThatOnlyLooksLikeABoxIsNotOne() {
        for source in ["- [z] no", "- [] no", "- [ x] no", "- [ ]no", "- x[ ] no", "[ ] no list"] {
            XCTAssertTrue(MarkdownStyler.taskMarkers(in: source).isEmpty, source)
        }
    }

    func testAnEmptyTaskItemIsStillATaskItem() {
        // What the footer's 체크리스트 control leaves behind on a blank line.
        XCTAssertEqual(
            MarkdownStyler.taskMarkers(in: "- [ ] "),
            [MarkdownTaskMarker(isChecked: false, markerOffset: 3)]
        )
        XCTAssertEqual(
            MarkdownStyler.taskMarkers(in: "- [ ]"),
            [MarkdownTaskMarker(isChecked: false, markerOffset: 3)]
        )
    }

    func testAListMayMixTaskItemsAndPlainBullets() {
        XCTAssertEqual(MarkdownStyler.taskMarkers(in: "- [ ] one\n- two\n- [x] three"), [
            MarkdownTaskMarker(isChecked: false, markerOffset: 3),
            MarkdownTaskMarker(isChecked: true, markerOffset: 19)
        ])
    }

    func testSpacesBetweenTheMarkerAndTheBoxAreAllowed() {
        XCTAssertEqual(
            MarkdownStyler.taskMarkers(in: "*   [ ]   spaced   out"),
            [MarkdownTaskMarker(isChecked: false, markerOffset: 5)]
        )
    }

    func testATaskItemsTextStillStylesItsInlineMarkup() {
        let spans = MarkdownStyler.spans(in: "- [ ] `code`")
        XCTAssertEqual(spans.map(\.role), [.listMarker, .taskMarker(isChecked: false), .inlineCode, .syntax, .syntax])
        XCTAssertEqual(spans[2].range, NSRange(location: 6, length: 6))
    }

    // MARK: - Offsets under Unicode and CRLF

    func testEveryMarkerOffsetPointsAtTheCharacterBetweenTheBrackets() {
        let source = """
        # Shopping

        - [ ] milk
          - [x] indented
        - [ ] eggs
        """
        let text = source as NSString
        let markers = MarkdownStyler.taskMarkers(in: source)
        XCTAssertEqual(markers.count, 3)
        for marker in markers {
            XCTAssertEqual(text.substring(with: marker.range).count, 3)
            XCTAssertEqual(text.character(at: marker.markerOffset - 1), unichar(UInt8(ascii: "[")))
            XCTAssertEqual(text.character(at: marker.markerOffset + 1), unichar(UInt8(ascii: "]")))
        }
    }

    func testOffsetsSurviveMultibyteTextEarlierInTheNote() throws {
        let source = "# 할 일 목록 🗒️\n\n- [ ] 우유 사기"
        let text = source as NSString
        let marker = try XCTUnwrap(MarkdownStyler.taskMarkers(in: source).first)
        XCTAssertEqual(text.substring(with: marker.range), "[ ]")
        // The emoji ahead of it is a surrogate pair plus a variation selector,
        // so a UTF-16 offset is three units past where a `Character` count would
        // have put it.
        XCTAssertEqual(marker.markerOffset, 17)
    }

    func testCRLFDoesNotSkewTheOffsets() {
        let source = "- [ ] one\r\n- [ ] two"
        XCTAssertEqual(MarkdownStyler.taskMarkers(in: source).map(\.markerOffset), [3, 14])
        XCTAssertEqual((source as NSString).substring(with: NSRange(location: 13, length: 3)), "[ ]")
    }

    func testAStyledSpanAlwaysAddressesRealCharacters() {
        let source = "# 제목 🗒️\r\n\r\n- [x] 완료 **굵게** `코드`\r\n\r\n> 인용\r\n\r\n```swift\r\nlet x = 1\r\n```"
        let text = source as NSString
        for span in MarkdownStyler.spans(in: source) {
            XCTAssertGreaterThan(span.range.length, 0, "\(span)")
            XCTAssertLessThanOrEqual(NSMaxRange(span.range), text.length, "\(span)")
            // Never split a surrogate pair: that would be a range the text
            // storage could not style.
            XCTAssertEqual(text.rangeOfComposedCharacterSequences(for: span.range), span.range, "\(span)")
        }
    }

    // MARK: - Inline constructs

    func testBoldCoversItsMarkersAndDimsThem() {
        XCTAssertEqual(MarkdownStyler.spans(in: "**bold**"), [
            MarkdownStyleSpan(.bold, NSRange(location: 0, length: 8)),
            MarkdownStyleSpan(.syntax, NSRange(location: 0, length: 2)),
            MarkdownStyleSpan(.syntax, NSRange(location: 6, length: 2))
        ])
    }

    func testItalicCoversItsMarkersAndDimsThem() {
        XCTAssertEqual(MarkdownStyler.spans(in: "*it*"), [
            MarkdownStyleSpan(.italic, NSRange(location: 0, length: 4)),
            MarkdownStyleSpan(.syntax, NSRange(location: 0, length: 1)),
            MarkdownStyleSpan(.syntax, NSRange(location: 3, length: 1))
        ])
    }

    func testInlineCodeCoversItsBackticks() {
        XCTAssertEqual(MarkdownStyler.spans(in: "`x`"), [
            MarkdownStyleSpan(.inlineCode, NSRange(location: 0, length: 3)),
            MarkdownStyleSpan(.syntax, NSRange(location: 0, length: 1)),
            MarkdownStyleSpan(.syntax, NSRange(location: 2, length: 1))
        ])
    }

    func testALinkStylesItsLabelAndDimsItsTarget() {
        XCTAssertEqual(MarkdownStyler.spans(in: "[docs](https://x.test)"), [
            MarkdownStyleSpan(.syntax, NSRange(location: 0, length: 1)),
            MarkdownStyleSpan(.link, NSRange(location: 1, length: 4)),
            MarkdownStyleSpan(.syntax, NSRange(location: 5, length: 2)),
            MarkdownStyleSpan(.linkTarget, NSRange(location: 7, length: 14)),
            MarkdownStyleSpan(.syntax, NSRange(location: 21, length: 1))
        ])
    }

    func testAnEmptyLinkStillDimsItsPunctuation() {
        XCTAssertEqual(MarkdownStyler.spans(in: "[]()").map(\.role), [.syntax, .syntax, .syntax])
    }

    func testUnderscoreEmphasisWorksAtWordBoundaries() {
        XCTAssertEqual(MarkdownStyler.spans(in: "_it_").first?.role, .italic)
        XCTAssertEqual(MarkdownStyler.spans(in: "__strong__").first?.role, .bold)
    }

    func testUnderscoresInsideAWordDoNotEmphasize() {
        XCTAssertTrue(MarkdownStyler.spans(in: "snake_case_name").isEmpty)
        XCTAssertTrue(MarkdownStyler.spans(in: "a_b_c").isEmpty)
    }

    func testCodeSuppressesEmphasisInsideIt() {
        let spans = MarkdownStyler.spans(in: "`a *b* c`")
        XCTAssertEqual(spans.map(\.role), [.inlineCode, .syntax, .syntax])
    }

    func testEmphasisNestsInsideEmphasis() {
        let spans = MarkdownStyler.spans(in: "**a `b`**")
        XCTAssertEqual(spans.map(\.role), [.bold, .syntax, .inlineCode, .syntax, .syntax, .syntax])
        XCTAssertEqual(spans[2].range, NSRange(location: 4, length: 3))
    }

    func testALinkLabelStillStylesItsOwnMarkup() {
        let spans = MarkdownStyler.spans(in: "[**b**](u)")
        XCTAssertEqual(
            spans.map(\.role),
            [.syntax, .link, .bold, .syntax, .syntax, .syntax, .linkTarget, .syntax]
        )
        // The label and the bold cover the same run; the label is the container,
        // so it is styled first.
        XCTAssertEqual(spans[1].range, NSRange(location: 1, length: 5))
        XCTAssertEqual(spans[2].range, NSRange(location: 1, length: 5))
    }

    /// The whole ordering contract in one assertion: a span never precedes the
    /// span that contains it, so the applier can layer them in the order given.
    func testSpansArriveOutermostFirstInDocumentOrder() {
        let source = "## a **b `c`** [d](e)"
        let spans = MarkdownStyler.spans(in: source)
        for (earlier, later) in zip(spans, spans.dropFirst()) {
            XCTAssertLessThanOrEqual(earlier.range.location, later.range.location, "\(earlier) then \(later)")
            if earlier.range.location == later.range.location {
                XCTAssertGreaterThanOrEqual(earlier.range.length, later.range.length)
            }
        }
    }

    // MARK: - Malformed syntax

    func testUnclosedMarkupIsLeftAlone() {
        for source in ["**bold", "*it", "`code", "[label", "[label](", "[label]x(y)", "__x"] {
            XCTAssertTrue(MarkdownStyler.spans(in: source).isEmpty, source)
        }
    }

    func testEmptyEmphasisIsNotEmphasis() {
        XCTAssertTrue(MarkdownStyler.spans(in: "a**** b").isEmpty)
        XCTAssertTrue(MarkdownStyler.spans(in: "**").isEmpty)
    }

    /// A line of nothing but three or more of one marker is a rule, whatever it
    /// would otherwise have been.
    func testARuleWinsOverEmptyEmphasis() {
        XCTAssertEqual(MarkdownStyler.spans(in: "****").map(\.role), [.rule])
        XCTAssertEqual(MarkdownStyler.spans(in: "***").map(\.role), [.rule])
    }

    func testAStrayBracketDoesNotSwallowTheRestOfTheLine() {
        XCTAssertEqual(MarkdownStyler.spans(in: "a ] b [ c").map(\.role), [])
    }

    // MARK: - Fenced code

    func testAFencedBlockStylesItsFencesAndItsBody() {
        let source = "```swift\nlet x = 1\n```"
        XCTAssertEqual(MarkdownStyler.spans(in: source), [
            MarkdownStyleSpan(.syntax, NSRange(location: 0, length: 8)),
            MarkdownStyleSpan(.codeBlock, NSRange(location: 9, length: 9)),
            MarkdownStyleSpan(.syntax, NSRange(location: 19, length: 3))
        ])
    }

    func testMarkupInsideAFenceIsNotStyled() {
        let spans = MarkdownStyler.spans(in: "```\n# not a heading **not bold**\n```")
        XCTAssertEqual(spans.map(\.role), [.syntax, .codeBlock, .syntax])
    }

    func testATildeFenceIsNotClosedByBackticks() {
        let spans = MarkdownStyler.spans(in: "~~~\n```\n~~~")
        XCTAssertEqual(spans.map(\.role), [.syntax, .codeBlock, .syntax])
    }

    func testAnUnterminatedFenceRunsToTheEnd() {
        let spans = MarkdownStyler.spans(in: "```\nstill code\nand still")
        XCTAssertEqual(spans.map(\.role), [.syntax, .codeBlock, .codeBlock])
    }

    func testATaskItemInsideAFenceIsNotClickable() {
        XCTAssertTrue(MarkdownStyler.taskMarkers(in: "```\n- [ ] not a box\n```").isEmpty)
    }

    // MARK: - A whole note

    func testAMixedDocumentStylesEveryBlockInOrder() {
        let source = """
        # Title

        Intro **line**.

        - a
        - [x] done

        1. first

        > quoted

        ```
        code
        ```

        ---
        """
        XCTAssertEqual(MarkdownStyler.spans(in: source).map(\.role), [
            .heading(level: 1), .syntax,
            .bold, .syntax, .syntax,
            .listMarker,
            .listMarker, .taskMarker(isChecked: true),
            .listMarker,
            .quote, .syntax,
            .syntax, .codeBlock, .syntax,
            .rule
        ])
    }
}
