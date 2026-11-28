import Foundation
import Observation

/// The app's display language. Persisted as a raw string; `system` follows the
/// macOS language list.
public enum AppLanguage: String, CaseIterable, Codable, Sendable {
    case system
    case korean = "ko"
    case english = "en"

    /// Each choice is shown in its own language, so a user who switched to a
    /// language they cannot read can still find their way back.
    public var pickerTitle: String {
        switch self {
        case .system: return localized("settings.language.system")
        case .korean: return "한국어"
        case .english: return "English"
        }
    }
}

/// Resolves user-facing strings from `Localizable.xcstrings` in the chosen
/// language. Observable, so every SwiftUI body that looks a string up re-renders
/// when the language changes - the switch applies without a relaunch.
// ponytail: unchecked Sendable - written only from the main actor (settings),
// read from view bodies; add a lock if anything ever looks strings up off-main.
@Observable
public final class Localizer: @unchecked Sendable {
    public static let shared = Localizer()

    public var language: AppLanguage = .system {
        didSet { bundle = Self.bundle(for: language) }
    }

    private var bundle: Bundle = Localizer.bundle(for: .system)

    public func string(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: nil, table: nil)
    }

    /// The `.lproj` bundle for an explicit choice; `system` lets
    /// `Bundle.main` match the user's language list against the shipped
    /// localizations itself.
    static func bundle(for language: AppLanguage) -> Bundle {
        let main = Bundle(for: Localizer.self)
        guard language != .system,
              let path = main.path(forResource: language.rawValue, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return main }
        return bundle
    }
}

/// A user-facing string in the current app language.
public func localized(_ key: String) -> String {
    Localizer.shared.string(key)
}
