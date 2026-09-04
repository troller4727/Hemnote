import Foundation

/// One rendered block of a note's Markdown body.
///
/// Inline spans (bold, italic, links, inline code) are left as Markdown source
/// inside these cases: `AttributedString(markdown:)` already understands them,
/// so only block structure needs parsing here.
public enum MarkdownBlock: Equatable, Sendable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case unorderedList([MarkdownListItem])
    case orderedList(start: Int, items: [String])
    case quote([String])
    case codeBlock(language: String?, code: String)
    case rule
}

/// One item of an unordered list. An ordinary bullet carries only its text; a
/// GFM task item (`- [ ] buy milk`) also carries the state of its checkbox and
/// where that checkbox lives in the source.
public struct MarkdownListItem: Equatable, Sendable {
    public let text: String
    /// `nil` for an ordinary bullet, which stays noninteractive in the preview.
    public let checkbox: MarkdownCheckbox?

    public init(text: String, checkbox: MarkdownCheckbox? = nil) {
        self.text = text
        self.checkbox = checkbox
    }

    /// An ordinary bullet.
    public static func plain(_ text: String) -> MarkdownListItem {
        MarkdownListItem(text: text)
    }
}

/// A task item's checkbox: its state, and the offset of the one source
/// character a toggle rewrites.
///
/// The offset - not the item's text or its ordinal - is what identifies the
/// marker, so two items reading `- [ ] call back` toggle independently.
public struct MarkdownCheckbox: Equatable, Sendable {
    public let isChecked: Bool
    /// Character offset, from the start of the source, of the single character
    /// between the brackets.
    public let markerOffset: Int

    public init(isChecked: Bool, markerOffset: Int) {
        self.isChecked = isChecked
        self.markerOffset = markerOffset
    }
}

/// Line-based Markdown block parser. Pure and deterministic: same string in,
/// same blocks out, no locale or environment input.
///
/// ponytail: block-level CommonMark subset only - headings, paragraphs, lists,
/// quotes, fenced code, and rules. Nested lists, tables, and reference links
/// would need a real CommonMark implementation; add one only if notes start
/// needing them.
public enum MarkdownParser {
    public static func parse(_ source: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        let (lines, starts) = splitLines(source)
        var index = 0

        while index < lines.count {
            let line = lines[index]

            if let fence = codeFence(line) {
                index += 1
                var code: [String] = []
                while index < lines.count, codeFence(lines[index])?.marker != fence.marker {
                    code.append(lines[index])
                    index += 1
                }
                if index < lines.count { index += 1 } // closing fence
                blocks.append(.codeBlock(language: fence.language, code: code.joined(separator: "\n")))
                continue
            }

            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                index += 1
                continue
            }

            if isRule(line) {
                blocks.append(.rule)
                index += 1
                continue
            }

            if let heading = heading(line) {
                blocks.append(.heading(level: heading.level, text: heading.text))
                index += 1
                continue
            }

            if quoteContent(line) != nil {
                var quoted: [String] = []
                while index < lines.count, let content = quoteContent(lines[index]) {
                    quoted.append(content)
                    index += 1
                }
                blocks.append(.quote(quoted))
                continue
            }

            if unorderedItem(line, lineStart: starts[index]) != nil {
                var items: [MarkdownListItem] = []
                while index < lines.count,
                      let item = unorderedItem(lines[index], lineStart: starts[index]),
                      !isRule(lines[index]) {
                    items.append(item)
                    index += 1
                }
                blocks.append(.unorderedList(items))
                continue
            }

            if let first = orderedItem(line) {
                var items: [String] = []
                while index < lines.count, let item = orderedItem(lines[index]) {
                    items.append(item.text)
                    index += 1
                }
                blocks.append(.orderedList(start: first.number, items: items))
                continue
            }

            // Paragraph: consecutive lines that start no other block, joined so
            // a soft-wrapped source paragraph renders as one run of text.
            var paragraph: [String] = []
            while index < lines.count, isParagraphLine(lines[index]) {
                paragraph.append(lines[index].trimmingCharacters(in: .whitespaces))
                index += 1
            }
            blocks.append(.paragraph(paragraph.joined(separator: " ")))
        }

        return blocks
    }

    // MARK: - Line classification

    private static func isParagraphLine(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return false }
        return codeFence(line) == nil
            && !isRule(line)
            && heading(line) == nil
            && quoteContent(line) == nil
            && unorderedItem(line, lineStart: 0) == nil
            && orderedItem(line) == nil
    }

    /// Every line of `source` with the character offset it begins at, so a task
    /// item can record exactly where its checkbox lives.
    ///
    /// Splits on `Character.isNewline` rather than on `CharacterSet.newlines`,
    /// which would count the two halves of a CRLF as two separate breaks and
    /// leave the offsets - and a pasted Windows note's paragraphs - wrong. Swift
    /// already treats `\r\n` as one `Character`, and every offset here is a
    /// character offset, so the pair costs exactly one either way.
    static func splitLines(_ source: String) -> (text: [String], start: [Int]) {
        var texts: [String] = []
        var starts: [Int] = []
        var lineStart = source.startIndex
        var lineStartOffset = 0
        var cursor = source.startIndex
        var offset = 0

        while cursor < source.endIndex {
            guard source[cursor].isNewline else {
                cursor = source.index(after: cursor)
                offset += 1
                continue
            }
            texts.append(String(source[lineStart..<cursor]))
            starts.append(lineStartOffset)
            cursor = source.index(after: cursor)
            offset += 1
            lineStart = cursor
            lineStartOffset = offset
        }

        texts.append(String(source[lineStart...]))
        starts.append(lineStartOffset)
        return (texts, starts)
    }

    /// Up to three leading spaces keep a line at block level, as in CommonMark.
    private static func stripIndent(_ line: String) -> String? {
        var spaces = 0
        var rest = Substring(line)
        while let first = rest.first, first == " " {
            spaces += 1
            rest = rest.dropFirst()
        }
        return spaces <= 3 ? String(rest) : nil
    }

    private static func codeFence(_ line: String) -> (marker: Character, language: String?)? {
        guard let body = stripIndent(line), let marker = body.first, marker == "`" || marker == "~" else {
            return nil
        }
        let run = body.prefix { $0 == marker }
        guard run.count >= 3 else { return nil }
        let info = body.dropFirst(run.count).trimmingCharacters(in: .whitespaces)
        return (marker, info.isEmpty ? nil : info)
    }

    private static func isRule(_ line: String) -> Bool {
        guard let body = stripIndent(line), let marker = body.first,
              marker == "-" || marker == "*" || marker == "_" else { return false }
        let stripped = body.filter { !$0.isWhitespace }
        return stripped.count >= 3 && stripped.allSatisfy { $0 == marker }
    }

    private static func heading(_ line: String) -> (level: Int, text: String)? {
        guard let body = stripIndent(line), body.first == "#" else { return nil }
        let hashes = body.prefix { $0 == "#" }
        guard (1...6).contains(hashes.count) else { return nil }
        let rest = body.dropFirst(hashes.count)
        // `#hashtag` is not a heading; ATX needs a space (or nothing) after.
        guard rest.isEmpty || rest.first == " " || rest.first == "\t" else { return nil }
        var text = rest.trimmingCharacters(in: .whitespaces)
        // Optional closing sequence: `## Title ##`
        while text.hasSuffix("#") { text.removeLast() }
        return (hashes.count, text.trimmingCharacters(in: .whitespaces))
    }

    private static func quoteContent(_ line: String) -> String? {
        guard let body = stripIndent(line), body.first == ">" else { return nil }
        let rest = body.dropFirst()
        return rest.hasPrefix(" ") ? String(rest.dropFirst()) : String(rest)
    }

    /// An unordered-list item, and its checkbox when the item is a GFM task
    /// item. `lineStart` is the line's own offset in the source, which is what
    /// turns the checkbox's position in the line into a source offset.
    private static func unorderedItem(_ line: String, lineStart: Int) -> MarkdownListItem? {
        guard let body = stripIndent(line), let marker = body.first,
              marker == "-" || marker == "*" || marker == "+" else { return nil }
        let rest = body.dropFirst()
        guard let next = rest.first, next == " " || next == "\t" else { return nil }
        guard let task = taskMarker(rest) else {
            return .plain(rest.trimmingCharacters(in: .whitespaces))
        }
        // The indent `stripIndent` dropped is plain leading spaces, so the
        // characters it removed are exactly `line.count - body.count`.
        let indent = line.count - body.count
        return MarkdownListItem(
            text: task.text,
            checkbox: MarkdownCheckbox(
                isChecked: task.isChecked,
                markerOffset: lineStart + indent + 1 + task.offsetInRest
            )
        )
    }

    /// `[ ]`, `[x]`, or `[X]` at the head of a list item's content, per GFM.
    /// `offsetInRest` counts from the start of `rest` - the text just after the
    /// list marker - to the single character between the brackets.
    private static func taskMarker(
        _ rest: Substring
    ) -> (isChecked: Bool, text: String, offsetInRest: Int)? {
        let spaces = rest.prefix { $0 == " " || $0 == "\t" }
        var body = rest.dropFirst(spaces.count)
        guard body.first == "[" else { return nil }
        body = body.dropFirst()
        guard let state = body.first else { return nil }
        body = body.dropFirst()
        guard body.first == "]" else { return nil }
        body = body.dropFirst()
        // GFM wants whitespace after the box; an empty item ends the line there.
        guard body.isEmpty || body.first == " " || body.first == "\t" else { return nil }
        switch state {
        case MarkdownChecklist.unchecked:
            return (false, body.trimmingCharacters(in: .whitespaces), spaces.count + 1)
        case MarkdownChecklist.checked, "X":
            return (true, body.trimmingCharacters(in: .whitespaces), spaces.count + 1)
        default:
            return nil
        }
    }

    private static func orderedItem(_ line: String) -> (number: Int, text: String)? {
        guard let body = stripIndent(line) else { return nil }
        let digits = body.prefix { $0.isNumber }
        guard (1...9).contains(digits.count), let number = Int(digits) else { return nil }
        var rest = body.dropFirst(digits.count)
        guard let delimiter = rest.first, delimiter == "." || delimiter == ")" else { return nil }
        rest = rest.dropFirst()
        guard let next = rest.first, next == " " || next == "\t" else { return nil }
        return (number, rest.trimmingCharacters(in: .whitespaces))
    }
}

extension MarkdownBlock {
    /// Stable identity for `ForEach`. Blocks are rendered from a freshly parsed
    /// array every time, so the index is the identity.
    public struct Identified: Identifiable {
        public let id: Int
        public let block: MarkdownBlock
    }

    public static func identified(_ blocks: [MarkdownBlock]) -> [Identified] {
        blocks.enumerated().map { Identified(id: $0.offset, block: $0.element) }
    }
}

/// Toggling a task item's checkbox in the Markdown source.
///
/// A toggle rewrites exactly one character - the one between the brackets - so
/// every other byte of the note, including its indentation, its list marker,
/// and any duplicate wording, comes back unchanged.
public enum MarkdownChecklist {
    public static let unchecked: Character = " "
    public static let checked: Character = "x"

    /// `source` with the checkbox at `markerOffset` flipped, or `nil` when that
    /// offset no longer sits between a `[` and a `]`.
    ///
    /// The guard matters: a preview renders from a parse of the body, and the
    /// body can change underneath it. Re-parsing the current source and
    /// requiring the offset to still identify a real task item keeps a late
    /// click from rewriting an unrelated bracket pair.
    public static func toggled(_ source: String, at markerOffset: Int) -> String? {
        guard markerOffset > 0, markerOffset + 1 < source.count else { return nil }
        let isCurrentTaskMarker = MarkdownParser.parse(source).contains { block in
            guard case .unorderedList(let items) = block else { return false }
            return items.contains { $0.checkbox?.markerOffset == markerOffset }
        }
        guard isCurrentTaskMarker else { return nil }

        let marker = source.index(source.startIndex, offsetBy: markerOffset)
        guard source[source.index(before: marker)] == "[",
              source[source.index(after: marker)] == "]" else { return nil }

        let replacement: Character
        switch source[marker] {
        case unchecked: replacement = checked
        case checked, "X": replacement = unchecked
        default: return nil
        }

        var updated = source
        updated.replaceSubrange(marker...marker, with: String(replacement))
        return updated
    }
}
