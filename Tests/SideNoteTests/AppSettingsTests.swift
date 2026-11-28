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
        XCTAssertEqual(settings.railPosition, 0, "the rail starts at the top, as it always did")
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
        settings.railPosition = 0.62
        settings.revealDelayMilliseconds = 200
        settings.hideDelayMilliseconds = 900
        settings.launchAtLogin = true

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.side, .left)
        XCTAssertEqual(reloaded.triggerWidth, 12)
        XCTAssertEqual(reloaded.panelWidth, 500)
        XCTAssertEqual(reloaded.cardHeight, 420)
        XCTAssertEqual(reloaded.railPosition, 0.62, "the dragged placement must survive a relaunch")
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

    // MARK: - Rail position

    func testRailPositionIsClampedToTheNormalizedRange() {
        let settings = AppSettings(defaults: defaults)
        settings.railPosition = 4.2
        XCTAssertEqual(settings.railPosition, 1)
        settings.railPosition = -1
        XCTAssertEqual(settings.railPosition, 0)
        settings.railPosition = .nan
        XCTAssertEqual(settings.railPosition, 0, "a broken value falls back to the top, not off the screen")
    }

    func testAnOutOfRangeStoredRailPositionIsClampedOnRead() {
        defaults.set(9.0, forKey: AppSettings.Key.railPosition)
        XCTAssertEqual(AppSettings(defaults: defaults).railPosition, 1)
        defaults.set("halfway", forKey: AppSettings.Key.railPosition)
        XCTAssertEqual(AppSettings(defaults: defaults).railPosition, 0, "a non-numeric value is not trusted")
    }

    /// A defaults domain written before the rail could be moved has no key, and
    /// must simply read back the top.
    func testAnOlderDefaultsDomainKeepsTheRailAtTheTop() {
        defaults.set(6.0, forKey: AppSettings.Key.triggerWidth)
        XCTAssertNil(defaults.object(forKey: AppSettings.Key.railPosition))
        XCTAssertEqual(AppSettings(defaults: defaults).railPosition, AppSettings.defaultRailPosition)
        XCTAssertEqual(AppSettings.defaultRailPosition, PanelGeometry.defaultRailPosition)
    }

    func testChangingTheRailPositionNotifiesObserversWithTheStoredValue() {
        let settings = AppSettings(defaults: defaults)
        var seen: [Double] = []
        settings.onChange = { [defaults] in seen.append(defaults!.double(forKey: AppSettings.Key.railPosition)) }
        settings.railPosition = 0.25
        XCTAssertEqual(seen, [0.25])
    }

    // MARK: - Per-tab positions

    func testANoteWithNoStoredPositionReadsBackNothing() {
        XCTAssertNil(AppSettings(defaults: defaults).tabPosition(for: UUID()))
    }

    func testATabPositionSurvivesARelaunch() {
        let a = UUID()
        let b = UUID()
        let settings = AppSettings(defaults: defaults)
        settings.setTabPosition(0.25, for: a)
        settings.setTabPosition(0.8, for: b)

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.tabPosition(for: a), 0.25)
        XCTAssertEqual(reloaded.tabPosition(for: b), 0.8)
        XCTAssertNil(reloaded.tabPosition(for: UUID()))
    }

    func testStoringOneTabsPositionLeavesEveryOtherAlone() {
        let a = UUID()
        let b = UUID()
        let settings = AppSettings(defaults: defaults)
        settings.setTabPosition(0.25, for: a)
        settings.setTabPosition(0.8, for: b)
        settings.setTabPosition(0.4, for: b)
        XCTAssertEqual(settings.tabPosition(for: a), 0.25, "only the dragged tab may move")
        XCTAssertEqual(settings.tabPosition(for: b), 0.4)
    }

    func testATabPositionIsClampedToTheNormalizedRange() {
        let id = UUID()
        let settings = AppSettings(defaults: defaults)
        settings.setTabPosition(4.2, for: id)
        XCTAssertEqual(settings.tabPosition(for: id), 1)
        settings.setTabPosition(-1, for: id)
        XCTAssertEqual(settings.tabPosition(for: id), 0)
        settings.setTabPosition(.nan, for: id)
        XCTAssertEqual(settings.tabPosition(for: id), 0, "a broken value falls back to the top, not off the screen")
    }

    func testDeletingANotesPositionForgetsOnlyThatNote() {
        let a = UUID()
        let b = UUID()
        let settings = AppSettings(defaults: defaults)
        settings.setTabPosition(0.25, for: a)
        settings.setTabPosition(0.8, for: b)
        settings.setTabPosition(nil, for: a)
        XCTAssertNil(settings.tabPosition(for: a))
        XCTAssertEqual(settings.tabPosition(for: b), 0.8)
        XCTAssertNil(AppSettings(defaults: defaults).tabPosition(for: a), "the removal must persist too")
    }

    func testForgettingAPositionThatWasNeverStoredWritesNothing() {
        let settings = AppSettings(defaults: defaults)
        var notifications = 0
        settings.onChange = { notifications += 1 }
        settings.setTabPosition(nil, for: UUID())
        XCTAssertEqual(notifications, 0)
        XCTAssertNil(defaults.object(forKey: AppSettings.Key.tabPositions))
    }

    /// One hand-edited entry must not strand a tab off screen, and must not
    /// discard the placements around it either.
    func testABrokenStoredEntryIsDroppedWithoutLosingTheRest() {
        let good = UUID()
        defaults.set(
            [
                good.uuidString: 0.5,
                UUID().uuidString: "halfway",
                UUID().uuidString: Double.nan,
                "not-a-uuid": 0.5,
                UUID().uuidString: 9.0
            ] as [String: Any],
            forKey: AppSettings.Key.tabPositions
        )
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.tabPosition(for: good), 0.5)
        for stored in [0.0, 0.5, 1.0] {
            XCTAssertTrue(
                AppSettings.positionRange.contains(stored),
                "every surviving entry must be inside the normalized range"
            )
        }
    }

    /// A defaults domain written before tabs had their own placements has no key
    /// at all, and every note simply falls back to the default layout.
    func testAnOlderDefaultsDomainHasNoTabPositions() {
        defaults.set(6.0, forKey: AppSettings.Key.triggerWidth)
        defaults.set(0.6, forKey: AppSettings.Key.railPosition)
        XCTAssertNil(defaults.object(forKey: AppSettings.Key.tabPositions))
        let settings = AppSettings(defaults: defaults)
        XCTAssertNil(settings.tabPosition(for: UUID()))
        XCTAssertEqual(settings.railPosition, 0.6, "the old whole-rail placement is kept, not discarded")
        XCTAssertEqual(settings.triggerWidth, 6, "and every other setting survives untouched")
    }

    func testStoringATabPositionNotifiesObservers() {
        let settings = AppSettings(defaults: defaults)
        var notifications = 0
        settings.onChange = { notifications += 1 }
        settings.setTabPosition(0.25, for: UUID())
        XCTAssertEqual(notifications, 1)
    }

    func testSideOppositeMirrors() {
        XCTAssertEqual(PanelSide.left.opposite, .right)
        XCTAssertEqual(PanelSide.right.opposite, .left)
    }
}

/// Per-note card sizes. Stored beside the tab placements in `UserDefaults` for
/// the same reason: adding a field to `Note` would mean migrating the user's
/// on-disk SwiftData store.
@MainActor
final class AppSettingsCardSizeTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!
    private let note = UUID()
    private let other = UUID()

    override func setUp() {
        super.setUp()
        suiteName = "SideNoteTests.CardSize.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testANoteThatWasNeverResizedUsesTheGlobalSetting() {
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.cardSize(for: note), CGSize(width: 285, height: 300))

        settings.panelWidth = 400
        settings.cardHeight = 500
        XCTAssertEqual(
            settings.cardSize(for: note),
            CGSize(width: 400, height: 500),
            "an unresized note follows the global setting, before and after it changes"
        )
    }

    func testAResizedNoteKeepsItsOwnSize() {
        let settings = AppSettings(defaults: defaults)
        settings.setCardSize(CGSize(width: 420, height: 480), for: note)

        XCTAssertEqual(settings.cardSize(for: note), CGSize(width: 420, height: 480))
        XCTAssertEqual(settings.cardSize(for: other), CGSize(width: 285, height: 300), "only that note")

        settings.panelWidth = 320
        XCTAssertEqual(settings.cardSize(for: note).width, 420, "the global setting no longer applies to it")
    }

    func testACardSizeSurvivesARelaunch() {
        AppSettings(defaults: defaults).setCardSize(CGSize(width: 512, height: 640), for: note)
        XCTAssertEqual(AppSettings(defaults: defaults).cardSize(for: note), CGSize(width: 512, height: 640))
    }

    func testASizeIsClampedIntoRangeOnTheWayIn() {
        let settings = AppSettings(defaults: defaults)
        settings.setCardSize(CGSize(width: 10_000, height: 10_000), for: note)
        XCTAssertEqual(settings.cardSize(for: note), CGSize(width: 600, height: 700))

        settings.setCardSize(CGSize(width: -5, height: 0), for: note)
        XCTAssertEqual(settings.cardSize(for: note), CGSize(width: 280, height: 200))
    }

    func testAnOutOfRangeOrBrokenStoredEntryIsRepairedOnRead() {
        defaults.set([note.uuidString: 5_000.0, "not-a-uuid": 300.0], forKey: AppSettings.Key.cardWidths)
        defaults.set([note.uuidString: Double.nan, other.uuidString: 350.0], forKey: AppSettings.Key.cardHeights)

        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.cardSize(for: note).width, 600, "clamped, not trusted")
        XCTAssertEqual(settings.cardSize(for: note).height, 300, "a broken height falls back to the global one")
        XCTAssertEqual(settings.cardSize(for: other).height, 350, "one bad entry must not discard the rest")
    }

    func testAnOlderDefaultsDomainHasNoCardSizes() {
        defaults.set(320.0, forKey: AppSettings.Key.panelWidth)
        defaults.set(360.0, forKey: AppSettings.Key.cardHeight)
        // Nothing was ever written under the new keys.
        XCTAssertNil(defaults.dictionary(forKey: AppSettings.Key.cardWidths))

        XCTAssertEqual(
            AppSettings(defaults: defaults).cardSize(for: note),
            CGSize(width: 320, height: 360),
            "every existing note opens at exactly the size it always did"
        )
    }

    func testForgettingASizeForgetsOnlyThatNote() {
        let settings = AppSettings(defaults: defaults)
        settings.setCardSize(CGSize(width: 420, height: 480), for: note)
        settings.setCardSize(CGSize(width: 350, height: 400), for: other)

        settings.setCardSize(nil, for: note)

        XCTAssertEqual(settings.cardSize(for: note), CGSize(width: 285, height: 300), "back to the global size")
        XCTAssertEqual(settings.cardSize(for: other), CGSize(width: 350, height: 400))
    }

    func testForgettingASizeThatWasNeverStoredWritesNothing() {
        let settings = AppSettings(defaults: defaults)
        var notifications = 0
        settings.onChange = { notifications += 1 }

        settings.setCardSize(nil, for: note)

        XCTAssertEqual(notifications, 0)
        XCTAssertNil(defaults.dictionary(forKey: AppSettings.Key.cardWidths))
    }

    func testStoringASizeNotifiesObserversOnceWithTheStoredValue() {
        let settings = AppSettings(defaults: defaults)
        var seen: [CGSize] = []
        settings.onChange = { seen.append(settings.cardSize(for: self.note)) }

        settings.setCardSize(CGSize(width: 9_000, height: 100), for: note)

        XCTAssertEqual(seen, [CGSize(width: 600, height: 200)], "one notification, already clamped and stored")
    }

    // MARK: - Language

    func testLanguageDefaultsToFollowingTheSystem() {
        XCTAssertEqual(AppSettings(defaults: defaults).language, .system)
    }

    func testLanguagePersistsAcrossInstances() {
        let settings = AppSettings(defaults: defaults)
        settings.language = .english
        XCTAssertEqual(defaults.string(forKey: AppSettings.Key.language), "en")
        XCTAssertEqual(AppSettings(defaults: defaults).language, .english)

        settings.language = .korean
        XCTAssertEqual(AppSettings(defaults: defaults).language, .korean)
    }

    func testAnUnknownStoredLanguageFallsBackToTheSystem() {
        defaults.set("fr", forKey: AppSettings.Key.language)
        XCTAssertEqual(AppSettings(defaults: defaults).language, .system)
        defaults.set(42, forKey: AppSettings.Key.language)
        XCTAssertEqual(AppSettings(defaults: defaults).language, .system)
    }
}
