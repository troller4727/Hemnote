import Foundation
import SwiftData

/// The fixed tab palette. Stored as a token so the model survives theme changes.
public enum NoteColor: String, CaseIterable, Codable, Sendable {
    case graphite
    case red
    case orange
    case green
    case blue
    case purple

    public var localizedTitle: String {
        switch self {
        case .graphite: return "그레이"
        case .red: return "빨강"
        case .orange: return "주황"
        case .green: return "초록"
        case .blue: return "파랑"
        case .purple: return "보라"
        }
    }
}

@Model
public final class Note {
    /// Stable identity, independent of the SwiftData persistent identifier.
    public var id: UUID = UUID()
    public var title: String = ""
    /// Markdown source, stored verbatim. The editor writes this text and the
    /// preview only reads it, so there is no separate rendered copy to migrate.
    public var body: String = ""
    public var colorToken: String = NoteColor.blue.rawValue
    public var sortOrder: Int = 0
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var isPinned: Bool = false

    public init(
        id: UUID = UUID(),
        title: String = "",
        body: String = "",
        color: NoteColor = .blue,
        sortOrder: Int = 0,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        isPinned: Bool = false
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.colorToken = color.rawValue
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isPinned = isPinned
    }

    public var color: NoteColor {
        get { NoteColor(rawValue: colorToken) ?? .blue }
        set { colorToken = newValue.rawValue }
    }

    /// Short label shown on the peek rail.
    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "새 노트" : trimmed
    }
}
