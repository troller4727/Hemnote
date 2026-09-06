import AppKit
import XCTest
@testable import SideNote

/// The file half of pasted images: what is written, under what name, and - the
/// part that matters most - what a body is allowed to point at.
///
/// Every test runs against a fresh temporary root. The default Application
/// Support location is never constructed here, so no real note's attachments can
/// be read or removed by this suite.
final class NoteAttachmentStoreTests: XCTestCase {
    private var root: URL!
    private var store: NoteAttachmentStore!

    override func setUpWithError() throws {
        try super.setUpWithError()
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SideNoteAttachmentTests-\(UUID().uuidString)", isDirectory: true)
        store = NoteAttachmentStore(root: root)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
        root = nil
        store = nil
        try super.tearDownWithError()
    }

    // MARK: - Fixtures

    /// A tiny real image, in whichever format the pasteboard would carry.
    private func imageData(_ type: NSBitmapImageRep.FileType, size: NSSize = NSSize(width: 6, height: 4)) throws -> Data {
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
        NSColor.systemTeal.setFill()
        NSRect(origin: .zero, size: size).fill()
        NSGraphicsContext.restoreGraphicsState()
        return try XCTUnwrap(representation.representation(using: type, properties: [:]))
    }

    // MARK: - Saving

    func testPNGPasteboardDataIsStoredAsPNG() throws {
        let noteID = UUID()
        let url = try store.save(imageData: try imageData(.png), for: noteID)
        let file = try XCTUnwrap(store.fileURL(for: url))
        XCTAssertEqual(file.pathExtension, "png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        // Not just the extension - the bytes really are PNG.
        XCTAssertEqual(try Data(contentsOf: file).prefix(8), Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))
    }

    func testTIFFPasteboardDataIsNormalizedToPNG() throws {
        let noteID = UUID()
        let url = try store.save(imageData: try imageData(.tiff), for: noteID)
        let file = try XCTUnwrap(store.fileURL(for: url))
        XCTAssertEqual(file.pathExtension, "png", "one stored format, whatever the clipboard carried")
        XCTAssertEqual(try Data(contentsOf: file).prefix(4), Data([0x89, 0x50, 0x4E, 0x47]))
        let loaded = try XCTUnwrap(NSImage(contentsOf: file))
        XCTAssertEqual(loaded.size, NSSize(width: 6, height: 4), "the picture survives the conversion")
    }

    func testEverySaveGetsItsOwnName() throws {
        let noteID = UUID()
        let data = try imageData(.png)
        var urls: Set<String> = []
        for _ in 0..<8 {
            urls.insert(try store.save(imageData: data, for: noteID).absoluteString)
        }
        XCTAssertEqual(urls.count, 8, "identical bytes must never collide onto one file")
        let files = try FileManager.default.contentsOfDirectory(
            at: root.appendingPathComponent(noteID.uuidString.lowercased()),
            includingPropertiesForKeys: nil
        )
        XCTAssertEqual(files.count, 8)
    }

    func testTheStoredNameIsAGeneratedUUIDAndNothingFromTheClipboard() throws {
        let url = try store.save(imageData: try imageData(.png), for: UUID())
        let name = try XCTUnwrap(store.fileURL(for: url)).lastPathComponent
        XCTAssertNotNil(UUID(uuidString: (name as NSString).deletingPathExtension))
    }

    func testNonImageDataIsRefusedAndNothingIsWritten() throws {
        let noteID = UUID()
        XCTAssertThrowsError(try store.save(imageData: Data("not an image".utf8), for: noteID)) { error in
            XCTAssertEqual(error as? NoteAttachmentStore.AttachmentError, .unreadableImage)
        }
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: root.appendingPathComponent(noteID.uuidString.lowercased()).path),
            "a refused save must not even create the note's folder"
        )
    }

    func testEachNoteGetsItsOwnFolder() throws {
        let first = UUID()
        let second = UUID()
        let data = try imageData(.png)
        let a = try XCTUnwrap(store.fileURL(for: try store.save(imageData: data, for: first)))
        let b = try XCTUnwrap(store.fileURL(for: try store.save(imageData: data, for: second)))
        XCTAssertNotEqual(a.deletingLastPathComponent(), b.deletingLastPathComponent())
    }

    // MARK: - What a body may point at

    func testAnInternalURLResolvesInsideTheRoot() throws {
        let url = try store.save(imageData: try imageData(.png), for: UUID())
        XCTAssertEqual(url.scheme, NoteAttachmentStore.scheme)
        let file = try XCTUnwrap(store.fileURL(for: url))
        XCTAssertTrue(NoteAttachmentStore.root(root, contains: file))
    }

    func testExternalAndArbitraryFileURLsResolveToNothing() {
        for source in [
            "https://example.test/photo.png",
            "http://example.test/photo.png",
            "file:///etc/passwd",
            "file:///Users/someone/Pictures/private.png",
            "data:image/png;base64,AAAA",
            "/tmp/photo.png",
            "photo.png",
            "",
        ] {
            XCTAssertNil(store.fileURL(forSource: source), "\(source) must not load")
        }
    }

    func testPathTraversalDoesNotEscapeTheRoot() {
        for source in [
            "sidenote-attachment://../../../../etc/passwd",
            "sidenote-attachment://\(UUID().uuidString)/../../secret.png",
            "sidenote-attachment://\(UUID().uuidString)/..%2F..%2Fsecret.png",
            "sidenote-attachment://\(UUID().uuidString)/nested/deeper.png",
            "sidenote-attachment:///only-a-path.png",
        ] {
            XCTAssertNil(store.fileURL(forSource: source), "\(source) must not escape the store")
        }
    }

    func testOnlyGeneratedUUIDNamesResolve() {
        let noteID = UUID().uuidString.lowercased()
        XCTAssertNil(store.fileURL(forSource: "sidenote-attachment://\(noteID)/notauuid.png"))
        XCTAssertNil(store.fileURL(forSource: "sidenote-attachment://\(noteID)/\(UUID().uuidString).jpg"))
        XCTAssertNil(store.fileURL(forSource: "sidenote-attachment://not-a-uuid/\(UUID().uuidString).png"))
        XCTAssertNotNil(store.fileURL(forSource: "sidenote-attachment://\(noteID)/\(UUID().uuidString).png"))
    }

    func testAnotherStoresURLResolvesUnderThisStoresRoot() throws {
        // Containment is relative to *this* store's root, so a URL cannot reach
        // across into a different root by carrying one in its text.
        let url = try store.save(imageData: try imageData(.png), for: UUID())
        let other = NoteAttachmentStore(
            root: root.appendingPathComponent("elsewhere", isDirectory: true)
        )
        let resolved = try XCTUnwrap(other.fileURL(for: url))
        XCTAssertTrue(resolved.path.contains("elsewhere"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: resolved.path))
    }

    func testANoteSpecificResolutionRejectsAnotherNotesAttachment() throws {
        let owner = UUID()
        let other = UUID()
        let url = try store.save(imageData: imageData(.png), for: owner)

        XCTAssertNotNil(store.fileURL(forSource: url.absoluteString, belongingTo: owner))
        XCTAssertNil(store.fileURL(forSource: url.absoluteString, belongingTo: other))
    }

    // MARK: - Deleting a note

    func testDeletingANoteRemovesOnlyItsOwnAttachments() throws {
        let kept = UUID()
        let removed = UUID()
        let data = try imageData(.png)
        let keptURL = try store.save(imageData: data, for: kept)
        let removedURL = try store.save(imageData: data, for: removed)

        store.removeAttachments(for: removed)

        XCTAssertFalse(FileManager.default.fileExists(atPath: try XCTUnwrap(store.fileURL(for: removedURL)).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(store.fileURL(for: keptURL)).path))
    }

    func testRemovingAttachmentsForANoteThatNeverHadAnyIsHarmless() {
        store.removeAttachments(for: UUID())
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path), "nothing is created just to be deleted")
    }

    // MARK: - Containment

    func testContainmentRejectsTheRootItselfAndItsSiblings() {
        XCTAssertFalse(NoteAttachmentStore.root(root, contains: root))
        XCTAssertFalse(NoteAttachmentStore.root(root, contains: root.deletingLastPathComponent()))
        XCTAssertFalse(
            NoteAttachmentStore.root(root, contains: root.appendingPathComponent("../sibling/x.png"))
        )
        XCTAssertTrue(NoteAttachmentStore.root(root, contains: root.appendingPathComponent("a/b.png")))
    }
}
