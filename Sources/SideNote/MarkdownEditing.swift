import Foundation

/// The Markdown syntax the note footer can insert. Markdown source only: there
/// is no rich text, so every control here writes characters the live styler
/// already understands.
public enum MarkdownInsertion: String, CaseIterable, Identifiable, Sendable {
    case heading
    case bold
    case italic
    case inlineCode
    case bulletList
    case checklist
    case link

    public var id: String { rawValue }

    public var localizedTitle: String {
        switch self {
        case .heading: return localized("markdown.heading")
        case .bold: return localized("markdown.bold")
        case .italic: return localized("markdown.italic")
        case .inlineCode: return localized("markdown.inlineCode")
        case .bulletList: return localized("markdown.bulletList")
        case .checklist: return localized("markdown.checklist")
        case .link: return localized("markdown.link")
        }
    }

    public var symbolName: String {
        switch self {
        case .heading: return "number"
        case .bold: return "bold"
        case .italic: return "italic"
        case .inlineCode: return "chevron.left.forwardslash.chevron.right"
        case .bulletList: return "list.bullet"
        case .checklist: return "checklist"
        case .link: return "link"
        }
    }

    /// Markers that wrap the selection, or `nil` for a line-prefix insertion.
    var wrapper: String? {
        switch self {
        case .bold: return "**"
        case .italic: return "*"
        case .inlineCode: return "`"
        case .heading, .bulletList, .checklist, .link: return nil
        }
    }

    /// Prefix applied to every line the selection touches, or `nil`.
    var linePrefix: String? {
        switch self {
        case .heading: return "# "
        case .bulletList: return "- "
        case .checklist: return "- [ ] "
        case .bold, .italic, .inlineCode, .link: return nil
        }
    }
}

/// One replacement to perform on the editor's text, plus where the selection
/// should end up afterwards. Ranges are UTF-16 offsets, matching `NSTextView`.
public struct MarkdownTextEdit: Equatable, Sendable {
    /// Range of the original text to replace.
    public let range: NSRange
    public let replacement: String
    /// Selection in the *resulting* text.
    public let selection: NSRange

    public init(range: NSRange, replacement: String, selection: NSRange) {
        self.range = range
        self.replacement = replacement
        self.selection = selection
    }
}

/// Pure Markdown source transformations behind the note footer's formatting
/// controls. Nothing here touches AppKit, so every caret rule is unit-testable.
///
/// ponytail: wrap markers and line prefixes only, with a plain toggle. Nested
/// emphasis and heading level cycling would need real inline parsing; add that
/// only if notes start needing it.
public enum MarkdownEditing {
    /// The edit `insertion` performs on `text` for the current `selection`.
    public static func edit(
        _ insertion: MarkdownInsertion,
        in text: String,
        selection: NSRange
    ) -> MarkdownTextEdit {
        let source = text as NSString
        let range = clamp(selection, in: source)
        if let wrapper = insertion.wrapper {
            return wrap(wrapper, in: source, range: range)
        }
        if let prefix = insertion.linePrefix {
            return prefixLines(with: prefix, in: source, range: range)
        }
        return link(in: source, range: range)
    }

    /// Convenience for tests and for callers without a text view: the whole
    /// resulting text and its selection.
    public static func applying(
        _ insertion: MarkdownInsertion,
        to text: String,
        selection: NSRange
    ) -> (text: String, selection: NSRange) {
        let edit = edit(insertion, in: text, selection: selection)
        let updated = (text as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
        return (updated, edit.selection)
    }

    /// The edit Enter performs at `selection`, or `nil` when Enter should do
    /// exactly what it always does.
    ///
    /// Continuing a list is the whole of it: a new item repeats this one's
    /// indentation and marker, counts an ordered list on, and always opens a
    /// **fresh unchecked** box - finishing a checked item starts an unfinished
    /// one. An item with no text is not worth continuing, so Enter there drops
    /// the marker instead and leaves the list.
    ///
    /// Pure: `text` is read, never written. The caller applies the result
    /// through the normal text-input path so it costs one undo step and one
    /// autosave.
    public static func listContinuation(in text: String, selection: NSRange) -> MarkdownTextEdit? {
        // A selection replaced by a newline is ordinary editing, and so is a
        // caret sitting inside the marker itself.
        guard selection.length == 0 else { return nil }
        let source = text as NSString
        let caret = min(max(selection.location, 0), source.length)
        guard let item = MarkdownStyler.listItem(in: text, lineContaining: caret) else { return nil }

        var start = 0
        var end = 0
        var contentsEnd = 0
        source.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: caret, length: 0))
        let itemStart = NSMaxRange(item.prefix)
        guard caret >= itemStart else { return nil }

        let body = source.substring(with: NSRange(location: itemStart, length: contentsEnd - itemStart))
        guard !body.trimmingCharacters(in: .whitespaces).isEmpty else {
            let line = NSRange(location: start, length: contentsEnd - start)
            return MarkdownTextEdit(
                range: line,
                replacement: "",
                selection: NSRange(location: start, length: 0)
            )
        }

        let replacement = "\n" + item.continuation
        return MarkdownTextEdit(
            range: NSRange(location: caret, length: 0),
            replacement: replacement,
            selection: NSRange(location: caret + (replacement as NSString).length, length: 0)
        )
    }

    /// The edit that drops a pasted image into `text` at `selection`.
    ///
    /// The rules are what makes a paste *look* right in a live-preview editor:
    /// the selection is replaced, the `![](src)` gets a line of its own, and the
    /// caret lands on the line **after** it. The caret's line is the one showing
    /// raw Markdown, so leaving the caret on the image line would show the user
    /// `![](sidenote-attachment://…)` instead of the picture they just pasted.
    /// When there is text after the insertion point a blank line is opened for
    /// the caret rather than putting it in front of that text.
    ///
    /// Pure, so the caret arithmetic is testable without a pasteboard.
    public static func imageInsertion(
        in text: String,
        selection: NSRange,
        source: String
    ) -> MarkdownTextEdit {
        let string = text as NSString
        let range = clamp(selection, in: string)
        let newline: unichar = 0x0A

        let needsOwnLine = range.location > 0 && string.character(at: range.location - 1) != newline
        let lead = needsOwnLine ? "\n" : ""
        let markdown = "![](\(source))"

        let tail = NSMaxRange(range)
        let hasTail = tail < string.length
        let opensBlankLine = hasTail && string.character(at: tail) != newline
        let trail = opensBlankLine ? "\n\n" : "\n"

        let replacement = lead + markdown + trail
        let caret = range.location
            + (lead as NSString).length
            + (markdown as NSString).length
            + 1
        return MarkdownTextEdit(
            range: range,
            replacement: replacement,
            selection: NSRange(location: caret, length: 0)
        )
    }

    // MARK: - Insertions

    /// Wraps the selection in `marker`, or unwraps it when it is already
    /// wrapped. An empty selection leaves the caret between the two markers.
    private static func wrap(_ marker: String, in source: NSString, range: NSRange) -> MarkdownTextEdit {
        let selected = source.substring(with: range)
        let markerLength = (marker as NSString).length

        if selected.hasPrefix(marker), selected.hasSuffix(marker),
           (selected as NSString).length >= markerLength * 2 {
            let inner = (selected as NSString).substring(
                with: NSRange(location: markerLength, length: (selected as NSString).length - markerLength * 2)
            )
            return MarkdownTextEdit(
                range: range,
                replacement: inner,
                selection: NSRange(location: range.location, length: (inner as NSString).length)
            )
        }

        return MarkdownTextEdit(
            range: range,
            replacement: marker + selected + marker,
            selection: NSRange(location: range.location + markerLength, length: range.length)
        )
    }

    /// `[text](url)`. With a selection the caret lands in the empty URL slot;
    /// without one it lands in the empty label.
    private static func link(in source: NSString, range: NSRange) -> MarkdownTextEdit {
        let selected = source.substring(with: range)
        let replacement = "[\(selected)]()"
        let caret = range.length == 0
            ? range.location + 1
            : range.location + 1 + range.length + 2
        return MarkdownTextEdit(
            range: range,
            replacement: replacement,
            selection: NSRange(location: caret, length: 0)
        )
    }

    /// Adds `prefix` to every line the selection touches, or removes it when
    /// every one of those lines already has it.
    private static func prefixLines(
        with prefix: String,
        in source: NSString,
        range: NSRange
    ) -> MarkdownTextEdit {
        let lineRange = source.lineRange(for: range)
        let chunk = source.substring(with: lineRange)
        let hasTrailingNewline = chunk.hasSuffix("\n")
        let bodyText = hasTrailingNewline ? String(chunk.dropLast()) : chunk
        let lines = bodyText.components(separatedBy: "\n")

        let allPrefixed = lines.allSatisfy { $0.hasPrefix(prefix) }
        let updated = lines.map { line in
            allPrefixed ? String(line.dropFirst(prefix.count)) : prefix + line
        }
        let replacement = updated.joined(separator: "\n") + (hasTrailingNewline ? "\n" : "")

        let delta = (prefix as NSString).length * (allPrefixed ? -1 : 1)
        let selection: NSRange
        if range.length == 0 {
            // Keep the caret where the user left it, shifted by what the line
            // gained or lost, so typing continues in place.
            selection = NSRange(location: max(lineRange.location, range.location + delta), length: 0)
        } else {
            let bodyLength = (replacement as NSString).length - (hasTrailingNewline ? 1 : 0)
            selection = NSRange(location: lineRange.location, length: bodyLength)
        }
        return MarkdownTextEdit(range: lineRange, replacement: replacement, selection: selection)
    }

    /// A selection from a stale text view can point past the end; keep every
    /// range inside the string so `NSString` never raises.
    private static func clamp(_ range: NSRange, in source: NSString) -> NSRange {
        let location = min(max(range.location, 0), source.length)
        let length = min(max(range.length, 0), source.length - location)
        return NSRange(location: location, length: length)
    }
}
