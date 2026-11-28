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

    /// The note being edited, and where its pasted images live. Both are `nil`
    /// only in the moment before the representable configures the view; a paste
    /// with either missing falls through to AppKit's own handling.
    var noteID: UUID?
    var attachments: NoteAttachmentStore?

    /// The standard paste source. Production keeps the general pasteboard;
    /// tests replace it with a named board so they never read or clear the
    /// user's clipboard.
    var pasteboard: NSPasteboard = .general

    /// UTF-16 indexes whose glyphs are suppressed.
    ///
    /// `nonisolated(unsafe)` only because `NSLayoutManagerDelegate` carries no
    /// main-actor annotation: this is written from `present(concealing:images:)`
    /// on the main actor and read during a text view's layout pass, which is
    /// also the main thread.
    private nonisolated(unsafe) var concealed: Set<Int> = []

    /// The images drawn in place of their Markdown source right now.
    ///
    /// Presentation only, exactly like `concealed`: the run is still in the text
    /// storage, character for character. `nonisolated(unsafe)` for the same
    /// reason - the layout manager delegate reads it on the main thread.
    private nonisolated(unsafe) var previewImages: [PreviewImage] = []

    /// One loaded attachment and the box it is drawn in.
    struct PreviewImage {
        /// The `![alt](src)` run this stands for.
        let range: NSRange
        /// The Markdown target identifies the loaded file. Ranges and sizes can
        /// be identical after switching notes, while the pixels are not.
        let source: String
        let image: NSImage
        /// Already scaled down to fit the body; never larger than the file.
        let size: CGSize
    }

    /// Loaded attachments, keyed by their Markdown target.
    ///
    /// A miss is cached too: a body pointing at a missing file would otherwise
    /// stat the disk on every keystroke. Every stored name is a fresh UUID, so
    /// a hit can never go stale.
    private var imageCache: [String: NSImage?] = [:]

    /// Blank space above and below a drawn image, in points. `nonisolated`
    /// because the layout-manager delegate, which is not annotated for the main
    /// actor, reserves that space.
    private nonisolated static let imagePadding: CGFloat = 6
    /// The tallest an image is ever drawn, so a long screenshot cannot push the
    /// rest of the note off the card.
    nonisolated static let imageMaxHeight: CGFloat = 260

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
        let images = loadedImages()
        present(
            concealing: MarkdownStyler.concealedRanges(
                in: storage.string,
                revealing: revealed,
                hidingImages: Set(images.map(\.range.location))
            ),
            images: images
        )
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

    // MARK: - Pasting an image

    /// Keep a direct Command-V fallback for any borderless-panel event path
    /// that reaches the focused view instead of the standard Edit menu. Text
    /// remains AppKit's paste because `paste(_:)` falls through when the
    /// clipboard is not an image.
    override func keyDown(with event: NSEvent) {
        if Self.isPasteShortcut(event) {
            paste(self)
            return
        }
        super.keyDown(with: event)
    }

    static func isPasteShortcut(_ event: NSEvent) -> Bool {
        var modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        modifiers.subtract([.capsLock, .numericPad, .function])
        return modifiers == .command && event.charactersIgnoringModifiers?.lowercased() == "v"
    }

    /// `NSTextView` normally disables Paste when the clipboard contains only
    /// an image because a plain-text view cannot consume it. This subclass can,
    /// so keep AppKit's standard Edit > Paste command (and therefore Command-V)
    /// enabled for an image we can actually store.
    override func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(NSText.paste(_:)), canPasteImage(from: pasteboard) {
            return true
        }
        return super.validateMenuItem(menuItem)
    }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(NSText.paste(_:)), canPasteImage(from: pasteboard) {
            return true
        }
        return super.validateUserInterfaceItem(item)
    }

    func canPasteImage(from pasteboard: NSPasteboard) -> Bool {
        isEditable && !hasMarkedText() && noteID != nil && attachments != nil
            && Self.imageData(on: pasteboard) != nil
    }

    /// ⌘V of a screen capture or a copied image writes the file and inserts its
    /// Markdown; every other paste is AppKit's, untouched.
    override func paste(_ sender: Any?) {
        guard insertImage(from: pasteboard) else {
            super.paste(sender)
            return
        }
    }

    /// Saves the image on `pasteboard` and inserts `![](…)` at the selection,
    /// returning whether it did.
    ///
    /// Nothing is written to the body until the file is safely on disk, so a
    /// clipboard this cannot read, an image that will not encode, and a disk
    /// that will not take it all leave the note exactly as it was.
    ///
    /// The edit goes through `shouldChangeText`/`didChangeText` exactly as
    /// typing does, so the paste is one step of ⌘Z and one autosave.
    @discardableResult
    func insertImage(from pasteboard: NSPasteboard) -> Bool {
        guard isEditable, !hasMarkedText(), let noteID, let attachments,
              let data = Self.imageData(on: pasteboard),
              let url = try? attachments.save(imageData: data, for: noteID) else { return false }

        let edit = MarkdownEditing.imageInsertion(
            in: string,
            selection: selectedRange(),
            source: url.absoluteString
        )
        guard shouldChangeText(in: edit.range, replacementString: edit.replacement) else { return false }
        // Inside the same change transaction, so undo restores the selection
        // that was current when the change ended.
        textStorage?.replaceCharacters(in: edit.range, with: edit.replacement)
        setSelectedRange(edit.selection)
        didChangeText()
        return true
    }

    /// The image bytes on `pasteboard`, or `nil` when this paste is not one.
    ///
    /// A pasteboard offering plain text is never treated as an image, so copying
    /// text out of an app that also advertises a picture of it still pastes the
    /// text. A macOS screen capture and an image copied from Preview or a
    /// browser carry PNG or TIFF and no string, which is exactly the case this
    /// takes.
    ///
    /// ponytail: PNG and TIFF only, and text always wins. Both are what a Mac
    /// clipboard actually carries for a captured or copied image; widen this
    /// only if a real source turns up that neither covers.
    static func imageData(on pasteboard: NSPasteboard) -> Data? {
        let types = pasteboard.types ?? []
        guard !types.contains(.string) else { return nil }
        for type in [NSPasteboard.PasteboardType.png, .tiff] where types.contains(type) {
            if let data = pasteboard.data(forType: type) { return data }
        }
        return nil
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

    // MARK: - Drawn images

    /// The images to draw right now: every `![alt](src)` that resolves to a
    /// readable file in this note's attachment store and is not on the line the
    /// caret is editing.
    ///
    /// Everything that fails - an `http` URL, a path outside the store, a file
    /// that is gone or is not an image - simply produces no entry, and the run
    /// stays visible as the raw Markdown it is. There is no error state to
    /// render and nothing to crash on.
    private func loadedImages() -> [PreviewImage] {
        let width = imageWidth()
        guard width > 0 else { return [] }
        // The revealed *line*, not the bare selection: a caret is zero-length
        // and would intersect nothing, so an image would stay a picture on the
        // very line the user is trying to edit.
        let revealed = revealedLine()
        return MarkdownStyler.images(in: string).compactMap { image in
            if let revealed, NSIntersectionRange(image.range, revealed).length > 0 { return nil }
            guard let loaded = attachment(for: image.source) else { return nil }
            let size = Self.displaySize(
                of: loaded.size,
                fitting: CGSize(width: width, height: Self.imageMaxHeight)
            )
            guard size.width > 0, size.height > 0 else { return nil }
            return PreviewImage(range: image.range, source: image.source, image: loaded, size: size)
        }
    }

    /// The file `source` names, loaded once and remembered. Only this app's own
    /// scheme resolves; see `NoteAttachmentStore.fileURL(for:)`.
    private func attachment(for source: String) -> NSImage? {
        guard let noteID,
              let file = attachments?.fileURL(forSource: source, belongingTo: noteID) else { return nil }
        if let cached = imageCache[source] { return cached }
        let image = NSImage(contentsOf: file)
        // A file that exists but holds no decodable image reads back with no
        // representations; treat it as missing rather than drawing nothing in a
        // reserved space.
        let loaded = (image?.representations.isEmpty == false) ? image : nil
        imageCache[source] = loaded
        return loaded
    }

    /// Points of body available to an image.
    private func imageWidth() -> CGFloat {
        guard let textContainer else { return 0 }
        return max(textContainer.size.width - textContainer.lineFragmentPadding * 2 - Self.imagePadding * 2, 0)
    }

    /// `natural` scaled to fit inside `bounds` with its aspect ratio kept, and
    /// never scaled **up** - a 40 pt icon stays a 40 pt icon.
    static func displaySize(of natural: CGSize, fitting bounds: CGSize) -> CGSize {
        guard natural.width > 0, natural.height > 0, bounds.width > 0, bounds.height > 0 else {
            return .zero
        }
        let scale = min(1, min(bounds.width / natural.width, bounds.height / natural.height))
        return CGSize(
            width: (natural.width * scale).rounded(.down),
            height: (natural.height * scale).rounded(.down)
        )
    }

    /// A card resize changes the width an image is fitted to, and that is not a
    /// text change, so nothing else would re-derive it.
    override func setFrameSize(_ newSize: NSSize) {
        let before = imageWidth()
        super.setFrameSize(newSize)
        guard !previewImages.isEmpty, imageWidth() != before else { return }
        restyleMarkdown()
    }

    // MARK: - Concealment

    /// Installs the whole transient presentation - the suppressed glyphs and the
    /// drawn images - and lays the document out again, if that is not already
    /// what is on screen.
    ///
    /// Both together, because an image is a concealed run plus a taller line
    /// fragment: laying out one without the other would leave a gap or a picture
    /// over the text.
    private func present(concealing ranges: [NSRange], images: [PreviewImage]) {
        var next: Set<Int> = []
        for range in ranges {
            for index in range.location..<NSMaxRange(range) { next.insert(index) }
        }
        let sameImages = images.count == previewImages.count
            && zip(images, previewImages).allSatisfy {
                $0.range == $1.range && $0.source == $1.source && $0.size == $1.size
            }
        guard next != concealed || !sameImages else { return }
        concealed = next
        previewImages = images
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

    /// The images currently standing in for their Markdown source.
    nonisolated var drawnImages: [PreviewImage] { previewImages }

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
        for preview in previewImages {
            guard let box = imageRect(for: preview), box.intersects(dirtyRect) else { continue }
            preview.image.draw(
                in: box,
                from: .zero,
                operation: .sourceOver,
                fraction: 1,
                respectFlipped: true,
                hints: [.interpolation: NSImageInterpolation.high]
            )
        }
    }

    /// Where one preview image is painted: the top-left of the line fragment its
    /// concealed run reserved, inset by the padding that line was grown by.
    private func imageRect(for preview: PreviewImage) -> NSRect? {
        guard let layoutManager, let textContainer else { return nil }
        let glyphs = layoutManager.glyphRange(forCharacterRange: preview.range, actualCharacterRange: nil)
        guard glyphs.length > 0, glyphs.location < layoutManager.numberOfGlyphs else { return nil }
        let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyphs.location, effectiveRange: nil)
        let origin = textContainerOrigin
        return NSRect(
            x: fragment.minX + origin.x + textContainer.lineFragmentPadding + Self.imagePadding,
            y: fragment.minY + origin.y + Self.imagePadding,
            width: preview.size.width,
            height: preview.size.height
        )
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

    /// Grows the line an image stands on to the height of that image.
    ///
    /// This is the other half of drawing a picture without touching the text: the
    /// run's glyphs are suppressed, so the line would otherwise collapse to
    /// nothing and the image would paint over its neighbours. The line fragment
    /// is layout, not content - the characters, and every offset into them, are
    /// exactly what they were.
    nonisolated func layoutManager(
        _ layoutManager: NSLayoutManager,
        shouldSetLineFragmentRect lineFragmentRect: UnsafeMutablePointer<CGRect>,
        lineFragmentUsedRect: UnsafeMutablePointer<CGRect>,
        baselineOffset: UnsafeMutablePointer<CGFloat>,
        in textContainer: NSTextContainer,
        forGlyphRange glyphRange: NSRange
    ) -> Bool {
        guard !previewImages.isEmpty else { return false }
        let characters = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
        guard let preview = previewImages.first(where: {
            NSIntersectionRange($0.range, characters).length > 0
        }) else { return false }

        let height = preview.size.height + Self.imagePadding * 2
        guard height > lineFragmentRect.pointee.height else { return false }
        lineFragmentRect.pointee.size.height = height
        lineFragmentUsedRect.pointee.size.height = height
        // Anything still drawn on the line sits under the picture rather than
        // through it.
        baselineOffset.pointee = height - Self.imagePadding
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

        case .image:
            // The run carries no attributes of its own: in preview the picture
            // replaces it entirely, and on the caret's line it is raw source
            // whose `![`, `](`, and `)` are already styled as syntax.
            break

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
    /// The note being edited. A pasted image is stored under this id, so it goes
    /// with the note when the note is deleted.
    let noteID: UUID
    let attachments: NoteAttachmentStore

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
        textView.setAccessibilityLabel(localized("editor.bodyLabel"))

        textView.noteID = noteID
        textView.attachments = attachments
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
        textView.noteID = noteID
        textView.attachments = attachments
        // Re-read so a language change reaches VoiceOver without a relaunch.
        textView.setAccessibilityLabel(localized("editor.bodyLabel"))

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
