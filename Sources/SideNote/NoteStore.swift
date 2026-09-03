import Foundation
import SwiftData

/// SwiftData CRUD and tab ordering. All access stays on the main actor because
/// the rail and editor read the same objects.
@MainActor
public final class NoteStore {
    public let container: ModelContainer
    public var context: ModelContext { container.mainContext }

    public init(inMemory: Bool = false) throws {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: inMemory)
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
