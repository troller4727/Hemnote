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

/// An always-editable `NSTextView` that styles its own Markdown source in place.
///
/// There is no preview pane and no rendered copy: the text on screen *is* the
/// verbatim source, and every heading, emphasis, list, and box is a display
/// attribute laid over the characters the user typed. Nothing here inserts,
/// removes, or resizes a character, so a caret offset is a source offset at
/// every moment.
final class LiveMarkdownTextView: NSTextView {
    /// Ink the card paints its text with. Restyling reads it, so a colour change
    /// carries through the whole document.
    var markdownInk: NSColor = .labelColor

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
        // Never rewrite attributes mid-composition: a Hangul (or any IME)
        // composition lives in the text as marked text carrying its own
        // underline attributes, and replacing them cancels the composition. The
        // commit posts another change, which is where the styling lands.
        guard !hasMarkedText() else { return }

        let selection = selectedRanges
        storage.beginEditing()
        MarkdownStyleApplier.apply(to: storage, ink: markdownInk)
        storage.endEditing()
        if selectedRanges != selection { selectedRanges = selection }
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
    static func apply(to storage: NSTextStorage, ink: NSColor) {
        let all = NSRange(location: 0, length: storage.length)
        guard all.length > 0 else { return }
        storage.setAttributes(baseAttributes(ink: ink), range: all)
        for span in MarkdownStyler.spans(in: storage.string) {
            let range = NSIntersectionRange(span.range, all)
            guard range.length > 0 else { continue }
            apply(span.role, to: storage, range: range, ink: ink)
        }
    }

    private static func apply(
        _ role: MarkdownStyleRole,
        to storage: NSTextStorage,
        range: NSRange,
        ink: NSColor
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
            // The one clickable run in the body, so it has to read as a target:
            // monospaced, bold, and sitting on a tinted plate.
            monospace(storage, range: range)
            addTrait(.bold, to: storage, range: range)
            storage.addAttribute(.foregroundColor, value: ink, range: range)
            storage.addAttribute(.backgroundColor, value: ink.withAlphaComponent(0.16), range: range)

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
