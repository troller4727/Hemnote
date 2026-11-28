import SwiftData
import XCTest
@testable import SideNote

@MainActor
final class NoteStoreTests: XCTestCase {
    private var store: NoteStore!

    override func setUpWithError() throws {
        try super.setUpWithError()
        store = try NoteStore(inMemory: true)
        // The untitled placeholder is asserted in Korean; pin it so the run
        // does not depend on the machine's system language.
        Localizer.shared.language = .korean
    }

    override func tearDown() {
        Localizer.shared.language = .system
        store = nil
        super.tearDown()
    }

    func testNewStoreIsEmpty() throws {
        XCTAssertTrue(try store.notes().isEmpty)
    }

    func testCreateAppendsInOrder() throws {
        let first = try store.createNote(title: "A")
        let second = try store.createNote(title: "B")
        let third = try store.createNote(title: "C")
        XCTAssertEqual(try store.notes().map(\.title), ["A", "B", "C"])
        XCTAssertEqual([first.sortOrder, second.sortOrder, third.sortOrder], [0, 1, 2])
        XCTAssertNotEqual(first.id, second.id)
    }

    func testCreatedNotesHaveDefaults() throws {
        let note = try store.createNote()
        XCTAssertEqual(note.color, .blue)
        XCTAssertFalse(note.isPinned)
        XCTAssertEqual(note.body, "")
        XCTAssertEqual(note.displayTitle, "새 노트", "an untitled note still needs a rail label")
    }

    func testUpdateEditsTitleAndBodyAndStampsTheDate() throws {
        let note = try store.createNote(title: "old")
        let before = note.updatedAt
        try store.update(note, title: "new", body: "hello")
        XCTAssertEqual(note.title, "new")
        XCTAssertEqual(note.body, "hello")
        XCTAssertGreaterThanOrEqual(note.updatedAt, before)
        XCTAssertEqual(try store.notes().first?.body, "hello")
    }

    func testColorAndPinRoundTripThroughTheStore() throws {
        let note = try store.createNote()
        try store.setColor(.purple, on: note)
        try store.setPinned(true, on: note)
        let reloaded = try XCTUnwrap(try store.notes().first)
        XCTAssertEqual(reloaded.color, .purple)
        XCTAssertEqual(reloaded.colorToken, "purple")
        XCTAssertTrue(reloaded.isPinned)
    }

    func testUnknownColorTokenFallsBackToBlue() throws {
        let note = try store.createNote()
        note.colorToken = "chartreuse"
        XCTAssertEqual(note.color, .blue)
    }

    func testDeleteRemovesTheNoteAndClosesTheGapInSortOrder() throws {
        try store.createNote(title: "A")
        let b = try store.createNote(title: "B")
        try store.createNote(title: "C")
        try store.delete(b)
        let remaining = try store.notes()
        XCTAssertEqual(remaining.map(\.title), ["A", "C"])
        XCTAssertEqual(remaining.map(\.sortOrder), [0, 1])
    }

    func testMoveReordersTabs() throws {
        try store.createNote(title: "A")
        try store.createNote(title: "B")
        try store.createNote(title: "C")

        try store.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        XCTAssertEqual(try store.notes().map(\.title), ["C", "A", "B"])
        XCTAssertEqual(try store.notes().map(\.sortOrder), [0, 1, 2])

        try store.move(fromOffsets: IndexSet(integer: 0), toOffset: 3)
        XCTAssertEqual(try store.notes().map(\.title), ["A", "B", "C"])
    }

    func testOrderSurvivesARefetch() throws {
        try store.createNote(title: "A")
        try store.createNote(title: "B")
        try store.move(fromOffsets: IndexSet(integer: 1), toOffset: 0)
        XCTAssertEqual(try store.notes().map(\.title), ["B", "A"])
        XCTAssertEqual(try store.notes().map(\.title), ["B", "A"])
    }

    func testDisplayTitleTrimsWhitespace() throws {
        let note = try store.createNote(title: "   ")
        XCTAssertEqual(note.displayTitle, "새 노트")
        try store.update(note, title: "  회의록  ")
        XCTAssertEqual(note.displayTitle, "회의록")
    }

    // MARK: - Store location

    func testInMemoryStoreTouchesNoFile() {
        XCTAssertNil(store.storeURL, "test stores must not reach the filesystem")
    }

    func testOnDiskStoreLivesInTheGivenAppSpecificDirectory() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SideNoteStoreTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let disk = try NoteStore(directory: directory)
        try disk.createNote(title: "persisted")

        let url = try XCTUnwrap(disk.storeURL)
        XCTAssertEqual(url, directory.appendingPathComponent(NoteStore.storeFileName))
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "the store file must be written where we said")
    }

    func testOnDiskStoreCreatesAMissingDirectory() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SideNoteStoreTests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("nested", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory.deletingLastPathComponent()) }

        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
        _ = try NoteStore(directory: directory)
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path))
    }

    func testOnDiskStoreDoesNotWriteAGenericDefaultStoreBesideItself() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SideNoteStoreTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let disk = try NoteStore(directory: directory)
        try disk.createNote(title: "persisted")

        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertFalse(
            names.contains { $0.hasPrefix("default.store") },
            "SwiftData must not fall back to the shared default.store: \(names)"
        )
        XCTAssertTrue(names.contains(NoteStore.storeFileName))
    }

    func testNotesSurviveReopeningTheSameDirectory() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SideNoteStoreTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let first = try NoteStore(directory: directory)
        try first.createNote(title: "A")
        let pinned = try first.createNote(title: "B")
        try first.setPinned(true, on: pinned)
        try first.setColor(.orange, on: pinned)

        let reopened = try NoteStore(directory: directory)
        let notes = try reopened.notes()
        XCTAssertEqual(notes.map(\.title), ["A", "B"])
        XCTAssertEqual(notes.last?.isPinned, true)
        XCTAssertEqual(notes.last?.color, .orange)
    }

    func testDefaultDirectoryIsTheAppsOwnApplicationSupportFolder() throws {
        let directory = try NoteStore.defaultDirectory()
        XCTAssertEqual(directory.lastPathComponent, "SideNote")
        XCTAssertEqual(
            directory.deletingLastPathComponent().lastPathComponent,
            "Application Support"
        )
    }

    func testPaletteIsFixedAndStable() {
        XCTAssertEqual(
            NoteColor.allCases.map(\.rawValue),
            ["graphite", "red", "orange", "green", "blue", "purple"]
        )
    }
}
