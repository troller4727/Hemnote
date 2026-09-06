import AppKit
import Foundation

/// Where a pasted image lives on disk, and the only URL the body is allowed to
/// point at.
///
/// Everything a note body carries is still Markdown source - the picture is a
/// file beside the store and `![](sidenote-attachment://…)` in the text. Two
/// rules make that safe:
///
/// - **Every name is generated.** The note folder and the file are both UUIDs
///   the app minted, so nothing a user or a clipboard can influence ever reaches
///   the file system as a path component.
/// - **Every read is parsed, then contained.** A URL resolves only when it
///   carries this app's own scheme, a UUID host, and a single `<uuid>.png`
///   component, *and* the resulting path still sits under `root`. `http`,
///   `https`, `file`, and anything with `..` in it resolve to nothing and the
///   editor falls back to showing the raw Markdown.
///
/// `root` is injected so tests never touch the real Application Support tree.
public struct NoteAttachmentStore: Sendable {
    /// The app's own URL scheme. Deliberately not `file:` - a body must not be
    /// able to name an arbitrary path, and a scheme only this store understands
    /// is the cheapest way to guarantee that.
    public static let scheme = "sidenote-attachment"

    public enum AttachmentError: Error, Equatable {
        /// The pasteboard data was not an image any `NSBitmapImageRep` could read.
        case unreadableImage
        /// The image read but produced no PNG encoding.
        case encodingFailed
    }

    /// Directory holding one subdirectory per note.
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    /// `~/Library/Application Support/SideNote/attachments` - beside the note
    /// store, inside the same app-controlled directory.
    ///
    /// Computes a URL only; nothing is created until an image is actually
    /// saved.
    public static func defaultRoot() throws -> URL {
        try NoteStore.defaultDirectory().appendingPathComponent("attachments", isDirectory: true)
    }

    public static func standard() -> NoteAttachmentStore {
        // A missing Application Support directory is not something a note paste
        // can recover from; falling back to a temporary root keeps the editor
        // working for the session instead of crashing it.
        let root = (try? defaultRoot())
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("SideNoteAttachments", isDirectory: true)
        return NoteAttachmentStore(root: root)
    }

    // MARK: - Writing

    /// Normalizes `data` to PNG, writes it under `noteID` with a fresh UUID
    /// name, and hands back the internal URL the body stores.
    ///
    /// PNG for everything: a screen capture arrives as PNG and a copied image
    /// often as TIFF, and normalizing means the reader has exactly one format
    /// and one extension to trust. Throws rather than returning `nil` so a
    /// failure can never be mistaken for "saved but empty" - the caller leaves
    /// the body untouched.
    public func save(imageData data: Data, for noteID: UUID) throws -> URL {
        guard let representation = NSBitmapImageRep(data: data) else { throw AttachmentError.unreadableImage }
        guard let png = representation.representation(using: .png, properties: [:]) else {
            throw AttachmentError.encodingFailed
        }
        let folder = Self.folderName(noteID)
        let directory = root.appendingPathComponent(folder, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = UUID().uuidString.lowercased() + ".png"
        try png.write(to: directory.appendingPathComponent(name), options: .atomic)
        return Self.url(noteID: noteID, fileName: name)
    }

    /// The body's URL for one stored file.
    public static func url(noteID: UUID, fileName: String) -> URL {
        var components = URLComponents()
        components.scheme = scheme
        components.host = folderName(noteID)
        components.path = "/" + fileName
        // Both parts are generated UUID text, so this always forms; the
        // fallback exists only so the type stays non-optional at the call site.
        return components.url ?? URL(fileURLWithPath: "/")
    }

    // MARK: - Reading

    /// The file `url` names, or `nil` when it is not this store's to resolve.
    ///
    /// The parse is the security boundary: scheme, a UUID note folder, and one
    /// `<uuid>.png` component. `..` is not a UUID, so traversal fails at the
    /// parse; the containment check afterwards is the second lock, and catches
    /// anything a future percent-decoding change might let through.
    public func fileURL(for url: URL) -> URL? {
        guard url.scheme?.lowercased() == Self.scheme,
              let host = url.host?.lowercased(),
              UUID(uuidString: host) != nil else { return nil }
        let components = url.pathComponents.filter { $0 != "/" }
        guard components.count == 1 else { return nil }
        let name = components[0]
        guard (name as NSString).pathExtension.lowercased() == "png",
              UUID(uuidString: (name as NSString).deletingPathExtension) != nil else { return nil }

        let candidate = root
            .appendingPathComponent(host, isDirectory: true)
            .appendingPathComponent(name)
        guard Self.root(root, contains: candidate) else { return nil }
        return candidate
    }

    /// The file for a body's raw Markdown target, which may be any text at all.
    public func fileURL(forSource source: String) -> URL? {
        guard let url = URL(string: source) else { return nil }
        return fileURL(for: url)
    }

    /// Resolves `source` only when it belongs to `noteID`.
    ///
    /// The general parser above proves that a URL is somewhere inside this
    /// store. The editor uses this narrower form so hand-editing one note's
    /// Markdown cannot make it display another note's attachment directory.
    public func fileURL(forSource source: String, belongingTo noteID: UUID) -> URL? {
        guard let url = URL(string: source),
              url.host?.lowercased() == Self.folderName(noteID) else { return nil }
        return fileURL(for: url)
    }

    // MARK: - Deleting

    /// Removes one note's whole attachment directory. Best effort: a note that
    /// never held an image has no directory, and a failure to remove one is not
    /// worth failing the delete over.
    public func removeAttachments(for noteID: UUID) {
        let directory = root.appendingPathComponent(Self.folderName(noteID), isDirectory: true)
        guard Self.root(root, contains: directory) else { return }
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Paths

    private static func folderName(_ noteID: UUID) -> String {
        noteID.uuidString.lowercased()
    }

    /// Whether `candidate` really resolves to something strictly inside `root`.
    /// Both sides are standardized and symlink-resolved so `/var` and
    /// `/private/var` cannot disagree.
    static func root(_ root: URL, contains candidate: URL) -> Bool {
        let base = root.standardizedFileURL.resolvingSymlinksInPath().path
        let path = candidate.standardizedFileURL.resolvingSymlinksInPath().path
        let prefix = base.hasSuffix("/") ? base : base + "/"
        return path.hasPrefix(prefix)
    }
}
