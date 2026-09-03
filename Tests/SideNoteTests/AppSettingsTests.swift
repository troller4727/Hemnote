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
        XCTAssertEqual(settings.panelWidth, 285)
        XCTAssertEqual(settings.cardHeight, 300)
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
        settings.cardHeight = 420
        settings.revealDelayMilliseconds = 200
        settings.hideDelayMilliseconds = 900
        settings.launchAtLogin = true

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.side, .left)
        XCTAssertEqual(reloaded.triggerWidth, 12)
        XCTAssertEqual(reloaded.panelWidth, 500)
        XCTAssertEqual(reloaded.cardHeight, 420)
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
        XCTAssertEqual(settings.panelWidth, 285)
        XCTAssertEqual(settings.triggerWidth, 6)
    }

    /// A defaults domain written by a build without a card height must simply
    /// read the new default back; nothing is migrated.
    func testAnOlderDefaultsDomainGetsTheCompactCardDefaults() {
        defaults.set(6.0, forKey: AppSettings.Key.triggerWidth)
        XCTAssertNil(defaults.object(forKey: AppSettings.Key.cardHeight))
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.cardHeight, AppSettings.defaultCardHeight)
        XCTAssertEqual(settings.panelWidth, AppSettings.defaultPanelWidth)
    }

    func testStoredCardHeightIsClampedIntoRange() {
        defaults.set(9_000.0, forKey: AppSettings.Key.cardHeight)
        XCTAssertEqual(AppSettings(defaults: defaults).cardHeight, AppSettings.cardHeightRange.upperBound)

        let settings = AppSettings(defaults: defaults)
        settings.cardHeight = 1
        XCTAssertEqual(settings.cardHeight, AppSettings.cardHeightRange.lowerBound)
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

    /// The callback drives panel geometry, so it must observe the value that
    /// was just assigned, not the one it replaced.
    func testOnChangeObservesTheNewNumericValues() {
        let settings = AppSettings(defaults: defaults)
        var seen: [Double] = []

        settings.onChange = { seen.append(settings.triggerWidth) }
        settings.triggerWidth = 11
        XCTAssertEqual(seen, [11])

        seen = []
        settings.onChange = { seen.append(settings.panelWidth) }
        settings.panelWidth = 520
        XCTAssertEqual(seen, [520])

        seen = []
        settings.onChange = { seen.append(settings.revealDelayMilliseconds) }
        settings.revealDelayMilliseconds = 260
        XCTAssertEqual(seen, [260])

        seen = []
        settings.onChange = { seen.append(settings.hideDelayMilliseconds) }
        settings.hideDelayMilliseconds = 750
        XCTAssertEqual(seen, [750])
    }

    func testOnChangeObservesTheClampedValueNotTheRawAssignment() {
        let settings = AppSettings(defaults: defaults)
        var seen: [Double] = []
        settings.onChange = { seen.append(settings.panelWidth) }
        settings.panelWidth = 10_000
        XCTAssertEqual(seen, [600], "the callback must see the clamped value that was stored")
    }

    func testOnChangeObservesTheNewSideAndLaunchAtLogin() {
        let settings = AppSettings(defaults: defaults)
        var sides: [PanelSide] = []
        settings.onChange = { sides.append(settings.side) }
        settings.side = .left
        XCTAssertEqual(sides, [.left])

        var flags: [Bool] = []
        settings.onChange = { flags.append(settings.launchAtLogin) }
        settings.launchAtLogin = true
        XCTAssertEqual(flags, [true])
    }

    func testOnChangeObservesAValueAlreadyPersisted() {
        let settings = AppSettings(defaults: defaults)
        var persisted: [Double] = []
        settings.onChange = { [defaults] in
            persisted.append(defaults!.double(forKey: AppSettings.Key.panelWidth))
        }
        settings.panelWidth = 420
        XCTAssertEqual(persisted, [420], "the write must land before the notification")
    }

    func testSideOppositeMirrors() {
        XCTAssertEqual(PanelSide.left.opposite, .right)
        XCTAssertEqual(PanelSide.right.opposite, .left)
    }
}
