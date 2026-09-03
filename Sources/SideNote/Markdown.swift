import Foundation

/// One rendered block of a note's Markdown body.
///
/// Inline spans (bold, italic, links, inline code) are left as Markdown source
/// inside these cases: `AttributedString(markdown:)` already understands them,
/// so only block structure needs parsing here.
public enum MarkdownBlock: Equatable, Sendable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case unorderedList([String])
    case orderedList(start: Int, items: [String])
    case quote([String])
    case codeBlock(language: String?, code: String)
    case rule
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
        let lines = source.components(separatedBy: .newlines)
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

            if unorderedItem(line) != nil {
                var items: [String] = []
                while index < lines.count, let item = unorderedItem(lines[index]), !isRule(lines[index]) {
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
            && unorderedItem(line) == nil
            && orderedItem(line) == nil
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

    private static func unorderedItem(_ line: String) -> String? {
        guard let body = stripIndent(line), let marker = body.first,
              marker == "-" || marker == "*" || marker == "+" else { return nil }
        let rest = body.dropFirst()
        guard let next = rest.first, next == " " || next == "\t" else { return nil }
        return rest.trimmingCharacters(in: .whitespaces)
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
