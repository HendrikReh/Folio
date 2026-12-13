import Testing

@testable import FolioCore

// Serialized because the tests change the process-wide language.
@Suite(.serialized)
struct LocalizationTests {
    @Test func textFollowsTheLanguage() {
        let previous = L10n.language
        defer { L10n.language = previous }

        L10n.language = .german
        #expect(L10n.text("Ordner", en: "Folders") == "Ordner")
        #expect(L10n.locale.identifier == "de_DE")

        L10n.language = .english
        #expect(L10n.text("Ordner", en: "Folders") == "Folders")
        #expect(L10n.locale.identifier == "en_US")
    }

    @Test func systemLanguageIsTheFirstOneFolioSpeaks() {
        #expect(AppLanguage.system(preferredLanguages: ["de-DE", "en-US"]) == .german)
        #expect(AppLanguage.system(preferredLanguages: ["en-US", "de-DE"]) == .english)
        #expect(AppLanguage.system(preferredLanguages: ["fr-FR", "de-CH", "en"]) == .german)
        #expect(AppLanguage.system(preferredLanguages: ["fr-FR", "ja-JP"]) == .english)
        #expect(AppLanguage.system(preferredLanguages: []) == .english)
    }

    @Test func languageIdentifiersAreParsed() {
        #expect(AppLanguage.language(forIdentifier: "de") == .german)
        #expect(AppLanguage.language(forIdentifier: "DE_de") == .german)
        #expect(AppLanguage.language(forIdentifier: "en-GB") == .english)
        #expect(AppLanguage.language(forIdentifier: "") == nil)
        #expect(AppLanguage.language(forIdentifier: "deutsch") == nil)
    }

    @Test func languagesShowTheirOwnNames() {
        #expect(AppLanguage.allCases.map(\.displayName) == ["Deutsch", "English"])
    }
}
