import Foundation
import Synchronization

/// The languages Folio speaks.
public enum AppLanguage: String, CaseIterable, Sendable, Identifiable {
    case german = "de"
    case english = "en"

    public var id: String { rawValue }

    /// The language's own name, as the language picker shows it.
    public var displayName: String {
        switch self {
        case .german: "Deutsch"
        case .english: "English"
        }
    }

    /// The locale for month names and numbers in this language.
    public var locale: Locale {
        switch self {
        case .german: Locale(identifier: "de_DE")
        case .english: Locale(identifier: "en_US")
        }
    }

    /// The language named by the `FOLIO_LANGUAGE` environment variable (`de` or `en`).
    public static var fromEnvironment: AppLanguage? {
        language(forIdentifier: ProcessInfo.processInfo.environment["FOLIO_LANGUAGE"] ?? "")
    }

    /// The first of the user's preferred languages that Folio speaks, else English.
    public static var system: AppLanguage {
        system(preferredLanguages: Locale.preferredLanguages)
    }

    static func system(preferredLanguages: [String]) -> AppLanguage {
        preferredLanguages.lazy.compactMap(language(forIdentifier:)).first ?? .english
    }

    /// Accepts language identifiers such as `de`, `de-DE` or `en_US`.
    static func language(forIdentifier identifier: String) -> AppLanguage? {
        let code = identifier.lowercased().prefix { $0 != "-" && $0 != "_" }
        return AppLanguage(rawValue: String(code))
    }
}

/// Folio's user-facing texts carry both languages at the place where they are used:
/// `L10n.text("Ordner", en: "Folders")`. With two languages this is easier to keep
/// complete than string tables, and it works the same in the app, the importer and
/// folio-cli without a resource bundle.
public enum L10n {
    private static let current = Mutex(AppLanguage.fromEnvironment ?? AppLanguage.system)

    /// The language all texts are returned in. Starts as `FOLIO_LANGUAGE` if set, else
    /// the system language. The app sets it from its settings.
    public static var language: AppLanguage {
        get { current.withLock { $0 } }
        set { current.withLock { $0 = newValue } }
    }

    /// The locale that goes with the current language, for formatting dates and numbers.
    public static var locale: Locale { language.locale }

    public static func text(_ german: String, en english: String) -> String {
        switch language {
        case .german: german
        case .english: english
        }
    }

    /// Why a picture, a DNG or a sidecar was not written.
    public static func cannotWrite(_ url: URL) -> String {
        text("\(url.lastPathComponent) konnte nicht geschrieben werden.", en: "\(url.lastPathComponent) could not be written.")
    }
}
