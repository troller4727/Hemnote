import XCTest
@testable import SideNote

/// The controller side of per-note card sizes: which size the open card reports,
/// when it is written, and what a deleted note leaves behind.
@MainActor
final class SideNoteControllerCardSizeTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!
    private var settings: AppSettings!
    private var store: NoteStore!
    private var attachments: NoteAttachmentStore!
    private var controller: SideNoteController!
    private var notes: [Note] = []

    override func setUpWithError() throws {
        try super.setUpWithError()
        suiteName = "SideNoteControllerCardSizeTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        settings = AppSettings(defaults: defaults)
        store = try NoteStore(inMemory: true)
        // A temporary root, so `delete` can never reach the real attachments.
        attachments = NoteAttachmentStore(
            root: FileManager.default.temporaryDirectory
                .appendingPathComponent(suiteName, isDirectory: true)
        )
    }

    /// Two notes and a controller over them. Built per test rather than in
    /// `setUp`, which is not main-actor isolated.
    private func makeNotes() throws {
        notes = try (0..<2).map { try store.createNote(title: "Note \($0)") }
        controller = SideNoteController(settings: settings, store: store, attachments: attachments)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        controller = nil
        try? FileManager.default.removeItem(at: attachments.root)
        attachments = nil
        store = nil
        settings = nil
        defaults = nil
        notes = []
        super.tearDown()
    }

    func testWithNothingOpenTheCardSizeIsTheGlobalSetting() throws {
        try makeNotes()
        settings.panelWidth = 340
        settings.cardHeight = 420
        XCTAssertEqual(controller.cardSize, CGSize(width: 340, height: 420))
    }

    func testAnUnresizedNoteOpensAtTheGlobalSize() throws {
        try makeNotes()
        controller.select(notes[0])
        XCTAssertEqual(controller.cardSize, CGSize(width: 285, height: 300))
    }

    func testSelectingAnotherNoteSwitchesToItsOwnSize() throws {
        try makeNotes()
        settings.setCardSize(CGSize(width: 500, height: 600), for: notes[0].id)

        controller.select(notes[0])
        XCTAssertEqual(controller.cardSize, CGSize(width: 500, height: 600))

        controller.select(notes[1])
        XCTAssertEqual(controller.cardSize, CGSize(width: 285, height: 300), "the other note keeps the global size")

        controller.select(notes[0])
        XCTAssertEqual(controller.cardSize, CGSize(width: 500, height: 600))
    }

    func testTheGeometryUsedToPlaceTheCardCarriesTheSelectedNotesSize() throws {
        try makeNotes()
        settings.setCardSize(CGSize(width: 500, height: 600), for: notes[1].id)
        controller.select(notes[1])
        XCTAssertEqual(controller.geometry.cardWidth, 500)
        XCTAssertEqual(controller.geometry.cardHeight, 600)
    }

    func testADragShowsTheNewSizeLiveAndWritesNothingUntilItEnds() throws {
        try makeNotes()
        controller.select(notes[0])
        controller.resizeCard(to: CGSize(width: 430, height: 380))

        XCTAssertEqual(controller.cardSize, CGSize(width: 430, height: 380), "the live size wins while dragging")
        XCTAssertEqual(
            AppSettings(defaults: defaults).cardSize(for: notes[0].id),
            CGSize(width: 285, height: 300),
            "nothing is persisted mid-drag"
        )

        controller.commitCardSize()

        XCTAssertEqual(controller.cardSize, CGSize(width: 430, height: 380))
        XCTAssertEqual(
            AppSettings(defaults: defaults).cardSize(for: notes[0].id),
            CGSize(width: 430, height: 380),
            "the drop is written once, and survives a relaunch"
        )
        XCTAssertEqual(
            AppSettings(defaults: defaults).cardSize(for: notes[1].id),
            CGSize(width: 285, height: 300),
            "only the resized note is affected"
        )
    }

    func testResizingWithNothingOpenDoesNothing() throws {
        try makeNotes()
        controller.resizeCard(to: CGSize(width: 430, height: 380))
        controller.commitCardSize()
        XCTAssertEqual(controller.cardSize, CGSize(width: 285, height: 300))
        XCTAssertNil(defaults.dictionary(forKey: AppSettings.Key.cardWidths))
    }

    func testALiveSizeDoesNotFollowTheSelectionToAnotherNote() throws {
        try makeNotes()
        controller.select(notes[0])
        controller.resizeCard(to: CGSize(width: 430, height: 380))

        controller.select(notes[1])

        XCTAssertEqual(
            controller.cardSize,
            CGSize(width: 285, height: 300),
            "an in-flight resize belongs to the note it started on"
        )
    }

    func testDeletingANoteForgetsItsCardSize() throws {
        try makeNotes()
        settings.setCardSize(CGSize(width: 500, height: 600), for: notes[0].id)
        settings.setCardSize(CGSize(width: 320, height: 340), for: notes[1].id)

        controller.delete(notes[0])

        XCTAssertEqual(
            settings.cardSize(for: notes[0].id),
            CGSize(width: 285, height: 300),
            "a deleted note must not leave size data behind"
        )
        XCTAssertEqual(settings.cardSize(for: notes[1].id), CGSize(width: 320, height: 340))
    }

    func testTheDragArithmeticGoesThroughTheSameClampedGeometry() throws {
        try makeNotes()
        controller.select(notes[0])
        let start = controller.cardSize
        let grown = controller.resizedCard(
            from: start,
            byScreenDelta: CGSize(width: settings.side == .left ? 50 : -50, height: -50)
        )
        XCTAssertEqual(grown, CGSize(width: start.width + 50, height: start.height + 50))

        let clamped = controller.resizedCard(from: start, byScreenDelta: CGSize(width: 0, height: 100_000))
        XCTAssertEqual(clamped.height, CGFloat(AppSettings.cardHeightRange.lowerBound))
    }
}
