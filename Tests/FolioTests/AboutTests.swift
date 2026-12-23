import AppKit
import FolioCatalog
import FolioCore
import Testing

@testable import Folio

@Suite struct AboutTests {
    @Test func theCompiledCommitWinsOverTheBundle() {
        let commit = "0123456789abcdef0123456789abcdef01234567"
        #expect(AboutInfo.commit(built: commit, bundled: "fedcba987654") == "0123456789ab")
        #expect(AboutInfo.commit(built: "", bundled: "fedcba987654") == "fedcba987654")
    }

    @Test(arguments: [nil, ""]) func withoutACommitThereIsNone(_ bundled: String?) {
        #expect(AboutInfo.commit(built: "", bundled: bundled) == nil)
    }

    @Test func thisMacIsDescribedWithoutPersonalData() {
        let info = AboutInfo.current
        #expect(info.catalogSchema == Catalog.schemaVersion)
        #expect(info.catalogSchema.wholeMatch(of: /v\d+-[a-z-]+/) != nil)
        #expect(info.system.wholeMatch(of: /\d+(\.\d+)+ \(\w+\)/) != nil)
        for value in [info.system, info.mac] { #expect(!value.contains("?")) }
        for detail in info.details {
            #expect(!detail.value.contains("/"))
            #expect(!detail.value.contains(NSUserName()))
        }
    }
}

/// Here and not above: the test changes the language of the process.
extension WindowTests {
    @Test func aboutDetailsInBothLanguages() {
        let language = L10n.language
        defer { L10n.language = language }
        var info = AboutInfo(
            commit: "0123456789ab", isDebugBuild: false, system: "15.0 (24A335)", mac: "Apple M1 (Mac13,1)",
            architecture: "arm64", catalogSchema: "v16-color-labels")

        L10n.language = .german
        #expect(
            info.text == """
                Folio
                Version: \(AppInfo.version)
                Commit: 0123456789ab
                Build: Release
                macOS: 15.0 (24A335)
                Mac: Apple M1 (Mac13,1), arm64
                Katalogschema: v16-color-labels
                """)
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        info.copy(to: pasteboard)
        #expect(pasteboard.string(forType: .string) == info.text)
        info.isModified = true
        #expect(info.text.contains("\nCommit: 0123456789ab, danach geändert\n"))
        info.commit = nil
        #expect(info.text.contains("\nCommit: unbekannt\n"))

        L10n.language = .english
        info.isDebugBuild = true
        #expect(
            info.text == """
                Folio
                Version: \(AppInfo.version)
                Commit: unknown
                Build: Debug
                macOS: 15.0 (24A335)
                Mac: Apple M1 (Mac13,1), arm64
                Catalog schema: v16-color-labels
                """)
        info.commit = "0123456789ab"
        #expect(info.text.contains("\nCommit: 0123456789ab, modified since\n"))
    }
}
