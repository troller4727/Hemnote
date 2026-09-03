import SwiftData
import XCTest
@testable import SideNote

@MainActor
final class NoteStoreTests: XCTestCase {
    private var store: NoteStore!

    override func setUpWithError() throws {
        try super.setUpWithError()
        store = try NoteStore(inMemory: true)
    }

    override func tearDown() {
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

    func testPaletteIsFixedAndStable() {
        XCTAssertEqual(
            NoteColor.allCases.map(\.rawValue),
            ["graphite", "red", "orange", "green", "blue", "purple"]
        )
    }
}
