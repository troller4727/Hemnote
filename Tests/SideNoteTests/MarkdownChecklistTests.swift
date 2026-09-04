import XCTest
@testable import SideNote

/// Task-list items: how they parse, and how one is toggled in the source.
///
/// The whole feature rests on one claim — a toggle rewrites exactly one
/// character — so most of these assert the *whole* resulting string rather than
/// just the item that changed.
final class MarkdownChecklistTests: XCTestCase {

    // MARK: - Parsing

    func testAnUnorderedItemWithABoxIsATaskItem() {
        XCTAssertEqual(
            MarkdownParser.parse("- [ ] buy milk"),
            [.unorderedList([
                MarkdownListItem(text: "buy milk", checkbox: MarkdownCheckbox(isChecked: false, markerOffset: 3))
            ])]
        )
        XCTAssertEqual(
            MarkdownParser.parse("- [x] buy milk"),
            [.unorderedList([
                MarkdownListItem(text: "buy milk", checkbox: MarkdownCheckbox(isChecked: true, markerOffset: 3))
            ])]
        )
    }

    func testAnUppercaseBoxAlsoReadsAsChecked() {
        guard case .unorderedList(let items)? = MarkdownParser.parse("- [X] done").first else {
            return XCTFail("expected a list")
        }
        XCTAssertEqual(items.first?.checkbox?.isChecked, true)
    }

    func testEveryUnorderedMarkerCanCarryABox() {
        for marker in ["-", "*", "+"] {
            guard case .unorderedList(let items)? = MarkdownParser.parse("\(marker) [ ] task").first else {
                return XCTFail("expected a list for \(marker)")
            }
            XCTAssertEqual(items.first?.checkbox, MarkdownCheckbox(isChecked: false, markerOffset: 3))
        }
    }

    func testAnOrdinaryBulletCarriesNoCheckbox() {
        XCTAssertEqual(
            MarkdownParser.parse("- plain\n- also plain"),
            [.unorderedList([.plain("plain"), .plain("also plain")])]
        )
    }

    func testAnOrderedItemIsNeverATaskItem() {
        // Ordered lists stay plain text, so `1. [ ] x` renders its brackets.
        XCTAssertEqual(
            MarkdownParser.parse("1. [ ] not a task"),
            [.orderedList(start: 1, items: ["[ ] not a task"])]
        )
    }

    func testTextThatOnlyLooksLikeABoxIsNotOne() {
        for source in ["- [z] no", "- [] no", "- [ x] no", "- [ ]no", "- x[ ] no"] {
            guard case .unorderedList(let items)? = MarkdownParser.parse(source).first else {
                return XCTFail("expected a list for \(source)")
            }
            XCTAssertNil(items.first?.checkbox, "\(source) must not become a checkbox")
        }
    }

    func testAnEmptyTaskItemIsStillATaskItem() {
        // What the footer's 체크리스트 control leaves behind on a blank line.
        guard case .unorderedList(let items)? = MarkdownParser.parse("- [ ] ").first else {
            return XCTFail("expected a list")
        }
        XCTAssertEqual(items.first, MarkdownListItem(
            text: "",
            checkbox: MarkdownCheckbox(isChecked: false, markerOffset: 3)
        ))
        XCTAssertNotNil(MarkdownParser.parse("- [ ]").first)
    }

    func testAListMayMixTaskItemsAndPlainBullets() {
        let source = "- [ ] one\n- two\n- [x] three"
        XCTAssertEqual(MarkdownParser.parse(source), [.unorderedList([
            MarkdownListItem(text: "one", checkbox: MarkdownCheckbox(isChecked: false, markerOffset: 3)),
            .plain("two"),
            MarkdownListItem(text: "three", checkbox: MarkdownCheckbox(isChecked: true, markerOffset: 19))
        ])])
    }

    // MARK: - Offsets

    func testEveryOffsetPointsAtTheCharacterBetweenTheBrackets() {
        let source = """
        # Shopping

        - [ ] milk
          - [x] indented
        - [ ] eggs
        """
        for offset in offsets(in: source) {
            let marker = source.index(source.startIndex, offsetBy: offset)
            XCTAssertEqual(source[source.index(before: marker)], "[")
            XCTAssertEqual(source[source.index(after: marker)], "]")
        }
    }

    func testOffsetsSurviveMultibyteTextEarlierInTheNote() throws {
        let source = "# 할 일 목록 🗒️\n\n- [ ] 우유 사기"
        let offset = try XCTUnwrap(offsets(in: source).first)
        let marker = source.index(source.startIndex, offsetBy: offset)
        XCTAssertEqual(source[source.index(before: marker)], "[")
        XCTAssertEqual(source[source.index(after: marker)], "]")
    }

    func testCRLFDoesNotSkewTheOffsets() {
        // Swift counts `\r\n` as one `Character`, so the second line starts at
        // character 10 - which is exactly what the toggle indexes by.
        let source = "- [ ] one\r\n- [ ] two"
        XCTAssertEqual(offsets(in: source), [3, 13])
        XCTAssertEqual(MarkdownParser.splitLines(source).text, ["- [ ] one", "- [ ] two"])
    }

    func testSplitLinesAgreesWithTheOffsetsItReports() {
        for source in ["a\nb", "a\r\nb", "a\rb", "", "\n", "trailing\n", "- [ ] x\n\n- [x] y"] {
            let (texts, starts) = MarkdownParser.splitLines(source)
            XCTAssertEqual(texts.count, starts.count)
            for (text, start) in zip(texts, starts) {
                let from = source.index(source.startIndex, offsetBy: start)
                let to = source.index(from, offsetBy: text.count)
                XCTAssertEqual(String(source[from..<to]), text, "for \(source.debugDescription)")
            }
        }
    }

    // MARK: - Toggling

    func testTogglingFlipsOnlyTheOneMarker() {
        XCTAssertEqual(MarkdownChecklist.toggled("- [ ] milk", at: 3), "- [x] milk")
        XCTAssertEqual(MarkdownChecklist.toggled("- [x] milk", at: 3), "- [ ] milk")
        XCTAssertEqual(MarkdownChecklist.toggled("- [X] milk", at: 3), "- [ ] milk")
    }

    func testTogglingLeavesEveryOtherCharacterAlone() throws {
        let source = """
        # 할 일

        *   [ ]   spaced   out
          - [x] indented **bold** `code`

        > quoted
        """
        let toggled = try XCTUnwrap(MarkdownChecklist.toggled(source, at: offsets(in: source)[0]))
        XCTAssertEqual(
            toggled.replacingOccurrences(of: "*   [x]", with: "*   [ ]"),
            source,
            "only the marker character may differ"
        )
        XCTAssertEqual(toggled.count, source.count, "the source must not grow or shrink")
    }

    func testTwoIdenticalItemsToggleIndependently() {
        let source = "- [ ] call back\n- [ ] call back"
        let markers = offsets(in: source)
        XCTAssertEqual(MarkdownChecklist.toggled(source, at: markers[1]), "- [ ] call back\n- [x] call back")
        XCTAssertEqual(MarkdownChecklist.toggled(source, at: markers[0]), "- [x] call back\n- [ ] call back")
    }

    func testTogglingIsItsOwnInverse() throws {
        let source = "- [ ] a\n- [x] b\n- [ ] c"
        for offset in offsets(in: source) {
            let once = try XCTUnwrap(MarkdownChecklist.toggled(source, at: offset))
            XCTAssertNotEqual(once, source)
            XCTAssertEqual(MarkdownChecklist.toggled(once, at: offset), source)
        }
    }

    func testTheParsedStateFollowsTheToggle() throws {
        let original = "- [ ] a\n- [ ] b"
        let source = try XCTUnwrap(MarkdownChecklist.toggled(original, at: offsets(in: original)[1]))
        guard case .unorderedList(let items)? = MarkdownParser.parse(source).first else {
            return XCTFail("expected a list")
        }
        XCTAssertEqual(items.map { $0.checkbox?.isChecked }, [false, true])
        XCTAssertEqual(items.map(\.text), ["a", "b"], "the item text must be untouched")
    }

    func testAStaleOrJunkOffsetWritesNothing() {
        let source = "- [ ] milk"
        // Not between brackets, off either end, or pointing at plain text.
        for offset in [-1, 0, 1, 2, 4, 6, 9, 10, 99] {
            XCTAssertNil(MarkdownChecklist.toggled(source, at: offset), "offset \(offset)")
        }
        XCTAssertNil(MarkdownChecklist.toggled("", at: 0))
        // A body edited since the preview rendered: the offset is in range but
        // no longer sits in a box.
        XCTAssertNil(MarkdownChecklist.toggled("plain text here", at: 3))
        // Brackets alone are not enough: a stale offset must not toggle a pair
        // that now belongs to ordinary prose or an ordinary list item.
        XCTAssertNil(MarkdownChecklist.toggled("aa[ ] plain", at: 3))
        XCTAssertNil(MarkdownChecklist.toggled("- plain [ ] box", at: 9))
    }

    func testAnEmptyBoxSlotIsRefusedRatherThanGuessed() {
        XCTAssertNil(MarkdownChecklist.toggled("- [z] milk", at: 3))
    }

    private func offsets(in source: String) -> [Int] {
        MarkdownParser.parse(source).flatMap { block -> [Int] in
            guard case .unorderedList(let items) = block else { return [] }
            return items.compactMap { $0.checkbox?.markerOffset }
        }
    }
}
