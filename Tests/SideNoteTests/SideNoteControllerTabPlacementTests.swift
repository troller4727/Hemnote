import XCTest
@testable import SideNote

@MainActor
final class SideNoteControllerTabPlacementTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!
    private var settings: AppSettings!
    private var store: NoteStore!
    private var attachments: NoteAttachmentStore!

    override func setUpWithError() throws {
        try super.setUpWithError()
        suiteName = "SideNoteControllerTabPlacementTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        settings = AppSettings(defaults: defaults)
        settings.railPosition = 0.5
        store = try NoteStore(inMemory: true)
        // A temporary root, so `delete` can never reach the real attachments.
        attachments = NoteAttachmentStore(
            root: FileManager.default.temporaryDirectory
                .appendingPathComponent(suiteName, isDirectory: true)
        )
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: attachments.root)
        attachments = nil
        store = nil
        settings = nil
        defaults = nil
        super.tearDown()
    }

    func testCreatingANoteDoesNotMoveExistingLegacyTabs() throws {
        let original = try makeNotes(count: 3)
        let controller = SideNoteController(settings: settings, store: store, attachments: attachments)
        let before = positions(of: original, in: controller)

        controller.newNote()

        assertPositions(of: original, equalTo: before, in: controller)
        for note in original {
            XCTAssertNotNil(settings.tabPosition(for: note.id), "legacy positions must become stable per-tab positions")
        }
    }

    func testDeletingANoteDoesNotMoveTheRemainingLegacyTabs() throws {
        let original = try makeNotes(count: 3)
        let controller = SideNoteController(settings: settings, store: store, attachments: attachments)
        let survivors = [original[0], original[2]]
        let before = positions(of: survivors, in: controller)

        controller.delete(original[1])

        assertPositions(of: survivors, equalTo: before, in: controller)
        XCTAssertNil(settings.tabPosition(for: original[1].id), "a deleted note must not leave placement data behind")
    }

    func testReorderingNotesDoesNotMoveTheirTabs() throws {
        let original = try makeNotes(count: 3)
        let controller = SideNoteController(settings: settings, store: store, attachments: attachments)
        let before = positions(of: original, in: controller)

        controller.move(fromOffsets: IndexSet(integer: 0), toOffset: 3)

        assertPositions(of: original, equalTo: before, in: controller)
    }

    private func makeNotes(count: Int) throws -> [Note] {
        try (0..<count).map { try store.createNote(title: "Note \($0)") }
    }

    private func positions(of notes: [Note], in controller: SideNoteController) -> [UUID: Double] {
        Dictionary(uniqueKeysWithValues: notes.map { ($0.id, controller.tabPosition(for: $0)) })
    }

    private func assertPositions(
        of notes: [Note],
        equalTo expected: [UUID: Double],
        in controller: SideNoteController,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for note in notes {
            let expectedPosition = expected[note.id] ?? .nan
            XCTAssertEqual(controller.tabPosition(for: note), expectedPosition, accuracy: 0.000_001, file: file, line: line)
        }
    }
}
