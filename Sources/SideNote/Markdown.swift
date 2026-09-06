import Foundation

/// What one run of the Markdown source is, visually.
///
/// A role is a *display* decision, never a model one: the note body stays the
/// verbatim source, and these spans are re-derived from it on every change.
public enum MarkdownStyleRole: Equatable, Sendable {
    case heading(level: Int)
    case bold
    case italic
    case inlineCode
    case codeBlock
    case quote
    case rule
    /// A list bullet or number, including the space after it.
    case listMarker
    /// The three characters of a GFM task box - `[`, its state, `]`.
    case taskMarker(isChecked: Bool)
    /// A link's label text.
    case link
    /// A link's URL, between the parentheses.
    case linkTarget
    /// A whole `![alt](src)` run, carrying the UTF-16 range of its `src` so the
    /// image list needs no second scan of the line.
    case image(target: NSRange)
    /// A syntax marker that stays visible but is pushed into the background:
    /// the `#`, the `**`, the backticks, the `>`, the brackets.
    case syntax
}

/// One styling span: a UTF-16 range of the source and what it should look like.
///
/// UTF-16 because that is the only unit `NSTextView`, `NSTextStorage`, and
/// `NSLayoutManager` speak. Keeping the pure model in the same unit means the
/// AppKit bridge does no offset conversion at all, so there is nowhere for an
/// emoji or a CRLF to shift a range by one.
public struct MarkdownStyleSpan: Equatable, Sendable {
    public let role: MarkdownStyleRole
    public let range: NSRange

    public init(_ role: MarkdownStyleRole, _ range: NSRange) {
        self.role = role
        self.range = range
    }
}

/// A GFM task box found in the source: its state, and the UTF-16 offset of the
/// single character a toggle rewrites.
///
/// The offset - not the item's text or its ordinal - identifies the marker, so
/// two items reading `- [ ] call back` toggle independently.
public struct MarkdownTaskMarker: Equatable, Sendable {
    public let isChecked: Bool
    /// UTF-16 offset of the character between the brackets.
    public let markerOffset: Int

    public init(isChecked: Bool, markerOffset: Int) {
        self.isChecked = isChecked
        self.markerOffset = markerOffset
    }

    /// The whole `[ ]` triple - the only part of the line a click may toggle.
    public var range: NSRange { NSRange(location: markerOffset - 1, length: 3) }
}

/// One list item's shape, in source offsets: what a line already carries in
/// front of its text, and what the *next* item has to repeat.
///
/// This is what Enter continues. It is derived from the same span scan as the
/// styling, so there is no second understanding of what a list item is.
public struct MarkdownListItem: Equatable, Sendable {
    /// Indentation, list marker, and - for a task item - its box and the space
    /// after it. The item's own text starts at the end of this range.
    public let prefix: NSRange
    /// The prefix a following item needs: the same indentation and marker, the
    /// next ordinal for an ordered list, and a fresh **unchecked** box for a
    /// task item regardless of what this one's box holds.
    public let continuation: String

    public init(prefix: NSRange, continuation: String) {
        self.prefix = prefix
        self.continuation = continuation
    }
}

/// One `![alt](src)` in the source: the whole run, and what it points at.
///
/// The range is what preview replaces with a picture and what the caret's line
/// hands back as raw text, so it is the run *including* both delimiters.
public struct MarkdownImage: Equatable, Sendable {
    /// The whole `![alt](src)` run.
    public let range: NSRange
    /// The text between the parentheses, verbatim - it is only ever a candidate
    /// until `NoteAttachmentStore` says it resolves.
    public let source: String

    public init(range: NSRange, source: String) {
        self.range = range
        self.source = source
    }
}

/// Turns Markdown source into display spans over that same source.
///
/// Pure and deterministic: same string in, same spans out, no locale or
/// environment input, and the source is never rewritten. This is the whole of
/// SideNote's Markdown understanding - there is no second parser, no rendered
/// copy, and nothing to keep in sync.
///
/// ponytail: a line-oriented CommonMark subset - headings, lists, task items,
/// quotes, fenced code, rules, and the four inline constructs. Nested lists,
/// tables, reference links, and setext headings would need a real CommonMark
/// implementation; add one only if notes start needing them.
public enum MarkdownStyler {
    /// Every styling span for `source`, in **outermost-first document order**:
    /// ascending by location, and for equal locations the longer range first.
    ///
    /// That order is the contract the applier relies on: a construct is styled
    /// before the delimiters and nested spans inside it, so dimming a `**` lands
    /// on top of the bold it belongs to rather than under it.
    public static func spans(in source: String) -> [MarkdownStyleSpan] {
        var pass = Pass(text: source as NSString)
        pass.run()
        return pass.sorted()
    }

    /// Every task box in `source`, in document order.
    public static func taskMarkers(in source: String) -> [MarkdownTaskMarker] {
        spans(in: source).compactMap { span in
            guard case .taskMarker(let isChecked) = span.role else { return nil }
            return MarkdownTaskMarker(isChecked: isChecked, markerOffset: span.range.location + 1)
        }
    }

    /// Every image in `source`, in document order.
    public static func images(in source: String) -> [MarkdownImage] {
        let text = source as NSString
        return spans(in: source).compactMap { span in
            guard case .image(let target) = span.role else { return nil }
            return MarkdownImage(range: span.range, source: text.substring(with: target))
        }
    }

    /// The task box whose `[ ]` triple contains `utf16Index`, if any. This is
    /// the click target: the marker and nothing else on the line.
    public static func taskMarker(in source: String, containing utf16Index: Int) -> MarkdownTaskMarker? {
        taskMarkers(in: source).first { NSLocationInRange(utf16Index, $0.range) }
    }

    /// The list item the line containing `utf16Index` begins, or `nil` when that
    /// line is not a list item at all - including when it only looks like one
    /// because it sits inside a fenced code block.
    public static func listItem(in source: String, lineContaining utf16Index: Int) -> MarkdownListItem? {
        let text = source as NSString
        guard utf16Index >= 0, utf16Index <= text.length else { return nil }
        var start = 0
        var end = 0
        var contentsEnd = 0
        text.getLineStart(
            &start,
            end: &end,
            contentsEnd: &contentsEnd,
            for: NSRange(location: utf16Index, length: 0)
        )
        let content = NSRange(location: start, length: contentsEnd - start)
        guard content.length > 0 else { return nil }

        var marker: NSRange?
        var task: NSRange?
        for span in spans(in: source) where NSIntersectionRange(span.range, content).length > 0 {
            switch span.role {
            // List-looking text inside a fence is code, and Enter must leave it
            // exactly as typed.
            case .codeBlock: return nil
            case .listMarker where marker == nil: marker = span.range
            case .taskMarker(_) where task == nil: task = span.range
            default: break
            }
        }
        guard let marker else { return nil }

        var prefixEnd = NSMaxRange(marker)
        if let task {
            prefixEnd = NSMaxRange(task)
            // GFM puts a space after the box; take it, so the next item's text
            // starts where this one's does.
            if prefixEnd < contentsEnd, isSpaceOrTab(text.character(at: prefixEnd)) { prefixEnd += 1 }
        }

        let indent = text.substring(with: NSRange(location: start, length: marker.location - start))
        let continuation = indent + nextMarker(text.substring(with: marker)) + (task == nil ? "" : "[ ] ")
        return MarkdownListItem(
            prefix: NSRange(location: start, length: prefixEnd - start),
            continuation: continuation
        )
    }

    /// The marker a following item carries: an ordered one counts on, keeping
    /// its digits' delimiter and trailing space; every other marker repeats.
    private static func nextMarker(_ marker: String) -> String {
        let characters = Array(marker)
        var digits = ""
        var index = 0
        while index < characters.count, characters[index].isASCII, characters[index].isNumber {
            digits.append(characters[index])
            index += 1
        }
        guard !digits.isEmpty, let ordinal = Int(digits) else { return marker }
        return "\(ordinal + 1)" + String(characters[index...])
    }

    private static func isSpaceOrTab(_ character: unichar) -> Bool {
        character == 0x20 || character == 0x09
    }

    // MARK: - Concealment

    /// The UTF-16 ranges hidden in preview presentation: every syntax marker,
    /// link target, and the list bullet in front of a task box *except* on the
    /// lines `selection` touches, which stay raw so they can be edited as the
    /// source they are. Ordinary list bullets and numbers remain visible.
    ///
    /// `hidingImages` holds the start offsets of the `![alt](src)` runs the view
    /// has actually loaded a picture for. Those runs are concealed whole, so the
    /// drawn image stands in their place; an image the view could *not* load -
    /// a missing or corrupt file, an `http` URL, anything outside the store -
    /// is left entirely raw, delimiters and all, so it can be read and fixed.
    /// That is why the decision is passed in rather than derived here: whether a
    /// file loads is not something a pure function of the source can know.
    ///
    /// Pass `nil` for `selection` - an unfocused editor - to conceal the whole
    /// note. Nothing here rewrites a character: these are ranges the AppKit side
    /// draws as zero-width, so every offset in them is still a source offset.
    public static func concealedRanges(
        in source: String,
        revealing selection: NSRange?,
        hidingImages: Set<Int> = []
    ) -> [NSRange] {
        let text = source as NSString
        let allSpans = spans(in: source)
        let revealed = selection.map { range -> NSRange in
            let location = min(max(range.location, 0), text.length)
            let length = min(max(range.length, 0), text.length - location)
            return text.lineRange(for: NSRange(location: location, length: length))
        }
        let taskLines = allSpans.compactMap { span -> NSRange? in
            guard case .taskMarker = span.role else { return nil }
            return text.lineRange(for: NSRange(location: span.range.location, length: 0))
        }
        let imageRanges = allSpans.compactMap { span -> NSRange? in
            guard case .image = span.role else { return nil }
            return span.range
        }
        return allSpans.filter { span in
            if case .image = span.role {
                guard hidingImages.contains(span.range.location) else { return false }
                return revealed.map { NSIntersectionRange(span.range, $0).length == 0 } ?? true
            }
            // A marker inside an image run belongs to that run, not to itself:
            // either the whole run became a picture above, or it stays raw.
            if imageRanges.contains(where: { NSIntersectionRange(span.range, $0).length > 0 }) {
                return false
            }
            switch span.role {
            case .syntax, .linkTarget: break
            case .listMarker:
                // A preview task is represented by the drawn square alone.
                // Suppressing the marker glyphs removes both the bullet and its
                // following space without changing their source offsets.
                guard taskLines.contains(where: {
                    NSIntersectionRange(span.range, $0).length > 0
                }) else { return false }
            default: return false
            }
            if let revealed, NSIntersectionRange(span.range, revealed).length > 0 { return false }
            // A fence line is nothing *but* syntax, so concealing it would leave
            // a blank line where the block's edge should be - and an unclosed
            // fence would vanish entirely.
            return !isWholeLineContent(span.range, in: text)
        }.map(\.range)
    }

    private static func isWholeLineContent(_ range: NSRange, in text: NSString) -> Bool {
        var start = 0
        var end = 0
        var contentsEnd = 0
        text.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: range.location, length: 0))
        return range.location == start && NSMaxRange(range) == contentsEnd
    }

    // MARK: - The scan

    private struct Pass {
        let text: NSString
        var spans: [MarkdownStyleSpan] = []

        mutating func run() {
            var openFence: unichar?
            for content in Self.lineContents(in: text) {
                if let fence = openFence {
                    if fenceMarker(content) == fence {
                        emit(.syntax, content)
                        openFence = nil
                    } else {
                        emit(.codeBlock, content)
                    }
                    continue
                }
                if let fence = fenceMarker(content) {
                    emit(.syntax, content)
                    openFence = fence
                    continue
                }
                block(content)
            }
        }

        /// Classifies one line and styles it, then hands its text to `inline`.
        mutating func block(_ content: NSRange) {
            guard content.length > 0 else { return }
            // Four or more leading spaces is indented code in CommonMark, which
            // this subset has never rendered; leave the line as ordinary text.
            guard let body = stripIndent(content), body.length > 0 else {
                inline(content)
                return
            }

            if isRule(body) {
                emit(.rule, content)
                return
            }

            if let heading = heading(body) {
                emit(.heading(level: heading.level), content)
                emit(.syntax, NSRange(location: body.location, length: heading.prefixLength))
                inline(dropping(heading.prefixLength, from: body))
                return
            }

            if let prefix = quotePrefix(body) {
                emit(.quote, content)
                emit(.syntax, NSRange(location: body.location, length: prefix))
                inline(dropping(prefix, from: body))
                return
            }

            if let markerLength = unorderedMarker(body) {
                emit(.listMarker, NSRange(location: body.location, length: markerLength))
                let rest = dropping(markerLength, from: body)
                if let task = taskBox(rest) {
                    emit(.taskMarker(isChecked: task.isChecked), NSRange(location: task.location, length: 3))
                    inline(NSRange(location: task.end, length: NSMaxRange(rest) - task.end))
                } else {
                    inline(rest)
                }
                return
            }

            if let markerLength = orderedMarker(body) {
                emit(.listMarker, NSRange(location: body.location, length: markerLength))
                inline(dropping(markerLength, from: body))
                return
            }

            inline(content)
        }

        /// Emphasis, inline code, and links inside one line's text. Recurses
        /// into each construct's content, so `**bold with *stress***` styles
        /// both. The inner range is always strictly shorter, so it terminates.
        mutating func inline(_ range: NSRange) {
            var index = range.location
            let end = NSMaxRange(range)

            while index < end {
                switch text.character(at: index) {
                case .backtick:
                    if let close = find(.backtick, from: index + 1, to: end) {
                        emit(.inlineCode, NSRange(location: index, length: close - index + 1))
                        emit(.syntax, NSRange(location: index, length: 1))
                        emit(.syntax, NSRange(location: close, length: 1))
                        index = close + 1
                        continue
                    }

                // `![alt](src)` is one run: the picture stands for the whole
                // thing, so it is matched before the `[` that follows can be
                // taken for a link on its own.
                case .bang:
                    if index + 1 < end, text.character(at: index + 1) == .leftBracket,
                       let link = link(from: index + 1, to: end) {
                        emit(.image(target: link.target), NSRange(location: index, length: link.end - index))
                        emit(.syntax, NSRange(location: index, length: 2))
                        emit(.syntax, NSRange(location: NSMaxRange(link.label), length: 2))
                        emit(.linkTarget, link.target)
                        emit(.syntax, NSRange(location: link.end - 1, length: 1))
                        index = link.end
                        continue
                    }

                case .leftBracket:
                    if let link = link(from: index, to: end) {
                        emit(.link, link.label)
                        emit(.syntax, NSRange(location: index, length: 1))
                        emit(.syntax, NSRange(location: NSMaxRange(link.label), length: 2))
                        emit(.linkTarget, link.target)
                        emit(.syntax, NSRange(location: link.end - 1, length: 1))
                        inline(link.label)
                        index = link.end
                        continue
                    }

                case let delimiter where delimiter == .asterisk || delimiter == .underscore:
                    if let emphasis = emphasis(at: index, to: end, delimiter: delimiter) {
                        let width = emphasis.markerLength
                        emit(
                            emphasis.isStrong ? .bold : .italic,
                            NSRange(location: index, length: emphasis.end - index)
                        )
                        emit(.syntax, NSRange(location: index, length: width))
                        emit(.syntax, NSRange(location: emphasis.end - width, length: width))
                        inline(NSRange(
                            location: index + width,
                            length: emphasis.end - width - (index + width)
                        ))
                        index = emphasis.end
                        continue
                    }

                default:
                    break
                }
                index += 1
            }
        }

        // MARK: Emission

        mutating func emit(_ role: MarkdownStyleRole, _ range: NSRange) {
            guard range.length > 0 else { return }
            spans.append(MarkdownStyleSpan(role, range))
        }

        /// Outermost-first document order, with the emission index breaking a
        /// tie so the result is fully determined by the input.
        func sorted() -> [MarkdownStyleSpan] {
            spans.enumerated().sorted { lhs, rhs in
                if lhs.element.range.location != rhs.element.range.location {
                    return lhs.element.range.location < rhs.element.range.location
                }
                if lhs.element.range.length != rhs.element.range.length {
                    return lhs.element.range.length > rhs.element.range.length
                }
                return lhs.offset < rhs.offset
            }.map(\.element)
        }

        // MARK: Line classification

        /// Every line's content range - the line without its terminator.
        /// `getLineStart` treats CRLF as the single break it is, so a Windows
        /// note's offsets are the ones the text view will hand back.
        static func lineContents(in text: NSString) -> [NSRange] {
            var contents: [NSRange] = []
            var index = 0
            while index < text.length {
                var start = 0
                var end = 0
                var contentsEnd = 0
                text.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: index, length: 0))
                contents.append(NSRange(location: start, length: contentsEnd - start))
                guard end > index else { break }
                index = end
            }
            return contents
        }

        /// Up to three leading spaces keep a line at block level, as in
        /// CommonMark. `nil` past that.
        func stripIndent(_ range: NSRange) -> NSRange? {
            var index = range.location
            let end = NSMaxRange(range)
            while index < end, text.character(at: index) == .space { index += 1 }
            guard index - range.location <= 3 else { return nil }
            return NSRange(location: index, length: end - index)
        }

        func dropping(_ count: Int, from range: NSRange) -> NSRange {
            NSRange(location: range.location + count, length: range.length - count)
        }

        /// The fence character when `content` opens or closes a fenced block.
        func fenceMarker(_ content: NSRange) -> unichar? {
            guard let body = stripIndent(content), body.length >= 3 else { return nil }
            let marker = text.character(at: body.location)
            guard marker == .backtick || marker == .tilde else { return nil }
            var run = 0
            var index = body.location
            while index < NSMaxRange(body), text.character(at: index) == marker {
                index += 1
                run += 1
            }
            return run >= 3 ? marker : nil
        }

        func isRule(_ body: NSRange) -> Bool {
            let marker = text.character(at: body.location)
            guard marker == .dash || marker == .asterisk || marker == .underscore else { return false }
            var count = 0
            for index in body.location..<NSMaxRange(body) {
                let character = text.character(at: index)
                if character == .space || character == .tab { continue }
                guard character == marker else { return false }
                count += 1
            }
            return count >= 3
        }

        /// An ATX heading needs a space (or the end of the line) after its
        /// hashes, so `#hashtag` stays prose.
        func heading(_ body: NSRange) -> (level: Int, prefixLength: Int)? {
            var index = body.location
            let end = NSMaxRange(body)
            while index < end, text.character(at: index) == .hash { index += 1 }
            let level = index - body.location
            guard (1...6).contains(level) else { return nil }
            guard index == end || isSpaceOrTab(text.character(at: index)) else { return nil }
            return (level, index == end ? level : level + 1)
        }

        func quotePrefix(_ body: NSRange) -> Int? {
            guard text.character(at: body.location) == .greaterThan else { return nil }
            let next = body.location + 1
            if next < NSMaxRange(body), isSpaceOrTab(text.character(at: next)) { return 2 }
            return 1
        }

        func unorderedMarker(_ body: NSRange) -> Int? {
            guard body.length >= 2 else { return nil }
            let marker = text.character(at: body.location)
            guard marker == .dash || marker == .asterisk || marker == .plus else { return nil }
            guard isSpaceOrTab(text.character(at: body.location + 1)) else { return nil }
            return 2
        }

        func orderedMarker(_ body: NSRange) -> Int? {
            var index = body.location
            let end = NSMaxRange(body)
            while index < end, isDigit(text.character(at: index)) { index += 1 }
            let digits = index - body.location
            guard (1...9).contains(digits), index < end else { return nil }
            let delimiter = text.character(at: index)
            guard delimiter == .period || delimiter == .rightParen else { return nil }
            guard index + 1 < end, isSpaceOrTab(text.character(at: index + 1)) else { return nil }
            return digits + 2
        }

        /// `[ ]`, `[x]`, or `[X]` at the head of a list item's content, per GFM.
        func taskBox(_ rest: NSRange) -> (location: Int, isChecked: Bool, end: Int)? {
            var index = rest.location
            let end = NSMaxRange(rest)
            while index < end, isSpaceOrTab(text.character(at: index)) { index += 1 }
            guard index + 2 < end else { return nil }
            guard text.character(at: index) == .leftBracket,
                  text.character(at: index + 2) == .rightBracket else { return nil }
            let isChecked: Bool
            switch text.character(at: index + 1) {
            case .space: isChecked = false
            case .lowerX, .upperX: isChecked = true
            default: return nil
            }
            // GFM wants whitespace after the box; an empty item ends the line.
            let after = index + 3
            guard after == end || isSpaceOrTab(text.character(at: after)) else { return nil }
            return (index, isChecked, after)
        }

        // MARK: Inline helpers

        func find(_ character: unichar, from start: Int, to end: Int) -> Int? {
            var index = start
            while index < end {
                if text.character(at: index) == character { return index }
                index += 1
            }
            return nil
        }

        func link(from start: Int, to end: Int) -> (label: NSRange, target: NSRange, end: Int)? {
            guard let close = find(.rightBracket, from: start + 1, to: end) else { return nil }
            guard close + 1 < end, text.character(at: close + 1) == .leftParen else { return nil }
            guard let closeParen = find(.rightParen, from: close + 2, to: end) else { return nil }
            return (
                NSRange(location: start + 1, length: close - start - 1),
                NSRange(location: close + 2, length: closeParen - close - 2),
                closeParen + 1
            )
        }

        func emphasis(
            at start: Int,
            to end: Int,
            delimiter: unichar
        ) -> (isStrong: Bool, markerLength: Int, end: Int)? {
            let isStrong = start + 1 < end && text.character(at: start + 1) == delimiter
            let width = isStrong ? 2 : 1
            let contentStart = start + width
            guard contentStart < end else { return nil }
            // `_` never emphasizes inside a word, so `snake_case_name` stays one
            // plain word. `*` may, exactly as CommonMark has it.
            if delimiter == .underscore, !isWordBoundary(before: start) { return nil }

            var index = contentStart
            while index < end {
                guard text.character(at: index) == delimiter else {
                    index += 1
                    continue
                }
                if isStrong {
                    guard index + 1 < end, text.character(at: index + 1) == delimiter else {
                        index += 1
                        continue
                    }
                }
                guard index > contentStart else {
                    index += width
                    continue
                }
                if delimiter == .underscore, !isWordBoundary(after: index + width) {
                    index += 1
                    continue
                }
                return (isStrong, width, index + width)
            }
            return nil
        }

        func isWordBoundary(before index: Int) -> Bool {
            index == 0 ? true : !isWord(text.character(at: index - 1))
        }

        func isWordBoundary(after index: Int) -> Bool {
            index >= text.length ? true : !isWord(text.character(at: index))
        }

        func isWord(_ character: unichar) -> Bool {
            // A lone surrogate is half a character that is part of a word far
            // more often than not; treating it as one keeps `_` out of emoji.
            guard let scalar = Unicode.Scalar(character) else { return true }
            return CharacterSet.alphanumerics.contains(scalar)
        }

        func isSpaceOrTab(_ character: unichar) -> Bool {
            character == .space || character == .tab
        }

        func isDigit(_ character: unichar) -> Bool {
            character >= .digitZero && character <= .digitNine
        }
    }
}

/// Toggling a task item's box in the Markdown source.
///
/// A toggle rewrites exactly one character - the one between the brackets - so
/// every other byte of the note, including its indentation, its list marker,
/// and any duplicate wording, comes back unchanged.
public enum MarkdownChecklist {
    public static let unchecked: Character = " "
    public static let checked: Character = "x"

    /// The one-character replacement that flips the box at `markerOffset`, or
    /// `nil` when that UTF-16 offset no longer sits between the brackets of a
    /// real task item.
    ///
    /// The guard matters: an offset is read from a source that can change
    /// underneath it, so re-deriving the markers and requiring an exact hit
    /// keeps a late toggle from rewriting an unrelated bracket pair.
    public static func toggle(
        _ source: String,
        at markerOffset: Int
    ) -> (range: NSRange, replacement: String)? {
        guard let marker = MarkdownStyler.taskMarker(in: source, containing: markerOffset),
              marker.markerOffset == markerOffset else { return nil }
        return (
            NSRange(location: markerOffset, length: 1),
            String(marker.isChecked ? unchecked : checked)
        )
    }

    /// `source` with the box at `markerOffset` flipped, or `nil` when there is
    /// no box there.
    public static func toggled(_ source: String, at markerOffset: Int) -> String? {
        guard let edit = toggle(source, at: markerOffset) else { return nil }
        return (source as NSString).replacingCharacters(in: edit.range, with: edit.replacement)
    }
}

/// ASCII the scanner compares against, named rather than spelled as literals.
private extension unichar {
    static let tab: unichar = 0x09
    static let space: unichar = 0x20
    static let bang: unichar = 0x21
    static let hash: unichar = 0x23
    static let leftParen: unichar = 0x28
    static let rightParen: unichar = 0x29
    static let asterisk: unichar = 0x2A
    static let plus: unichar = 0x2B
    static let dash: unichar = 0x2D
    static let period: unichar = 0x2E
    static let digitZero: unichar = 0x30
    static let digitNine: unichar = 0x39
    static let greaterThan: unichar = 0x3E
    static let upperX: unichar = 0x58
    static let leftBracket: unichar = 0x5B
    static let rightBracket: unichar = 0x5D
    static let underscore: unichar = 0x5F
    static let backtick: unichar = 0x60
    static let lowerX: unichar = 0x78
    static let tilde: unichar = 0x7E
}
