import AppKit
import SwiftUI

/// Handle on the live body text view, so the footer's Markdown controls can read
/// the caret and insert at it.
///
/// SwiftUI's `TextEditor` exposes no selection before macOS 15 and the
/// deployment target is macOS 14, so the editor is an `NSTextView` and this box
/// is how the surrounding SwiftUI view reaches it. It is a plain reference, not
/// observable state: writing to it during a view update must not schedule
/// another one.
@MainActor
final class BodyTextViewBox {
    weak var textView: NSTextView?

    /// Makes the body editor first responder, if it is in a window.
    func focus() {
        guard let textView, let window = textView.window else { return }
        window.makeFirstResponder(textView)
    }

    /// Applies a pure `MarkdownEditing` result through the normal text-input
    /// path, so undo and typing attributes survive. Returns the new source, or
    /// `nil` when there is no editor to act on.
    @discardableResult
    func insert(_ insertion: MarkdownInsertion) -> String? {
        guard let textView, textView.isEditable else { return nil }
        let edit = MarkdownEditing.edit(insertion, in: textView.string, selection: textView.selectedRange())
        guard textView.shouldChangeText(in: edit.range, replacementString: edit.replacement) else {
            return nil
        }
        // The selection move belongs inside the same change transaction: undo
        // restores whatever selection was current when the change ended, and a
        // selection set afterwards would be restored against the shorter text.
        textView.textStorage?.replaceCharacters(in: edit.range, with: edit.replacement)
        textView.setSelectedRange(edit.selection)
        textView.didChangeText()
        focus()
        return textView.string
    }
}

/// An always-editable `NSTextView` that styles its own Markdown source in place,
/// Obsidian-style: the line being edited shows its raw Markdown, every other
/// line hides the markers and draws its task boxes as checkboxes.
///
/// There is no preview pane and no rendered copy. The text storage is always the
/// verbatim source - concealment suppresses a *glyph*, it never removes a
/// character - so a caret offset is a source offset at every moment, and a
/// concealed marker is one arrow key away from being visible again.
final class LiveMarkdownTextView: NSTextView {
    /// Ink the card paints its text with. Restyling reads it, so a colour change
    /// carries through the whole document.
    var markdownInk: NSColor = .labelColor

    /// Whether the caret's line shows raw Markdown. True while the editor is
    /// first responder; losing focus puts the whole note into preview, so a card
    /// at rest reads as a document rather than as source.
    var revealsCaretLine = false {
        didSet { if revealsCaretLine != oldValue { restyleMarkdown() } }
    }

    /// UTF-16 indexes whose glyphs are suppressed.
    ///
    /// `nonisolated(unsafe)` only because `NSLayoutManagerDelegate` carries no
    /// main-actor annotation: this is written from `conceal(_:)` on the main
    /// actor and read during a text view's layout pass, which is also the main
    /// thread.
    private nonisolated(unsafe) var concealed: Set<Int> = []

    /// The line whose source is currently revealed, or `nil` when the whole note
    /// is in preview.
    private var revealedRange: NSRange? {
        revealsCaretLine ? selectedRange() : nil
    }

    /// Re-derives the styling for the whole document.
    ///
    /// Attribute-only edits to `NSTextStorage` post no `NSText`
    /// didChange notification and register no undo action, so this can neither
    /// loop back into the model nor push the user's own edits out of ⌘Z.
    ///
    /// ponytail: restyles the whole document on every change. Note bodies are a
    /// few kilobytes; narrow it to the edited paragraph if that stops holding.
    func restyleMarkdown() {
        guard let storage = textStorage else { return }
        // Set once here rather than in an initializer: every construction path -
        // the representable's and the tests' - goes through a first restyle.
        if layoutManager?.delegate !== self { layoutManager?.delegate = self }
        // Never rewrite attributes mid-composition: a Hangul (or any IME)
        // composition lives in the text as marked text carrying its own
        // underline attributes, and replacing them cancels the composition. The
        // commit posts another change, which is where the styling lands.
        guard !hasMarkedText() else { return }

        let revealed = revealedRange
        let selection = selectedRanges
        storage.beginEditing()
        MarkdownStyleApplier.apply(to: storage, ink: markdownInk, revealing: revealed)
        storage.endEditing()
        if selectedRanges != selection { selectedRanges = selection }
        conceal(MarkdownStyler.concealedRanges(in: storage.string, revealing: revealed))
        // Typing always starts plain; the next restyle gives the new characters
        // whatever role they earned. Without this the caret inherits the
        // heading font it was left sitting in.
        typingAttributes = MarkdownStyleApplier.baseAttributes(ink: markdownInk)
    }

    /// A single click on the three characters of a task box toggles that box
    /// and nothing else. Every other click - and every multi-click, so
    /// double-click-to-select still works on the marker - is ordinary text
    /// behavior, because the rest of the line is ordinary editable text.
    override func mouseDown(with event: NSEvent) {
        guard event.clickCount == 1,
              let index = characterIndex(for: event),
              toggleTaskMarker(at: index) else {
            super.mouseDown(with: event)
            return
        }
    }

    /// The character actually under the pointer, or `nil` when the click landed
    /// past the end of a line. `glyphIndex(for:in:)` returns the *nearest*
    /// glyph, which would let a click in the empty space right of `- [ ] x`
    /// toggle the box, so the glyph's own rectangle has to contain the point.
    private func characterIndex(for event: NSEvent) -> Int? {
        guard let layoutManager, let textContainer, layoutManager.numberOfGlyphs > 0 else { return nil }
        let local = convert(event.locationInWindow, from: nil)
        let origin = textContainerOrigin
        let point = CGPoint(x: local.x - origin.x, y: local.y - origin.y)
        var fraction: CGFloat = 0
        let glyph = layoutManager.glyphIndex(
            for: point,
            in: textContainer,
            fractionOfDistanceThroughGlyph: &fraction
        )
        guard glyph < layoutManager.numberOfGlyphs else { return nil }
        let bounds = layoutManager.boundingRect(
            forGlyphRange: NSRange(location: glyph, length: 1),
            in: textContainer
        )
        guard bounds.contains(point) else { return nil }
        return layoutManager.characterIndexForGlyph(at: glyph)
    }

    /// Flips the box at `utf16Index`, if that index is on one, through the
    /// normal text-input path - so the toggle is undoable and autosaves exactly
    /// once, through the same `textDidChange` the user's own typing goes
    /// through. Returns whether anything was written.
    func toggleTaskMarker(at utf16Index: Int) -> Bool {
        guard isEditable,
              let marker = MarkdownStyler.taskMarker(in: string, containing: utf16Index),
              let edit = MarkdownChecklist.toggle(string, at: marker.markerOffset),
              shouldChangeText(in: edit.range, replacementString: edit.replacement) else { return false }
        textStorage?.replaceCharacters(in: edit.range, with: edit.replacement)
        didChangeText()
        return true
    }

    // MARK: - Enter continues the list

    /// Enter inside a list item starts the next one instead of an empty line,
    /// and Enter on an empty item leaves the list.
    ///
    /// The edit goes through `shouldChangeText`/`didChangeText` exactly as a
    /// keystroke does, so it is one step of ⌘Z and one autosave. Everything the
    /// pure model declines - a selection, plain prose, a fenced block, a caret
    /// inside the marker - falls through to AppKit untouched.
    override func insertNewline(_ sender: Any?) {
        guard isEditable, !hasMarkedText(),
              let edit = MarkdownEditing.listContinuation(in: string, selection: selectedRange()),
              shouldChangeText(in: edit.range, replacementString: edit.replacement) else {
            super.insertNewline(sender)
            return
        }
        // Inside the same change transaction, so undo restores the selection
        // that was current when the change ended.
        textStorage?.replaceCharacters(in: edit.range, with: edit.replacement)
        setSelectedRange(edit.selection)
        didChangeText()
    }

    // MARK: - Which line shows its source

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { revealsCaretLine = true }
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { revealsCaretLine = false }
        return resigned
    }

    /// Moving the caret onto another line hands the source back to that line and
    /// takes it from the old one. Restyling only when the *line* changes keeps
    /// ordinary typing off the whole-document path.
    override func setSelectedRanges(
        _ ranges: [NSValue],
        affinity: NSSelectionAffinity,
        stillSelecting: Bool
    ) {
        let before = revealedLine()
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        if revealedLine() != before { restyleMarkdown() }
    }

    private func revealedLine() -> NSRange? {
        guard let revealedRange, let storage = textStorage else { return nil }
        let length = storage.length
        let location = min(max(revealedRange.location, 0), length)
        return (storage.string as NSString).lineRange(
            for: NSRange(location: location, length: min(revealedRange.length, length - location))
        )
    }

    // MARK: - Concealment

    /// Suppresses the glyphs for `ranges` and lays the document out again, if
    /// that is not already what is on screen.
    private func conceal(_ ranges: [NSRange]) {
        var next: Set<Int> = []
        for range in ranges {
            for index in range.location..<NSMaxRange(range) { next.insert(index) }
        }
        guard next != concealed else { return }
        concealed = next
        guard let layoutManager, let storage = textStorage else { return }
        let all = NSRange(location: 0, length: storage.length)
        layoutManager.invalidateGlyphs(forCharacterRange: all, changeInLength: 0, actualCharacterRange: nil)
        layoutManager.invalidateLayout(forCharacterRange: all, actualCharacterRange: nil)
        needsDisplay = true
    }

    /// Whether the character at `utf16Index` is hidden right now. The character
    /// is still there - this is only what the layout draws.
    nonisolated func isConcealed(at utf16Index: Int) -> Bool {
        concealed.contains(utf16Index)
    }

    // MARK: - Drawn checkboxes

    /// Paints a checkbox over every task box that is not currently revealed.
    ///
    /// The three source characters keep their full width and are simply drawn in
    /// a clear ink, so the box sits exactly where `[ ]` sits and the existing
    /// click target - those same three characters - needs no adjustment.
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let layoutManager, let textContainer else { return }
        let revealed = revealedLine()
        let origin = textContainerOrigin
        for marker in MarkdownStyler.taskMarkers(in: string) {
            if let revealed, NSIntersectionRange(marker.range, revealed).length > 0 { continue }
            let glyphs = layoutManager.glyphRange(forCharacterRange: marker.range, actualCharacterRange: nil)
            guard glyphs.length > 0 else { continue }
            var bounds = layoutManager.boundingRect(forGlyphRange: glyphs, in: textContainer)
            bounds.origin.x += origin.x
            bounds.origin.y += origin.y
            guard bounds.intersects(dirtyRect) else { continue }
            Self.drawCheckbox(in: Self.checkboxRect(in: bounds), isChecked: marker.isChecked, ink: markdownInk)
        }
    }

    /// The square the checkbox is drawn in: centred in the three characters it
    /// replaces, and never wider or taller than they are.
    static func checkboxRect(in bounds: NSRect) -> NSRect {
        let side = max(min(bounds.height * 0.78, bounds.width), 0)
        return NSRect(
            x: bounds.midX - side / 2,
            y: bounds.midY - side / 2,
            width: side,
            height: side
        )
    }

    private static func drawCheckbox(in rect: NSRect, isChecked: Bool, ink: NSColor) {
        guard rect.width > 2, rect.height > 2 else { return }
        let box = NSBezierPath(roundedRect: rect.insetBy(dx: 0.75, dy: 0.75), xRadius: 3, yRadius: 3)
        box.lineWidth = 1.5
        if isChecked {
            ink.withAlphaComponent(0.85).setFill()
            box.fill()
            let tick = NSBezierPath()
            let points = checkboxTickPoints(in: rect)
            tick.move(to: points[0])
            tick.line(to: points[1])
            tick.line(to: points[2])
            tick.lineWidth = 1.6
            tick.lineCapStyle = .round
            tick.lineJoinStyle = .round
            NSColor.textBackgroundColor.setStroke()
            tick.stroke()
        } else {
            ink.withAlphaComponent(0.5).setStroke()
            box.stroke()
        }
    }

    /// A conventional checkmark in `NSTextView`'s flipped coordinates: larger
    /// y values are lower on screen, so the middle point is the low elbow.
    static func checkboxTickPoints(in rect: NSRect) -> [NSPoint] {
        [
            NSPoint(x: rect.minX + rect.width * 0.26, y: rect.minY + rect.height * 0.50),
            NSPoint(x: rect.minX + rect.width * 0.44, y: rect.minY + rect.height * 0.70),
            NSPoint(x: rect.minX + rect.width * 0.76, y: rect.minY + rect.height * 0.30),
        ]
    }
}

/// Concealment, at the only layer that can hide a character without deleting it:
/// glyph generation. A `.null` glyph draws nothing and takes no width, and the
/// character behind it is untouched - so the source, the selection, and every
/// offset stay exactly what they were.
extension LiveMarkdownTextView: NSLayoutManagerDelegate {
    /// `nonisolated` only because `NSLayoutManagerDelegate` is not annotated for
    /// the main actor. Glyph generation for a text view runs on the main thread
    /// during layout, which is what `assumeIsolated` asserts.
    nonisolated func layoutManager(
        _ layoutManager: NSLayoutManager,
        shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
        properties: UnsafePointer<NSLayoutManager.GlyphProperty>,
        characterIndexes: UnsafePointer<Int>,
        font: NSFont,
        forGlyphRange glyphRange: NSRange
    ) -> Int {
        guard !concealed.isEmpty else { return 0 }
        var updated = Array(UnsafeBufferPointer(start: properties, count: glyphRange.length))
        var changed = false
        for offset in 0..<glyphRange.length where concealed.contains(characterIndexes[offset]) {
            updated[offset] = .null
            changed = true
        }
        // Returning 0 leaves AppKit's own glyphs in place, which is what every
        // run with nothing concealed in it wants.
        guard changed else { return 0 }
        layoutManager.setGlyphs(
            glyphs,
            properties: &updated,
            characterIndexes: characterIndexes,
            font: font,
            forGlyphRange: glyphRange
        )
        return glyphRange.length
    }
}

/// Maps a pure `MarkdownStyleSpan` onto AppKit text attributes.
///
/// Colour, weight, and background only. Nothing here adds, hides, or re-widths a
/// character, so the caret, the selection, and every source offset keep meaning
/// exactly what they meant before the styling was applied.
enum MarkdownStyleApplier {
    static let baseSize: CGFloat = 13

    static func baseAttributes(ink: NSColor) -> [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: baseSize), .foregroundColor: ink]
    }

    /// Resets `storage` to the plain source look and layers every span on top,
    /// in the outermost-first order `MarkdownStyler` guarantees.
    ///
    /// `revealing` is the selection whose lines show raw Markdown, or `nil` for a
    /// note wholly in preview. It changes one thing: a task box on a revealed
    /// line keeps its `[x]` plate, and everywhere else the three characters are
    /// painted clear so the drawn checkbox stands in their place.
    static func apply(to storage: NSTextStorage, ink: NSColor, revealing: NSRange? = nil) {
        let all = NSRange(location: 0, length: storage.length)
        guard all.length > 0 else { return }
        let revealed = revealing.map { range -> NSRange in
            let location = min(max(range.location, 0), all.length)
            return (storage.string as NSString).lineRange(
                for: NSRange(location: location, length: min(max(range.length, 0), all.length - location))
            )
        }
        storage.setAttributes(baseAttributes(ink: ink), range: all)
        for span in MarkdownStyler.spans(in: storage.string) {
            let range = NSIntersectionRange(span.range, all)
            guard range.length > 0 else { continue }
            let isRevealed = revealed.map { NSIntersectionRange(range, $0).length > 0 } ?? false
            apply(span.role, to: storage, range: range, ink: ink, isRevealed: isRevealed)
        }
    }

    private static func apply(
        _ role: MarkdownStyleRole,
        to storage: NSTextStorage,
        range: NSRange,
        ink: NSColor,
        isRevealed: Bool
    ) {
        switch role {
        case .heading(let level):
            storage.addAttribute(
                .font,
                value: NSFont.systemFont(ofSize: headingSize(level), weight: .semibold),
                range: range
            )

        case .bold:
            addTrait(.bold, to: storage, range: range)

        case .italic:
            addTrait(.italic, to: storage, range: range)

        case .inlineCode:
            monospace(storage, range: range)
            storage.addAttribute(.backgroundColor, value: ink.withAlphaComponent(0.09), range: range)

        case .codeBlock:
            monospace(storage, range: range)
            storage.addAttribute(.backgroundColor, value: ink.withAlphaComponent(0.06), range: range)

        case .quote:
            addTrait(.italic, to: storage, range: range)
            storage.addAttribute(.foregroundColor, value: ink.withAlphaComponent(0.72), range: range)

        case .rule:
            storage.addAttribute(.foregroundColor, value: ink.withAlphaComponent(0.4), range: range)

        case .listMarker:
            addTrait(.bold, to: storage, range: range)
            storage.addAttribute(.foregroundColor, value: ink.withAlphaComponent(0.55), range: range)

        case .taskMarker:
            // Monospaced either way, so the box holds the same three characters'
            // width whichever presentation the line is in.
            monospace(storage, range: range)
            addTrait(.bold, to: storage, range: range)
            if isRevealed {
                // Editing the line: it is source again, and the one clickable
                // run has to read as a target - a tinted plate.
                storage.addAttribute(.foregroundColor, value: ink, range: range)
                storage.addAttribute(.backgroundColor, value: ink.withAlphaComponent(0.16), range: range)
            } else {
                // Preview: the characters step aside and the view draws a
                // checkbox over exactly the space they were holding.
                storage.addAttribute(.foregroundColor, value: NSColor.clear, range: range)
            }

        case .link:
            // Deliberately not `.link`: that attribute makes AppKit treat the
            // run as a button and steals the click from the editor.
            storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)

        case .linkTarget:
            storage.addAttribute(.foregroundColor, value: ink.withAlphaComponent(0.45), range: range)

        case .syntax:
            storage.addAttribute(.foregroundColor, value: ink.withAlphaComponent(0.32), range: range)
        }
    }

    static func headingSize(_ level: Int) -> CGFloat {
        switch level {
        case 1: return 20
        case 2: return 17
        case 3: return 15
        default: return 13.5
        }
    }

    /// Adds a symbolic trait to whatever font each sub-run already carries, so a
    /// bold word inside a heading keeps the heading's size.
    private static func addTrait(
        _ trait: NSFontDescriptor.SymbolicTraits,
        to storage: NSTextStorage,
        range: NSRange
    ) {
        // Collected first: mutating the storage inside its own attribute
        // enumeration is not safe.
        var updates: [(NSRange, NSFont)] = []
        storage.enumerateAttribute(.font, in: range) { value, sub, _ in
            let font = value as? NSFont ?? NSFont.systemFont(ofSize: baseSize)
            let descriptor = font.fontDescriptor.withSymbolicTraits(
                font.fontDescriptor.symbolicTraits.union(trait)
            )
            if let updated = NSFont(descriptor: descriptor, size: font.pointSize) {
                updates.append((sub, updated))
            }
        }
        for (sub, font) in updates {
            storage.addAttribute(.font, value: font, range: sub)
        }
    }

    /// Monospaces a run at whatever size and weight it already had, so inline
    /// code inside a bold span stays bold.
    private static func monospace(_ storage: NSTextStorage, range: NSRange) {
        var updates: [(NSRange, NSFont)] = []
        storage.enumerateAttribute(.font, in: range) { value, sub, _ in
            let font = value as? NSFont ?? NSFont.systemFont(ofSize: baseSize)
            let weight: NSFont.Weight = font.fontDescriptor.symbolicTraits.contains(.bold) ? .bold : .regular
            updates.append((sub, NSFont.monospacedSystemFont(ofSize: font.pointSize, weight: weight)))
        }
        for (sub, font) in updates {
            storage.addAttribute(.font, value: font, range: sub)
        }
    }
}

/// The note body: one always-editable `NSTextView` over the Markdown source,
/// styled live in place. Autosaves through `text`.
///
/// Deliberately not a `TextEditor`: the footer needs the selection to place
/// Markdown markers around it, macOS 14 offers no way to read it from SwiftUI,
/// and the live styling needs the text storage. Substitutions are all off -
/// smart quotes and dashes corrupt Markdown source.
struct MarkdownTextView: NSViewRepresentable {
    @Binding var text: String
    let box: BodyTextViewBox

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay

        // Built by hand rather than with `NSTextView.scrollableTextView()`,
        // which hands back a plain `NSTextView`. The explicit layout manager
        // also pins the view to TextKit 1, whose glyph geometry is what the
        // task-box click bridge asks for.
        let storage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(
            size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        )
        container.widthTracksTextView = true
        layoutManager.addTextContainer(container)

        let textView = LiveMarkdownTextView(frame: .zero, textContainer: container)
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.font = .systemFont(ofSize: MarkdownStyleApplier.baseSize)
        textView.textContainerInset = NSSize(width: 4, height: 6)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.setAccessibilityIdentifier("note-body-editor")
        textView.setAccessibilityLabel("노트 본문 (Markdown)")

        context.coordinator.appliedInk = context.environment.markdownInk
        let ink = NSColor(context.environment.markdownInk)
        textView.markdownInk = ink
        textView.insertionPointColor = ink
        textView.string = text
        textView.restyleMarkdown()

        scrollView.documentView = textView
        box.textView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? LiveMarkdownTextView else { return }
        // The representable intentionally survives tab switches so the text
        // view keeps first-responder status. Its coordinator survives too, so
        // refresh the binding before any later delegate callback can write to
        // the note that used to be selected.
        context.coordinator.update(text: $text)
        box.textView = textView

        // Compared as the SwiftUI `Color`, not as the `NSColor` it converts to:
        // a converted dynamic colour is a fresh object every time, so comparing
        // those would restyle the whole document on every view update.
        let inkColor = context.environment.markdownInk
        let inkChanged = context.coordinator.appliedInk != inkColor
        context.coordinator.appliedInk = inkColor
        let ink = NSColor(inkColor)
        textView.markdownInk = ink
        textView.insertionPointColor = ink

        guard textView.string != text else {
            if inkChanged { textView.restyleMarkdown() }
            return
        }
        // Switching notes replaces the whole source; keep the caret in range
        // rather than letting AppKit clamp it to the end.
        let caret = min(textView.selectedRange().location, (text as NSString).length)
        textView.string = text
        textView.setSelectedRange(NSRange(location: caret, length: 0))
        textView.restyleMarkdown()
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    final class Coordinator: NSObject, NSTextViewDelegate {
        /// The ink last handed to the text view, so an update that changes
        /// nothing does not restyle the document.
        var appliedInk: Color?
        private var text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        func update(text: Binding<String>) {
            self.text = text
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            // Style first, then autosave: both read the same string, and the
            // restyle is what keeps the visual in step with the keystroke.
            (textView as? LiveMarkdownTextView)?.restyleMarkdown()
            text.wrappedValue = textView.string
        }
    }
}

private struct MarkdownInkKey: EnvironmentKey {
    static let defaultValue = Color.primary
}

extension EnvironmentValues {
    /// Text colour for the body editor. `NSTextView` does not read SwiftUI's
    /// foreground style, so the card passes its ink down explicitly.
    var markdownInk: Color {
        get { self[MarkdownInkKey.self] }
        set { self[MarkdownInkKey.self] = newValue }
    }
}
