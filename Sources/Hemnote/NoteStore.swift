import Foundation
import SwiftData

/// SwiftData CRUD and tab ordering. All access stays on the main actor because
/// the rail and editor read the same objects.
@MainActor
public final class NoteStore {
    /// File name inside the app's own Application Support directory. Without an
    /// explicit URL SwiftData writes a shared `default.store` at the top of
    /// Application Support, which is not ours to own.
    ///
    /// Still `SideNote.store` after the rename to Hemnote: the legacy folder is
    /// copied over verbatim by `LegacyMigration`, and keeping the SQLite file
    /// (and its `-wal`/`-shm` siblings) under its original name means the copy
    /// never has to rename a live database.
    public static let storeFileName = "SideNote.store"

    public let container: ModelContainer
    public var context: ModelContext { container.mainContext }
    /// Where notes are written, or `nil` for an in-memory test store.
    public let storeURL: URL?

    /// `~/Library/Application Support/Hemnote`, created on demand.
    ///
    /// `nonisolated`: a `FileManager` lookup reads no actor state, and the
    /// attachment store needs the same directory without hopping to the main
    /// actor for it.
    public nonisolated static func defaultDirectory() throws -> URL {
        try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        .appendingPathComponent("Hemnote", isDirectory: true)
    }

    /// - Parameters:
    ///   - inMemory: tests use an isolated store that touches no file.
    ///   - directory: overrides the Application Support location; the directory
    ///     is created if missing and nothing already inside it is touched.
    public init(inMemory: Bool = false, directory: URL? = nil) throws {
        let configuration: ModelConfiguration
        if inMemory {
            storeURL = nil
            configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        } else {
            let folder = try directory ?? Self.defaultDirectory()
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(Self.storeFileName)
            storeURL = url
            configuration = ModelConfiguration(url: url)
        }
        container = try ModelContainer(for: Note.self, configurations: configuration)
    }

    /// All notes in tab order.
    public func notes() throws -> [Note] {
        try context.fetch(
            FetchDescriptor<Note>(sortBy: [SortDescriptor(\.sortOrder), SortDescriptor(\.createdAt)])
        )
    }

    @discardableResult
    public func createNote(title: String = "", body: String = "") throws -> Note {
        let next = (try notes().last?.sortOrder).map { $0 + 1 } ?? 0
        let note = Note(title: title, body: body, sortOrder: next)
        context.insert(note)
        try context.save()
        return note
    }

    public func update(_ note: Note, title: String? = nil, body: String? = nil) throws {
        if let title, title != note.title { note.title = title }
        if let body, body != note.body { note.body = body }
        note.updatedAt = Date()
        try context.save()
    }

    public func setColor(_ color: NoteColor, on note: Note) throws {
        note.color = color
        note.updatedAt = Date()
        try context.save()
    }

    public func setPinned(_ pinned: Bool, on note: Note) throws {
        note.isPinned = pinned
        note.updatedAt = Date()
        try context.save()
    }

    public func delete(_ note: Note) throws {
        context.delete(note)
        try context.save()
        try normalizeOrder()
    }

    /// Moves tabs the way SwiftUI's `onMove` reports them.
    public func move(fromOffsets source: IndexSet, toOffset destination: Int) throws {
        var ordered = try notes()
        ordered.move(fromOffsets: source, toOffset: destination)
        try apply(order: ordered)
    }

    private func normalizeOrder() throws {
        try apply(order: try notes())
    }

    private func apply(order: [Note]) throws {
        for (index, note) in order.enumerated() where note.sortOrder != index {
            note.sortOrder = index
        }
        try context.save()
    }
}
