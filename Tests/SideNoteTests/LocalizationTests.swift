import XCTest
@testable import SideNote

final class LocalizationTests: XCTestCase {
    override func tearDown() {
        Localizer.shared.language = .system
        super.tearDown()
    }

    /// The compiled table for one language, straight from the app bundle.
    private func table(_ language: AppLanguage) throws -> [String: String] {
        let bundle = Localizer.bundle(for: language)
        XCTAssertNotEqual(bundle, Bundle(for: Localizer.self), "\(language) must ship its own .lproj")
        let url = try XCTUnwrap(bundle.url(forResource: "Localizable", withExtension: "strings"))
        return try XCTUnwrap(NSDictionary(contentsOf: url) as? [String: String])
    }

    func testKoreanAndEnglishHaveTheSameKeys() throws {
        let korean = try table(.korean)
        let english = try table(.english)
        XCTAssertFalse(korean.isEmpty)
        XCTAssertEqual(Set(korean.keys), Set(english.keys))
        for (key, value) in korean.merging(english, uniquingKeysWith: { $0 + $1 }) {
            XCTAssertFalse(value.isEmpty, key)
        }
    }

    /// Every `localized("…")` call in the app sources names a catalog key, so a
    /// typo cannot ship as a raw key on screen.
    func testEverySourceKeyIsInTheCatalog() throws {
        let keys = Set(try table(.english).keys)
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/SideNote")
        let files = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        XCTAssertFalse(files.isEmpty)
        let pattern = try NSRegularExpression(pattern: #"localized\("([^"]+)"\)"#)
        var used = Set<String>()
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                used.insert(String(text[Range(match.range(at: 1), in: text)!]))
            }
        }
        XCTAssertFalse(used.isEmpty)
        XCTAssertEqual(used.subtracting(keys), [], "keys used in code but missing from the catalog")
    }

    func testSwitchingLanguageChangesStringsImmediately() {
        Localizer.shared.language = .korean
        XCTAssertEqual(localized("menu.newNote"), "새 노트")
        XCTAssertEqual(PanelSide.left.localizedTitle, "왼쪽")
        XCTAssertEqual(Note(title: "").displayTitle, "새 노트")

        Localizer.shared.language = .english
        XCTAssertEqual(localized("menu.newNote"), "New Note")
        XCTAssertEqual(PanelSide.left.localizedTitle, "Left")
        XCTAssertEqual(MarkdownInsertion.heading.localizedTitle, "Heading")
        XCTAssertEqual(Note(title: "").displayTitle, "New Note")
    }

    /// The Settings window title follows the app language, not the macOS one.
    func testSettingsWindowTitleFollowsAppLanguage() {
        Localizer.shared.language = .korean
        XCTAssertEqual(localized("settings.windowTitle"), "SideNote 설정")
        Localizer.shared.language = .english
        XCTAssertEqual(localized("settings.windowTitle"), "SideNote Settings")
    }
}
