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

/// Plain-text `NSTextView` for the Markdown source. Autosaves through `text`.
///
/// Deliberately not a `TextEditor`: the footer needs the selection to place
/// Markdown markers around it, and macOS 14 offers no way to read it from
/// SwiftUI. Substitutions are all off - smart quotes and dashes corrupt
/// Markdown source.
struct MarkdownTextView: NSViewRepresentable {
    @Binding var text: String
    let box: BodyTextViewBox

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay

        guard let textView = scrollView.documentView as? NSTextView else { return scrollView }
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.font = .systemFont(ofSize: 13)
        textView.textContainerInset = NSSize(width: 4, height: 6)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.setAccessibilityIdentifier("note-body-editor")
        textView.setAccessibilityLabel("노트 본문 (Markdown)")
        textView.string = text
        box.textView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        // The representable intentionally survives tab switches so the text
        // view keeps first-responder status. Its coordinator survives too, so
        // refresh the binding before any later delegate callback can write to
        // the note that used to be selected.
        context.coordinator.update(text: $text)
        box.textView = textView
        textView.textColor = NSColor(context.environment.markdownInk)
        textView.insertionPointColor = NSColor(context.environment.markdownInk)
        guard textView.string != text else { return }
        // Switching notes replaces the whole source; keep the caret in range
        // rather than letting AppKit clamp it to the end.
        let caret = min(textView.selectedRange().location, (text as NSString).length)
        textView.string = text
        textView.setSelectedRange(NSRange(location: caret, length: 0))
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    final class Coordinator: NSObject, NSTextViewDelegate {
        private var text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        func update(text: Binding<String>) {
            self.text = text
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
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
