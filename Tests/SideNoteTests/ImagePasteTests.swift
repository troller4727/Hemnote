import AppKit
import XCTest
@testable import SideNote

/// The live half of pasted images: what ⌘V does to the body, what preview
/// draws, and what it refuses to draw.
///
/// Every test uses its own temporary attachment root and its own `NSPasteboard`,
/// so nothing here reads the general clipboard or the real store.
@MainActor
final class ImagePasteTests: XCTestCase {
    private var root: URL!
    private var store: NoteAttachmentStore!
    private var pasteboard: NSPasteboard!
    private let noteID = UUID()

    override func setUpWithError() throws {
        try super.setUpWithError()
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SideNoteImagePasteTests-\(UUID().uuidString)", isDirectory: true)
        store = NoteAttachmentStore(root: root)
        pasteboard = NSPasteboard(name: NSPasteboard.Name("SideNoteTests-\(UUID().uuidString)"))
    }

    override func tearDownWithError() throws {
        pasteboard.releaseGlobally()
        try? FileManager.default.removeItem(at: root)
        root = nil
        store = nil
        pasteboard = nil
        try super.tearDownWithError()
    }

    // MARK: - Fixtures

    private func makeTextView(_ text: String, attachments: NoteAttachmentStore? = nil) -> LiveMarkdownTextView {
        let storage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: NSSize(width: 400, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layoutManager.addTextContainer(container)
        let textView = LiveMarkdownTextView(
            frame: NSRect(x: 0, y: 0, width: 400, height: 300),
            textContainer: container
        )
        textView.isEditable = true
        textView.allowsUndo = true
        textView.markdownInk = .labelColor
        textView.noteID = noteID
        textView.attachments = attachments ?? store
        textView.string = text
        // The production coordinator restyles on every text change; without a
        // stand-in for it here a paste would never re-derive its presentation.
        textView.delegate = restyler
        textView.restyleMarkdown()
        return textView
    }

    /// What `MarkdownTextView.Coordinator` does, and the only part of it these
    /// tests need: style the note again whenever its text changes.
    private let restyler = Restyler()

    private final class Restyler: NSObject, NSTextViewDelegate {
        func textDidChange(_ notification: Notification) {
            (notification.object as? LiveMarkdownTextView)?.restyleMarkdown()
        }
    }

    private func imageData(_ type: NSBitmapImageRep.FileType, size: NSSize = NSSize(width: 60, height: 40)) throws -> Data {
        let representation = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width),
            pixelsHigh: Int(size.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: representation)
        NSColor.systemPink.setFill()
        NSRect(origin: .zero, size: size).fill()
        NSGraphicsContext.restoreGraphicsState()
        return try XCTUnwrap(representation.representation(using: type, properties: [:]))
    }

    private func putImage(_ type: NSBitmapImageRep.FileType = .png, size: NSSize = NSSize(width: 60, height: 40)) throws {
        pasteboard.clearContents()
        pasteboard.setData(
            try imageData(type, size: size),
            forType: type == .png ? .png : .tiff
        )
    }

    private func windowed(_ textView: NSTextView) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView?.addSubview(textView)
        return window
    }

    // MARK: - The paste writes the body

    func testPastingAPNGInsertsImageMarkdownPointingAtTheStore() throws {
        let textView = makeTextView("")
        try putImage(.png)

        XCTAssertTrue(textView.insertImage(from: pasteboard))

        let image = try XCTUnwrap(MarkdownStyler.images(in: textView.string).first)
        XCTAssertTrue(image.source.hasPrefix(NoteAttachmentStore.scheme + "://"))
        let file = try XCTUnwrap(store.fileURL(forSource: image.source))
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    func testPastingATIFFStoresItAsPNGToo() throws {
        let textView = makeTextView("")
        try putImage(.tiff)

        XCTAssertTrue(textView.insertImage(from: pasteboard))

        let source = try XCTUnwrap(MarkdownStyler.images(in: textView.string).first?.source)
        XCTAssertEqual(try XCTUnwrap(store.fileURL(forSource: source)).pathExtension, "png")
    }

    func testTwoPastesOfTheSameImageAreTwoFiles() throws {
        let textView = makeTextView("")
        try putImage(.png)
        XCTAssertTrue(textView.insertImage(from: pasteboard))
        XCTAssertTrue(textView.insertImage(from: pasteboard))

        let sources = MarkdownStyler.images(in: textView.string).map(\.source)
        XCTAssertEqual(sources.count, 2)
        XCTAssertNotEqual(sources[0], sources[1])
    }

    func testTheImagesFileIsUnderThisNotesFolder() throws {
        let textView = makeTextView("")
        try putImage(.png)
        XCTAssertTrue(textView.insertImage(from: pasteboard))

        let source = try XCTUnwrap(MarkdownStyler.images(in: textView.string).first?.source)
        let file = try XCTUnwrap(store.fileURL(forSource: source))
        XCTAssertEqual(file.deletingLastPathComponent().lastPathComponent, noteID.uuidString.lowercased())
    }

    func testTheCaretLandsBelowTheImageSoItIsVisibleAtOnce() throws {
        let textView = makeTextView("")
        try putImage(.png)
        XCTAssertTrue(textView.insertImage(from: pasteboard))

        let image = try XCTUnwrap(MarkdownStyler.images(in: textView.string).first)
        XCTAssertEqual(
            NSIntersectionRange(textView.selectedRange(), image.range).length,
            0,
            "the caret must not sit on the image's own line, or the source would show instead"
        )
        XCTAssertFalse(textView.drawnImages.isEmpty, "the picture is drawn the moment it is pasted")
    }

    func testAPasteReplacesTheSelection() throws {
        let textView = makeTextView("keep DROP keep")
        textView.setSelectedRange(NSRange(location: 5, length: 4))
        try putImage(.png)

        XCTAssertTrue(textView.insertImage(from: pasteboard))
        XCTAssertFalse(textView.string.contains("DROP"))
        XCTAssertTrue(textView.string.hasPrefix("keep "))
        XCTAssertTrue(textView.string.hasSuffix(" keep"))
    }

    func testAPasteIsOneStepOfUndo() throws {
        let textView = makeTextView("note")
        let window = windowed(textView)
        defer { window.orderOut(nil) }
        textView.setSelectedRange(NSRange(location: 4, length: 0))
        let undoManager = try XCTUnwrap(textView.undoManager)
        undoManager.removeAllActions()
        try putImage(.png)

        XCTAssertTrue(textView.insertImage(from: pasteboard))
        XCTAssertNotEqual(textView.string, "note")

        XCTAssertTrue(undoManager.canUndo)
        undoManager.undo()
        XCTAssertEqual(textView.string, "note", "one ⌘Z takes the whole insertion back")
    }

    func testAPasteAutosavesExactlyOnce() throws {
        let textView = makeTextView("")
        let recorder = ChangeRecorder()
        textView.delegate = recorder
        defer { textView.delegate = restyler }
        try putImage(.png)

        XCTAssertTrue(textView.insertImage(from: pasteboard))

        XCTAssertEqual(recorder.changes.count, 1, "one change notification, not two and not zero")
        XCTAssertEqual(recorder.changes.first, textView.string)
    }

    // MARK: - What is refused

    func testPlainTextPasteIsLeftToAppKit() throws {
        let textView = makeTextView("")
        pasteboard.clearContents()
        pasteboard.setString("just words", forType: .string)

        XCTAssertFalse(textView.insertImage(from: pasteboard), "text must go through the ordinary paste path")
        XCTAssertEqual(textView.string, "")
    }

    func testAPasteboardCarryingBothTextAndAnImagePastesTheText() throws {
        let textView = makeTextView("")
        pasteboard.clearContents()
        pasteboard.setData(try imageData(.tiff), forType: .tiff)
        pasteboard.setString("https://example.test", forType: .string)

        XCTAssertFalse(textView.insertImage(from: pasteboard))
        XCTAssertEqual(textView.string, "")
    }

    func testAnUnreadableImagePasteLeavesTheBodyUntouched() {
        let textView = makeTextView("before")
        pasteboard.clearContents()
        pasteboard.setData(Data("not an image".utf8), forType: .png)

        XCTAssertFalse(textView.insertImage(from: pasteboard))
        XCTAssertEqual(textView.string, "before", "a failed save must never change the note")
    }

    func testASaveThatCannotWriteLeavesTheBodyUntouched() throws {
        // A root under a regular *file* can hold no directory, so the write
        // fails at the file system rather than at the decode.
        let blocker = root.appendingPathComponent("blocker")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: blocker)
        let textView = makeTextView(
            "before",
            attachments: NoteAttachmentStore(root: blocker.appendingPathComponent("nested", isDirectory: true))
        )
        try putImage(.png)

        XCTAssertFalse(textView.insertImage(from: pasteboard))
        XCTAssertEqual(textView.string, "before")
    }

    func testAReadOnlyViewRefusesAnImagePaste() throws {
        let textView = makeTextView("before")
        textView.isEditable = false
        try putImage(.png)

        XCTAssertFalse(textView.insertImage(from: pasteboard))
        XCTAssertEqual(textView.string, "before")
    }

    func testAViewWithNoNoteRefusesAnImagePaste() throws {
        let textView = makeTextView("before")
        textView.noteID = nil
        try putImage(.png)

        XCTAssertFalse(textView.insertImage(from: pasteboard))
        XCTAssertEqual(textView.string, "before")
    }

    func testAnEmptyPasteboardIsNotAnImage() {
        pasteboard.clearContents()
        XCTAssertNil(LiveMarkdownTextView.imageData(on: pasteboard))
    }

    func testCommandVIsRecognizedByTheLiveEditor() throws {
        let event = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: .command,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "v",
            charactersIgnoringModifiers: "v",
            isARepeat: false,
            keyCode: 9
        ))
        XCTAssertTrue(LiveMarkdownTextView.isPasteShortcut(event))
    }

    func testModifiedVIsNotMistakenForPaste() throws {
        let event = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.command, .shift],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "V",
            charactersIgnoringModifiers: "v",
            isARepeat: false,
            keyCode: 9
        ))
        XCTAssertFalse(LiveMarkdownTextView.isPasteShortcut(event))
    }

    func testAnImageEnablesTheStandardPasteCommand() throws {
        let textView = makeTextView("")
        textView.pasteboard = pasteboard
        try putImage(.png)
        let item = NSMenuItem(
            title: "Paste",
            action: #selector(NSText.paste(_:)),
            keyEquivalent: "v"
        )

        XCTAssertTrue(textView.validateMenuItem(item))
        XCTAssertTrue(textView.validateUserInterfaceItem(item))
        XCTAssertTrue(textView.canPasteImage(from: pasteboard))
    }

    func testTheStandardPasteActionUsesTheImagePasteboard() throws {
        let textView = makeTextView("")
        textView.pasteboard = pasteboard
        try putImage(.png)

        textView.paste(nil)

        XCTAssertEqual(MarkdownStyler.images(in: textView.string).count, 1)
        XCTAssertEqual(textView.drawnImages.count, 1)
    }

    // MARK: - Preview

    private func pasteOne(into textView: LiveMarkdownTextView, size: NSSize = NSSize(width: 60, height: 40)) throws -> String {
        try putImage(.png, size: size)
        XCTAssertTrue(textView.insertImage(from: pasteboard))
        return try XCTUnwrap(MarkdownStyler.images(in: textView.string).first?.source)
    }

    func testAnImageOffTheCaretsLineIsDrawnAndItsSourceHidden() throws {
        let textView = makeTextView("")
        _ = try pasteOne(into: textView)
        let image = try XCTUnwrap(MarkdownStyler.images(in: textView.string).first)

        XCTAssertEqual(textView.drawnImages.map(\.range), [image.range])
        for index in image.range.location..<NSMaxRange(image.range) {
            XCTAssertTrue(textView.isConcealed(at: index))
        }
    }

    func testTheCaretsOwnImageLineShowsRawMarkdownInstead() throws {
        let textView = makeTextView("")
        textView.revealsCaretLine = true
        _ = try pasteOne(into: textView)
        let image = try XCTUnwrap(MarkdownStyler.images(in: textView.string).first)

        textView.setSelectedRange(NSRange(location: image.range.location + 2, length: 0))

        XCTAssertTrue(textView.drawnImages.isEmpty, "the line being edited shows its source, not a picture")
        for index in image.range.location..<NSMaxRange(image.range) {
            XCTAssertFalse(textView.isConcealed(at: index))
        }
    }

    func testMovingTheCaretOffTheImageLineBringsThePictureBack() throws {
        let textView = makeTextView("")
        textView.revealsCaretLine = true
        _ = try pasteOne(into: textView)
        let image = try XCTUnwrap(MarkdownStyler.images(in: textView.string).first)

        textView.setSelectedRange(NSRange(location: image.range.location + 2, length: 0))
        XCTAssertTrue(textView.drawnImages.isEmpty)
        textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))
        XCTAssertEqual(textView.drawnImages.count, 1)
    }

    func testRestylingReplacesAnEqualSizedImageAtTheSameSourceRange() throws {
        let firstURL = try store.save(imageData: imageData(.png), for: noteID)
        let secondURL = try store.save(imageData: imageData(.png), for: noteID)
        let firstSource = firstURL.absoluteString
        let secondSource = secondURL.absoluteString
        XCTAssertEqual((firstSource as NSString).length, (secondSource as NSString).length)

        let textView = makeTextView("![](\(firstSource))\n")
        XCTAssertEqual(textView.drawnImages.first?.source, firstSource)

        // Replacing an image target can keep the same Markdown shape and image
        // dimensions. The presentation must not keep the previous pixels
        // merely because range and size match.
        textView.string = "![](\(secondSource))\n"
        textView.restyleMarkdown()

        XCTAssertEqual(textView.drawnImages.first?.source, secondSource)
    }

    func testTheTextStorageStillHoldsTheVerbatimSource() throws {
        let textView = makeTextView("")
        _ = try pasteOne(into: textView)
        let before = textView.string
        textView.restyleMarkdown()
        XCTAssertEqual(textView.string, before, "drawing a picture must not rewrite one character")
        XCTAssertTrue(textView.string.contains("![]("))
    }

    func testAMissingFileFallsBackToTheRawSourceWithoutCrashing() throws {
        let textView = makeTextView("")
        let source = try pasteOne(into: textView)
        try FileManager.default.removeItem(at: try XCTUnwrap(store.fileURL(forSource: source)))

        let fresh = makeTextView(textView.string)
        XCTAssertTrue(fresh.drawnImages.isEmpty)
        let image = try XCTUnwrap(MarkdownStyler.images(in: fresh.string).first)
        XCTAssertFalse(fresh.isConcealed(at: image.range.location), "the source stays readable so it can be fixed")
    }

    func testACorruptFileFallsBackToTheRawSource() throws {
        let textView = makeTextView("")
        let source = try pasteOne(into: textView)
        let file = try XCTUnwrap(store.fileURL(forSource: source))
        try Data(repeating: 0, count: 64).write(to: file)

        let fresh = makeTextView(textView.string)
        XCTAssertTrue(fresh.drawnImages.isEmpty)
        XCTAssertFalse(fresh.isConcealed(at: 0))
    }

    func testExternalAndTraversingURLsAreNeverLoaded() {
        for source in [
            "https://example.test/x.png",
            "http://example.test/x.png",
            "file:///etc/passwd",
            "sidenote-attachment://\(UUID().uuidString)/../../escape.png",
        ] {
            let textView = makeTextView("![a](\(source))")
            XCTAssertTrue(textView.drawnImages.isEmpty, "\(source) must never be loaded")
        }
    }

    func testAnotherNotesAttachmentIsNotDisplayed() throws {
        let otherNote = UUID()
        let url = try store.save(imageData: imageData(.png), for: otherNote)
        let textView = makeTextView("![](\(url.absoluteString))")

        XCTAssertTrue(textView.drawnImages.isEmpty)
        XCTAssertFalse(textView.isConcealed(at: 0), "a cross-note reference stays visible as raw source")
    }

    /// The mechanism behind drawing a picture without touching the text: the
    /// run's glyphs are suppressed, so the line has to be grown to make room.
    func testTheImagesLineIsLaidOutTallEnoughToHoldIt() throws {
        let textView = makeTextView("")
        _ = try pasteOne(into: textView, size: NSSize(width: 300, height: 200))
        let drawn = try XCTUnwrap(textView.drawnImages.first)
        let layoutManager = try XCTUnwrap(textView.layoutManager)
        let container = try XCTUnwrap(textView.textContainer)
        layoutManager.ensureLayout(for: container)

        let glyphs = layoutManager.glyphRange(forCharacterRange: drawn.range, actualCharacterRange: nil)
        let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyphs.location, effectiveRange: nil)
        XCTAssertGreaterThanOrEqual(fragment.height, drawn.size.height)
    }

    func testATextOnlyNoteLeavesLineHeightsAlone() throws {
        let plain = makeTextView("one\ntwo\nthree")
        let layoutManager = try XCTUnwrap(plain.layoutManager)
        let container = try XCTUnwrap(plain.textContainer)
        layoutManager.ensureLayout(for: container)
        let height = layoutManager.lineFragmentRect(forGlyphAt: 0, effectiveRange: nil).height
        XCTAssertLessThan(height, 40, "no image, no reserved space")
    }

    // MARK: - Scaling

    func testAWideImageIsScaledDownToTheBodyKeepingItsRatio() throws {
        let textView = makeTextView("")
        _ = try pasteOne(into: textView, size: NSSize(width: 2000, height: 1000))
        let drawn = try XCTUnwrap(textView.drawnImages.first)

        XCTAssertLessThan(drawn.size.width, 400)
        XCTAssertLessThan(drawn.size.height, 400)
        XCTAssertEqual(drawn.size.width / drawn.size.height, 2, accuracy: 0.05)
    }

    func testATallImageIsCappedByHeightAndStillKeepsItsRatio() throws {
        let textView = makeTextView("")
        _ = try pasteOne(into: textView, size: NSSize(width: 100, height: 2000))
        let drawn = try XCTUnwrap(textView.drawnImages.first)

        XCTAssertLessThanOrEqual(drawn.size.height, LiveMarkdownTextView.imageMaxHeight)
        XCTAssertEqual(drawn.size.width / drawn.size.height, 0.05, accuracy: 0.01)
    }

    func testASmallImageIsNeverBlownUp() {
        let natural = CGSize(width: 40, height: 30)
        XCTAssertEqual(
            LiveMarkdownTextView.displaySize(of: natural, fitting: CGSize(width: 800, height: 800)),
            natural
        )
    }

    func testDisplaySizeIsSafeOnDegenerateInput() {
        for natural in [CGSize.zero, CGSize(width: 0, height: 10), CGSize(width: 10, height: 0)] {
            XCTAssertEqual(
                LiveMarkdownTextView.displaySize(of: natural, fitting: CGSize(width: 100, height: 100)),
                .zero
            )
        }
        XCTAssertEqual(
            LiveMarkdownTextView.displaySize(of: CGSize(width: 10, height: 10), fitting: .zero),
            .zero
        )
    }

    // MARK: - Everything else still works

    func testTheOtherLiveMarkdownBehaviorSurvivesAnImageInTheNote() throws {
        let textView = makeTextView("")
        _ = try pasteOne(into: textView)

        // A checklist below the image still ticks, continues, and styles.
        textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))
        textView.insertText("- [ ] milk", replacementRange: textView.selectedRange())
        textView.restyleMarkdown()

        let marker = try XCTUnwrap(MarkdownStyler.taskMarkers(in: textView.string).first)
        XCTAssertTrue(textView.toggleTaskMarker(at: marker.markerOffset))
        XCTAssertTrue(textView.string.contains("- [x] milk"))

        textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))
        textView.insertNewline(nil)
        XCTAssertTrue(textView.string.hasSuffix("- [ ] "), "Enter still starts a fresh unchecked item")
        XCTAssertEqual(MarkdownStyler.images(in: textView.string).count, 1, "and the image is still there")
    }

    // MARK: - Deleting the note

    func testDeletingANoteRemovesTheImagesItOwned() throws {
        let suiteName = "ImagePasteTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let noteStore = try NoteStore(inMemory: true)
        let controller = SideNoteController(
            settings: AppSettings(defaults: defaults),
            store: noteStore,
            attachments: store
        )
        let note = try noteStore.createNote()
        controller.reload()
        let url = try store.save(imageData: try imageData(.png), for: note.id)
        let file = try XCTUnwrap(store.fileURL(for: url))
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))

        controller.delete(note)

        XCTAssertFalse(
            FileManager.default.fileExists(atPath: file.path),
            "a deleted note must not leave its pictures on disk"
        )
    }

    private final class ChangeRecorder: NSObject, NSTextViewDelegate {
        var changes: [String] = []

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            changes.append(textView.string)
        }
    }
}
