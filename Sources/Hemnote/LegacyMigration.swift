import Foundation

/// One-time carry-over from the app's previous identity, SideNote
/// (`com.sidenote.SideNote`), to Hemnote. Runs before SwiftData opens anything.
///
/// - **Notes.** `~/Library/Application Support/SideNote` is copied, whole, to
///   `…/Hemnote` - store, `-wal`, `-shm`, and `attachments/`. The copy is made
///   into a temporary sibling and renamed into place only once it is complete,
///   so a crash mid-copy never leaves a half-filled `Hemnote` folder that would
///   look finished. An existing `Hemnote` folder is never touched, and the old
///   folder is left exactly where it was: nothing is deleted.
/// - **Settings.** If the Hemnote defaults domain holds none of the app's keys,
///   every one of them present in the old domain is copied, once; a flag stops
///   it from ever running again.
///
/// Note bodies are not rewritten: `sidenote-attachment://` stays the canonical
/// image scheme.
public enum LegacyMigration {
    public static let legacyBundleIdentifier = "com.sidenote.SideNote"
    public static let legacyFolderName = "SideNote"
    public static let settingsMigratedKey = "migratedFromSideNote"

    /// Every key `AppSettings` persists.
    public static let settingsKeys: [String] = [
        AppSettings.Key.side, AppSettings.Key.triggerWidth, AppSettings.Key.revealDelay,
        AppSettings.Key.hideDelay, AppSettings.Key.panelWidth, AppSettings.Key.cardHeight,
        AppSettings.Key.railPosition, AppSettings.Key.tabPositions, AppSettings.Key.cardWidths,
        AppSettings.Key.cardHeights, AppSettings.Key.launchAtLogin, AppSettings.Key.language,
    ]

    /// Copies `legacy` to `destination` when `destination` does not exist yet.
    ///
    /// - Returns: whether a copy was made.
    @discardableResult
    public static func migrateDataDirectory(from legacy: URL, to destination: URL) throws -> Bool {
        let files = FileManager.default
        guard !files.fileExists(atPath: destination.path),
              files.fileExists(atPath: legacy.path) else { return false }
        let staging = destination.deletingLastPathComponent()
            .appendingPathComponent(".\(destination.lastPathComponent).migrating-\(UUID().uuidString)")
        do {
            try files.copyItem(at: legacy, to: staging)
            // Fails, leaving the destination alone, if one appeared meanwhile.
            try files.moveItem(at: staging, to: destination)
        } catch {
            try? files.removeItem(at: staging)
            throw error
        }
        return true
    }

    /// Copies the known settings out of `legacyDomain` (the old app's
    /// persistent domain) into `defaults`, once.
    ///
    /// - Returns: whether anything was copied.
    @discardableResult
    public static func migrateSettings(from legacyDomain: [String: Any]?, to defaults: UserDefaults) -> Bool {
        guard !defaults.bool(forKey: settingsMigratedKey) else { return false }
        defer { defaults.set(true, forKey: settingsMigratedKey) }
        // A domain the user has already configured is theirs; leave it alone.
        guard let legacyDomain,
              !settingsKeys.contains(where: { defaults.object(forKey: $0) != nil }) else { return false }
        var copied = false
        for key in settingsKeys {
            guard let value = legacyDomain[key] else { continue }
            defaults.set(value, forKey: key)
            copied = true
        }
        return copied
    }

    /// Whether `bundleURL` is an installed copy - directly in `/Applications`
    /// or `~/Applications` - rather than a development build.
    public static func isInstalledApp(_ bundleURL: URL) -> Bool {
        let parent = bundleURL.standardizedFileURL.deletingLastPathComponent().path
        let home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path
        return parent == "/Applications" || parent == home
    }

    /// The real-machine entry point. Returns the folder notes should be read
    /// from: the Hemnote folder normally, or - if the copy failed - the legacy
    /// folder itself for this session, so a failed migration can never show an
    /// empty note list or leave behind an empty Hemnote folder that would stop
    /// the next launch from retrying.
    @MainActor
    public static func run(defaults: UserDefaults = .standard) -> (dataDirectory: URL?, settingsMigrated: Bool) {
        let settingsMigrated = migrateSettings(
            from: defaults.persistentDomain(forName: legacyBundleIdentifier),
            to: defaults
        )
        guard let destination = try? NoteStore.defaultDirectory() else { return (nil, settingsMigrated) }
        let legacy = destination.deletingLastPathComponent()
            .appendingPathComponent(legacyFolderName, isDirectory: true)
        do {
            try migrateDataDirectory(from: legacy, to: destination)
            return (destination, settingsMigrated)
        } catch {
            NSLog("Hemnote: copying \(legacy.path) failed (\(error)); using it in place this session")
            return (legacy, settingsMigrated)
        }
    }
}
