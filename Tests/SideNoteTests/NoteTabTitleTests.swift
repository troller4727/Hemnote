import XCTest
@testable import SideNote

/// The upright tab label is derived, never stored: shortening a title for a
/// 94 pt tab must not shorten the note.
final class NoteTabTitleTests: XCTestCase {
    func testAShortTitleIsUsedWhole() {
        XCTAssertEqual(Note(title: "회의").tabTitle, "회의")
        XCTAssertEqual(Note(title: "abcdef").tabTitle, "abcdef")
    }

    func testAnEmptyTitleFallsBackToThePlaceholder() {
        Localizer.shared.language = .korean
        defer { Localizer.shared.language = .system }
        XCTAssertEqual(Note(title: "   ").tabTitle, "새 노트")
        XCTAssertEqual(Note(title: "").tabTitle, Note(title: "").displayTitle)
    }

    /// The placeholder must read whole on the tab in every language, not elide.
    func testTheUntitledTabLabelFitsInEveryLanguage() {
        defer { Localizer.shared.language = .system }
        for language in [AppLanguage.korean, .english] {
            Localizer.shared.language = language
            let label = Note(title: "").tabTitle
            XCTAssertLessThanOrEqual(label.count, Note.tabTitleLimit, "\(language)")
            XCTAssertFalse(label.hasSuffix("…"), "\(language)")
        }
        Localizer.shared.language = .english
        XCTAssertEqual(Note(title: "").tabTitle, "Note")
        XCTAssertEqual(Note(title: "").displayTitle, "New Note", "menus and tooltips keep the full placeholder")
    }

    func testALongTitleIsElidedForTheTab() {
        let note = Note(title: "다음 분기 로드맵 초안")
        XCTAssertEqual(note.tabTitle.count, Note.tabTitleLimit)
        XCTAssertTrue(note.tabTitle.hasSuffix("…"))
    }

    func testEndingTheTitleNeverTouchesTheStoredValue() {
        let long = "다음 분기 로드맵 초안"
        let note = Note(title: long)
        _ = note.tabTitle
        XCTAssertEqual(note.title, long, "the tab label must not write back")
        XCTAssertEqual(note.displayTitle, long, "menus and tooltips still show the whole title")
    }

    func testShorteningIsReversibleBecauseItIsDerived() {
        let note = Note(title: "다음 분기 로드맵 초안")
        XCTAssertTrue(note.tabTitle.hasSuffix("…"))
        note.title = "초안"
        XCTAssertEqual(note.tabTitle, "초안", "restoring a short title restores the whole label")
    }

    func testLeadingAndTrailingWhitespaceIsTrimmedBeforeEliding() {
        XCTAssertEqual(Note(title: "  회의록  ").tabTitle, "회의록")
    }
}
