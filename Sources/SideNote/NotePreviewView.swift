import SwiftUI

/// Which pane the note editor shows.
public enum NoteEditorMode: String, CaseIterable, Equatable, Sendable {
    case edit
    case preview

    public var localizedTitle: String {
        switch self {
        case .edit: return "편집"
        case .preview: return "미리보기"
        }
    }
}

/// Editor pane selection, kept pure so the "always open in edit" rule is
/// testable. Opening or switching notes returns to `edit`, so a tab click still
/// accepts typing immediately.
public struct NoteEditorModeState: Equatable, Sendable {
    public private(set) var mode: NoteEditorMode = .edit
    public private(set) var noteID: UUID?

    public init() {}

    public mutating func select(noteID id: UUID) {
        guard id != noteID else { return }
        noteID = id
        mode = .edit
    }

    public mutating func show(_ mode: NoteEditorMode) {
        self.mode = mode
    }
}

/// Read-only render of a note's Markdown source. Never writes back: the stored
/// body is the source of truth and the preview only reads it.
struct NotePreviewView: View {
    let source: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(MarkdownBlock.identified(MarkdownParser.parse(source))) { item in
                    block(item.block)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .textSelection(.enabled)
        .accessibilityIdentifier("note-body-preview")
    }

    @ViewBuilder
    private func block(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(Self.inline(text))
                .font(.system(size: Self.headingSize(level), weight: .semibold))
                .padding(.top, level <= 2 ? 4 : 0)

        case .paragraph(let text):
            Text(Self.inline(text))
                .font(.system(size: 13))

        case .unorderedList(let items):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    listRow(marker: "•", text: item)
                }
            }

        case .orderedList(let start, let items):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { offset, item in
                    listRow(marker: "\(start + offset).", text: item)
                }
            }

        case .quote(let lines):
            HStack(alignment: .top, spacing: 8) {
                Rectangle()
                    .fill(.secondary)
                    .frame(width: 3)
                Text(Self.inline(lines.joined(separator: "\n")))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)

        case .codeBlock(_, let code):
            Text(code)
                .font(.system(size: 12, design: .monospaced))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))

        case .rule:
            Divider()
        }
    }

    private func listRow(marker: String, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(marker)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            Text(Self.inline(text))
                .font(.system(size: 13))
        }
    }

    private static func headingSize(_ level: Int) -> CGFloat {
        switch level {
        case 1: return 20
        case 2: return 17
        case 3: return 15
        default: return 13
        }
    }

    /// Inline spans come from Foundation's own Markdown support; only block
    /// structure is parsed locally. `Text` ignores the code intent, so it is
    /// mapped to a monospaced run here.
    static func inline(_ source: String) -> AttributedString {
        guard var attributed = try? AttributedString(
            markdown: source,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) else {
            return AttributedString(source)
        }
        for run in attributed.runs where run.inlinePresentationIntent?.contains(.code) == true {
            attributed[run.range].font = .system(size: 12.5, design: .monospaced)
        }
        return attributed
    }
}
