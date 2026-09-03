import XCTest
@testable import SideNote

@MainActor
final class AppSettingsTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "SideNoteTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testDefaultsMatchTheSpec() {
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.side, .right)
        XCTAssertEqual(settings.triggerWidth, 6)
        XCTAssertEqual(settings.revealDelayMilliseconds, 120)
        XCTAssertEqual(settings.hideDelayMilliseconds, 400)
        XCTAssertEqual(settings.panelWidth, 380)
        XCTAssertFalse(settings.launchAtLogin)
    }

    func testDelaysAreExposedInSeconds() {
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.revealDelay, 0.120, accuracy: 0.0001)
        XCTAssertEqual(settings.hideDelay, 0.400, accuracy: 0.0001)
    }

    func testValuesPersistAcrossInstances() {
        let settings = AppSettings(defaults: defaults)
        settings.side = .left
        settings.triggerWidth = 12
        settings.panelWidth = 500
        settings.revealDelayMilliseconds = 200
        settings.hideDelayMilliseconds = 900
        settings.launchAtLogin = true

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.side, .left)
        XCTAssertEqual(reloaded.triggerWidth, 12)
        XCTAssertEqual(reloaded.panelWidth, 500)
        XCTAssertEqual(reloaded.revealDelayMilliseconds, 200)
        XCTAssertEqual(reloaded.hideDelayMilliseconds, 900)
        XCTAssertTrue(reloaded.launchAtLogin)
    }

    func testUnknownSideFallsBackToTheDefault() {
        defaults.set("diagonal", forKey: AppSettings.Key.side)
        XCTAssertEqual(AppSettings(defaults: defaults).side, .right)
    }

    func testNonNumericStoredValuesFallBackToDefaults() {
        defaults.set("wide", forKey: AppSettings.Key.panelWidth)
        defaults.set("thin", forKey: AppSettings.Key.triggerWidth)
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.panelWidth, 380)
        XCTAssertEqual(settings.triggerWidth, 6)
    }

    func testStoredValuesOutOfRangeAreClampedOnRead() {
        defaults.set(9999.0, forKey: AppSettings.Key.panelWidth)
        defaults.set(0.5, forKey: AppSettings.Key.triggerWidth)
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.panelWidth, AppSettings.panelWidthRange.upperBound)
        XCTAssertEqual(settings.triggerWidth, AppSettings.triggerWidthRange.lowerBound)
    }

    func testAssignedValuesOutOfRangeAreClampedOnWrite() {
        let settings = AppSettings(defaults: defaults)
        settings.panelWidth = 10_000
        XCTAssertEqual(settings.panelWidth, 600)
        settings.panelWidth = 1
        XCTAssertEqual(settings.panelWidth, 280)
        settings.triggerWidth = 100
        XCTAssertEqual(settings.triggerWidth, 16)
        XCTAssertEqual(AppSettings(defaults: defaults).panelWidth, 280, "the clamped value is what gets persisted")
    }

    func testNonFiniteValuesFallToTheLowerBound() {
        let settings = AppSettings(defaults: defaults)
        settings.panelWidth = .nan
        XCTAssertEqual(settings.panelWidth, 280)
    }

    func testChangingAnySettingNotifiesTheCoordinator() {
        let settings = AppSettings(defaults: defaults)
        var changes = 0
        settings.onChange = { changes += 1 }
        settings.side = .left
        settings.panelWidth = 420
        settings.launchAtLogin = true
        XCTAssertEqual(changes, 3)
    }

    func testSideOppositeMirrors() {
        XCTAssertEqual(PanelSide.left.opposite, .right)
        XCTAssertEqual(PanelSide.right.opposite, .left)
    }
}
