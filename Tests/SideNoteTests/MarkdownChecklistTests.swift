import XCTest
@testable import SideNote

/// Toggling a task box in the Markdown source, and mapping a click onto one.
///
/// The whole feature rests on one claim - a toggle rewrites exactly one
/// character - so most of these assert the *whole* resulting string rather than
/// just the item that changed.
final class MarkdownChecklistTests: XCTestCase {

    // MARK: - Toggling

    func testTogglingFlipsOnlyTheOneMarker() {
        XCTAssertEqual(MarkdownChecklist.toggled("- [ ] milk", at: 3), "- [x] milk")
        XCTAssertEqual(MarkdownChecklist.toggled("- [x] milk", at: 3), "- [ ] milk")
        XCTAssertEqual(MarkdownChecklist.toggled("- [X] milk", at: 3), "- [ ] milk")
    }

    func testTheEditIsOneCharacterWide() throws {
        let edit = try XCTUnwrap(MarkdownChecklist.toggle("- [ ] milk", at: 3))
        XCTAssertEqual(edit.range, NSRange(location: 3, length: 1))
        XCTAssertEqual(edit.replacement, "x")
        XCTAssertEqual(try XCTUnwrap(MarkdownChecklist.toggle("- [x] milk", at: 3)).replacement, " ")
    }

    func testTogglingLeavesEveryOtherCharacterAlone() throws {
        let source = """
        # 할 일

        *   [ ]   spaced   out
          - [x] indented **bold** `code`

        > quoted
        """
        let offsets = MarkdownStyler.taskMarkers(in: source).map(\.markerOffset)
        let toggled = try XCTUnwrap(MarkdownChecklist.toggled(source, at: offsets[0]))
        XCTAssertEqual(
            toggled.replacingOccurrences(of: "*   [x]", with: "*   [ ]"),
            source,
            "only the marker character may differ"
        )
        XCTAssertEqual(toggled.count, source.count, "the source must not grow or shrink")
    }

    func testTwoIdenticalItemsToggleIndependently() {
        let source = "- [ ] call back\n- [ ] call back"
        let offsets = MarkdownStyler.taskMarkers(in: source).map(\.markerOffset)
        XCTAssertEqual(MarkdownChecklist.toggled(source, at: offsets[1]), "- [ ] call back\n- [x] call back")
        XCTAssertEqual(MarkdownChecklist.toggled(source, at: offsets[0]), "- [x] call back\n- [ ] call back")
    }

    func testTogglingIsItsOwnInverse() throws {
        let source = "- [ ] a\n- [x] b\n- [ ] c"
        for offset in MarkdownStyler.taskMarkers(in: source).map(\.markerOffset) {
            let once = try XCTUnwrap(MarkdownChecklist.toggled(source, at: offset))
            XCTAssertNotEqual(once, source)
            XCTAssertEqual(MarkdownChecklist.toggled(once, at: offset), source)
        }
    }

    func testTheStyledStateFollowsTheToggle() throws {
        let original = "- [ ] a\n- [ ] b"
        let offsets = MarkdownStyler.taskMarkers(in: original).map(\.markerOffset)
        let source = try XCTUnwrap(MarkdownChecklist.toggled(original, at: offsets[1]))
        XCTAssertEqual(MarkdownStyler.taskMarkers(in: source), [
            MarkdownTaskMarker(isChecked: false, markerOffset: 3),
            MarkdownTaskMarker(isChecked: true, markerOffset: 11)
        ])
    }

    func testTogglingSurvivesMultibyteTextEarlierInTheNote() throws {
        let source = "# 할 일 목록 🗒️\n\n- [ ] 우유 사기"
        let offset = try XCTUnwrap(MarkdownStyler.taskMarkers(in: source).first).markerOffset
        XCTAssertEqual(
            MarkdownChecklist.toggled(source, at: offset),
            "# 할 일 목록 🗒️\n\n- [x] 우유 사기"
        )
    }

    func testTogglingSurvivesCRLFSource() throws {
        let source = "- [ ] one\r\n- [ ] two"
        let offsets = MarkdownStyler.taskMarkers(in: source).map(\.markerOffset)
        XCTAssertEqual(MarkdownChecklist.toggled(source, at: offsets[1]), "- [ ] one\r\n- [x] two")
    }

    // MARK: - Stale and junk offsets

    func testAStaleOrJunkOffsetWritesNothing() {
        let source = "- [ ] milk"
        // Off either end, on a bracket, or pointing at plain text.
        for offset in [-1, 0, 1, 2, 4, 6, 9, 10, 99] {
            XCTAssertNil(MarkdownChecklist.toggled(source, at: offset), "offset \(offset)")
            XCTAssertNil(MarkdownChecklist.toggle(source, at: offset), "offset \(offset)")
        }
        XCTAssertNil(MarkdownChecklist.toggled("", at: 0))
        // A body edited since the offset was read: in range, but no longer a box.
        XCTAssertNil(MarkdownChecklist.toggled("plain text here", at: 3))
        // Brackets alone are not enough: a stale offset must not toggle a pair
        // that now belongs to ordinary prose or an ordinary list item.
        XCTAssertNil(MarkdownChecklist.toggled("aa[ ] plain", at: 3))
        XCTAssertNil(MarkdownChecklist.toggled("- plain [ ] box", at: 9))
        // Nor one that is now inside a fenced code block.
        XCTAssertNil(MarkdownChecklist.toggled("```\n- [ ] milk\n```", at: 7))
    }

    func testAnEmptyBoxSlotIsRefusedRatherThanGuessed() {
        XCTAssertNil(MarkdownChecklist.toggled("- [z] milk", at: 3))
    }

    // MARK: - Click hit mapping

    func testOnlyTheThreeMarkerCharactersAreAClickTarget() {
        let source = "- [ ] buy milk"
        for index in 0..<(source as NSString).length {
            let marker = MarkdownStyler.taskMarker(in: source, containing: index)
            if (2...4).contains(index) {
                XCTAssertEqual(marker, MarkdownTaskMarker(isChecked: false, markerOffset: 3), "index \(index)")
            } else {
                XCTAssertNil(marker, "index \(index) is ordinary text")
            }
        }
    }

    func testAClickAnywhereOnTheBoxFindsTheSameMarker() {
        let source = "- [x] a\n- [ ] b"
        for index in 10...12 {
            XCTAssertEqual(
                MarkdownStyler.taskMarker(in: source, containing: index),
                MarkdownTaskMarker(isChecked: false, markerOffset: 11)
            )
        }
    }

    func testAClickOnADuplicateItemFindsItsOwnMarker() {
        let source = "- [ ] call back\n- [ ] call back"
        XCTAssertEqual(MarkdownStyler.taskMarker(in: source, containing: 3)?.markerOffset, 3)
        XCTAssertEqual(MarkdownStyler.taskMarker(in: source, containing: 19)?.markerOffset, 19)
    }

    func testAClickOutsideTheSourceFindsNothing() {
        XCTAssertNil(MarkdownStyler.taskMarker(in: "- [ ] a", containing: -1))
        XCTAssertNil(MarkdownStyler.taskMarker(in: "- [ ] a", containing: 99))
        XCTAssertNil(MarkdownStyler.taskMarker(in: "", containing: 0))
    }

    /// A click reports the box under the pointer; the toggle re-derives it from
    /// the current source. Round-tripping the two is what the text view does.
    func testAClickedMarkerIsAlwaysToggleable() throws {
        let source = "- [ ] 우유\r\n  * [X] 계란\n+ [x] 빵"
        for marker in MarkdownStyler.taskMarkers(in: source) {
            for index in marker.range.location..<NSMaxRange(marker.range) {
                let hit = try XCTUnwrap(MarkdownStyler.taskMarker(in: source, containing: index))
                XCTAssertEqual(hit, marker)
                XCTAssertNotNil(MarkdownChecklist.toggle(source, at: hit.markerOffset))
            }
        }
    }
}
