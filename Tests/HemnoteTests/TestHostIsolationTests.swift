import XCTest
@testable import Hemnote

/// The test bundle is hosted by Hemnote.app itself. These pin the guard that
/// keeps that host away from the owner's real notes, defaults, and login item.
@MainActor
final class TestHostIsolationTests: XCTestCase {
    func testHostDetectsItIsRunningTests() {
        XCTAssertTrue(AppDelegate.isRunningTests)
    }

    func testHostUsesAnInMemoryStoreAndNoRealAttachmentRoot() throws {
        let environment = AppEnvironment.shared
        XCTAssertNil(environment.store.storeURL, "the test host must not open an on-disk store")
        XCTAssertNotEqual(environment.controller.attachments.root, try NoteAttachmentStore.defaultRoot())
        XCTAssertFalse(environment.controller.attachments.root.path.contains("Application Support"))
    }

    func testOnlyAnInstalledCopyCountsAsInstalled() {
        XCTAssertTrue(LegacyMigration.isInstalledApp(URL(fileURLWithPath: "/Applications/Hemnote.app")))
        XCTAssertTrue(LegacyMigration.isInstalledApp(
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Hemnote.app")
        ))
        XCTAssertFalse(LegacyMigration.isInstalledApp(URL(fileURLWithPath:
            "/Users/me/Library/Developer/Xcode/DerivedData/Hemnote-abc/Build/Products/Debug/Hemnote.app")))
        XCTAssertFalse(LegacyMigration.isInstalledApp(URL(fileURLWithPath: "/Applications/Sub/../../tmp/Hemnote.app")))
    }
}
