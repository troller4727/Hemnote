import XCTest
@testable import Hemnote

@MainActor
final class LegacyMigrationTests: XCTestCase {
    private var root: URL!
    private var legacy: URL { root.appendingPathComponent("SideNote", isDirectory: true) }
    private var destination: URL { root.appendingPathComponent("Hemnote", isDirectory: true) }

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("HemnoteMigrationTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func write(_ text: String, _ path: String, in folder: URL) throws {
        let url = folder.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func read(_ path: String, in folder: URL) throws -> String {
        try String(contentsOf: folder.appendingPathComponent(path), encoding: .utf8)
    }

    func testCopiesStoreSidecarsAndAttachmentsAndKeepsTheLegacyFolder() throws {
        let image = "attachments/\(UUID().uuidString.lowercased())/\(UUID().uuidString.lowercased()).png"
        let files = ["SideNote.store", "SideNote.store-wal", "SideNote.store-shm", image]
        for file in files { try write("content of \(file)", file, in: legacy) }

        XCTAssertTrue(try LegacyMigration.migrateDataDirectory(from: legacy, to: destination))

        for file in files {
            XCTAssertEqual(try read(file, in: destination), "content of \(file)")
            XCTAssertEqual(try read(file, in: legacy), "content of \(file)", "the old folder stays intact")
        }
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: root.path)
        XCTAssertEqual(Set(leftovers), ["SideNote", "Hemnote"], "no staging folder is left behind")
    }

    func testNeverOverwritesAnExistingDestination() throws {
        try write("old", "SideNote.store", in: legacy)
        try write("new", "SideNote.store", in: destination)

        XCTAssertFalse(try LegacyMigration.migrateDataDirectory(from: legacy, to: destination))
        XCTAssertEqual(try read("SideNote.store", in: destination), "new")
    }

    func testDoesNothingWithoutALegacyFolder() throws {
        XCTAssertFalse(try LegacyMigration.migrateDataDirectory(from: legacy, to: destination))
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
    }

    func testMigratedStoreOpensWithItsNotes() throws {
        try FileManager.default.createDirectory(at: legacy, withIntermediateDirectories: true)
        do {
            let old = try NoteStore(directory: legacy)
            try old.createNote(title: "Carried over", body: "![](sidenote-attachment://x/y.png)")
        }
        try LegacyMigration.migrateDataDirectory(from: legacy, to: destination)
        let migrated = try NoteStore(directory: destination)
        let notes = try migrated.notes()
        XCTAssertEqual(notes.map(\.title), ["Carried over"])
        XCTAssertEqual(notes.first?.body, "![](sidenote-attachment://x/y.png)", "bodies are not rewritten")
    }

    // MARK: - Settings

    private func freshDefaults() -> (UserDefaults, String) {
        let name = "HemnoteMigrationTests.\(UUID().uuidString)"
        return (UserDefaults(suiteName: name)!, name)
    }

    func testCopiesKnownSettingsOnce() {
        let (defaults, name) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let tab = UUID().uuidString
        let legacy: [String: Any] = [
            AppSettings.Key.side: "left",
            AppSettings.Key.panelWidth: 420.0,
            AppSettings.Key.tabPositions: [tab: 0.5],
            AppSettings.Key.launchAtLogin: true,
            AppSettings.Key.language: "ko",
            "unrelatedKey": "ignored",
        ]

        XCTAssertTrue(LegacyMigration.migrateSettings(from: legacy, to: defaults))
        XCTAssertEqual(defaults.string(forKey: AppSettings.Key.side), "left")
        XCTAssertEqual(defaults.double(forKey: AppSettings.Key.panelWidth), 420)
        XCTAssertEqual(defaults.dictionary(forKey: AppSettings.Key.tabPositions) as? [String: Double], [tab: 0.5])
        XCTAssertTrue(defaults.bool(forKey: AppSettings.Key.launchAtLogin))
        XCTAssertNil(defaults.object(forKey: "unrelatedKey"))

        // A later change survives a second launch.
        defaults.set("right", forKey: AppSettings.Key.side)
        XCTAssertFalse(LegacyMigration.migrateSettings(from: legacy, to: defaults))
        XCTAssertEqual(defaults.string(forKey: AppSettings.Key.side), "right")
    }

    func testLeavesAnAlreadyConfiguredDomainAlone() {
        let (defaults, name) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(300.0, forKey: AppSettings.Key.panelWidth)

        XCTAssertFalse(LegacyMigration.migrateSettings(from: [AppSettings.Key.side: "left"], to: defaults))
        XCTAssertNil(defaults.object(forKey: AppSettings.Key.side))
        XCTAssertTrue(defaults.bool(forKey: LegacyMigration.settingsMigratedKey))
    }

    func testReadsTheLegacyDomainByName() {
        let (old, oldName) = freshDefaults()
        let (defaults, name) = freshDefaults()
        defer {
            old.removePersistentDomain(forName: oldName)
            defaults.removePersistentDomain(forName: name)
        }
        old.set(250.0, forKey: AppSettings.Key.hideDelay)

        LegacyMigration.migrateSettings(from: UserDefaults.standard.persistentDomain(forName: oldName), to: defaults)
        XCTAssertEqual(AppSettings(defaults: defaults).hideDelayMilliseconds, 250)
    }

    func testNoLegacyDomainIsANoOp() {
        let (defaults, name) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertFalse(LegacyMigration.migrateSettings(from: nil, to: defaults))
        XCTAssertNil(defaults.object(forKey: AppSettings.Key.side))
    }
}
