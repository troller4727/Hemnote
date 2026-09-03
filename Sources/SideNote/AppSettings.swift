import Foundation
import Observation

/// Persisted user preferences with typed validation. Values written by hand or
/// left over from an older build are clamped back into range on read, and every
/// assignment is clamped before it reaches `UserDefaults`.
@MainActor
@Observable
public final class AppSettings {
    public enum Key {
        public static let side = "panelSide"
        public static let triggerWidth = "triggerWidth"
        public static let revealDelay = "revealDelayMilliseconds"
        public static let hideDelay = "hideDelayMilliseconds"
        public static let panelWidth = "panelWidth"
        public static let cardHeight = "cardHeight"
        public static let railPosition = "railPosition"
        public static let tabPositions = "tabPositions"
        public static let launchAtLogin = "launchAtLogin"
    }

    public static let defaultSide: PanelSide = .right
    public static let triggerWidthRange: ClosedRange<Double> = 2...16
    public static let defaultTriggerWidth: Double = 6
    public static let revealDelayRange: ClosedRange<Double> = 0...1000
    public static let defaultRevealDelay: Double = 120
    public static let hideDelayRange: ClosedRange<Double> = 0...2000
    public static let defaultHideDelay: Double = 400
    /// Width of the note card, not counting the tab column beside it.
    public static let panelWidthRange: ClosedRange<Double> = 280...600
    /// Compact by default: the card is a note, not a full-height editor.
    public static let defaultPanelWidth: Double = 285
    public static let cardHeightRange: ClosedRange<Double> = 200...700
    public static let defaultCardHeight: Double = 300
    /// Vertical placement of a tab, as a fraction of the free room left over
    /// inside the usable screen area: `0` is the top, `1` the bottom. Normalized
    /// rather than a point offset, so a placement means the same thing on a
    /// different display or after the note count changes.
    public static let positionRange: ClosedRange<Double> = 0...1
    public static let defaultRailPosition: Double = PanelGeometry.defaultRailPosition

    @ObservationIgnored private let defaults: UserDefaults

    /// Called after any change so the coordinator can re-place a visible panel.
    @ObservationIgnored public var onChange: (() -> Void)?

    // Storage is tracked by @Observable; the public accessors below clamp.
    private var sideStorage: PanelSide
    private var triggerWidthStorage: Double
    private var revealDelayStorage: Double
    private var hideDelayStorage: Double
    private var panelWidthStorage: Double
    private var cardHeightStorage: Double
    private var railPositionStorage: Double
    /// Note UUID string to normalized vertical placement. Absent entries mean
    /// "never dragged", which resolves to the deterministic default layout.
    private var tabPositionsStorage: [String: Double]
    private var launchAtLoginStorage: Bool

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        sideStorage = Self.readSide(defaults)
        triggerWidthStorage = Self.read(defaults, Key.triggerWidth, Self.defaultTriggerWidth, Self.triggerWidthRange)
        revealDelayStorage = Self.read(defaults, Key.revealDelay, Self.defaultRevealDelay, Self.revealDelayRange)
        hideDelayStorage = Self.read(defaults, Key.hideDelay, Self.defaultHideDelay, Self.hideDelayRange)
        panelWidthStorage = Self.read(defaults, Key.panelWidth, Self.defaultPanelWidth, Self.panelWidthRange)
        cardHeightStorage = Self.read(defaults, Key.cardHeight, Self.defaultCardHeight, Self.cardHeightRange)
        railPositionStorage = Self.read(defaults, Key.railPosition, Self.defaultRailPosition, Self.positionRange)
        tabPositionsStorage = Self.readTabPositions(defaults)
        launchAtLoginStorage = defaults.bool(forKey: Key.launchAtLogin)
    }

    public var side: PanelSide {
        get { sideStorage }
        set {
            sideStorage = newValue
            write(Key.side, newValue.rawValue)
        }
    }

    public var triggerWidth: Double {
        get { triggerWidthStorage }
        set {
            persist(newValue, Key.triggerWidth, Self.triggerWidthRange) { triggerWidthStorage = $0 }
        }
    }

    public var revealDelayMilliseconds: Double {
        get { revealDelayStorage }
        set {
            persist(newValue, Key.revealDelay, Self.revealDelayRange) { revealDelayStorage = $0 }
        }
    }

    public var hideDelayMilliseconds: Double {
        get { hideDelayStorage }
        set {
            persist(newValue, Key.hideDelay, Self.hideDelayRange) { hideDelayStorage = $0 }
        }
    }

    public var panelWidth: Double {
        get { panelWidthStorage }
        set {
            persist(newValue, Key.panelWidth, Self.panelWidthRange) { panelWidthStorage = $0 }
        }
    }

    /// Height of the note card. Absent from an older defaults domain, which
    /// simply reads back as `defaultCardHeight`; nothing is migrated.
    public var cardHeight: Double {
        get { cardHeightStorage }
        set {
            persist(newValue, Key.cardHeight, Self.cardHeightRange) { cardHeightStorage = $0 }
        }
    }

    /// Where the user dragged the whole rail, before tabs carried their own
    /// placements. Kept, and still honoured, as the anchor for notes that have
    /// no individual position yet; nothing writes it any more. Absent from an
    /// older defaults domain, which reads back as `defaultRailPosition` - the
    /// top, exactly where the rail used to be nailed.
    public var railPosition: Double {
        get { railPositionStorage }
        set {
            persist(newValue, Key.railPosition, Self.positionRange) { railPositionStorage = $0 }
        }
    }

    /// Stored placement of one note's tab, or `nil` when that note has never
    /// been dragged and should fall back to the default layout.
    public func tabPosition(for id: UUID) -> Double? {
        tabPositionsStorage[id.uuidString]
    }

    /// Records where a tab was dropped, or forgets a deleted note's placement so
    /// the dictionary does not outlive its notes. Passing `nil` for a note that
    /// was never dragged writes nothing.
    public func setTabPosition(_ position: Double?, for id: UUID) {
        var updated = tabPositionsStorage
        if let position {
            updated[id.uuidString] = Self.clamp(position, Self.positionRange)
        } else if updated.removeValue(forKey: id.uuidString) == nil {
            return
        }
        tabPositionsStorage = updated
        write(Key.tabPositions, updated)
    }

    public var launchAtLogin: Bool {
        get { launchAtLoginStorage }
        set {
            launchAtLoginStorage = newValue
            write(Key.launchAtLogin, newValue)
        }
    }

    public var revealDelay: TimeInterval { revealDelayMilliseconds / 1000 }
    public var hideDelay: TimeInterval { hideDelayMilliseconds / 1000 }

    /// Clamp, assign, persist, then notify — in that order, so an `onChange`
    /// observer that reads back the setting sees the new clamped value.
    private func persist(
        _ value: Double,
        _ key: String,
        _ range: ClosedRange<Double>,
        into assign: (Double) -> Void
    ) {
        let clamped = Self.clamp(value, range)
        assign(clamped)
        write(key, clamped)
    }

    private func write(_ key: String, _ value: Any) {
        defaults.set(value, forKey: key)
        onChange?()
    }

    private static func clamp(_ value: Double, _ range: ClosedRange<Double>) -> Double {
        value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : range.lowerBound
    }

    private static func readSide(_ defaults: UserDefaults) -> PanelSide {
        guard let raw = defaults.string(forKey: Key.side), let side = PanelSide(rawValue: raw) else {
            return defaultSide
        }
        return side
    }

    /// Entries are validated one by one: a hand-edited domain must not be able
    /// to strand a tab off screen, and one bad entry must not discard the rest.
    private static func readTabPositions(_ defaults: UserDefaults) -> [String: Double] {
        guard let raw = defaults.dictionary(forKey: Key.tabPositions) else { return [:] }
        return raw.reduce(into: [:]) { result, entry in
            guard UUID(uuidString: entry.key) != nil,
                  let number = entry.value as? NSNumber,
                  number.doubleValue.isFinite else { return }
            result[entry.key] = clamp(number.doubleValue, positionRange)
        }
    }

    private static func read(
        _ defaults: UserDefaults,
        _ key: String,
        _ fallback: Double,
        _ range: ClosedRange<Double>
    ) -> Double {
        guard let number = defaults.object(forKey: key) as? NSNumber,
              number.doubleValue.isFinite else { return fallback }
        return clamp(number.doubleValue, range)
    }
}
