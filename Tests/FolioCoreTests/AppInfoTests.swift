import Foundation
import Testing

@testable import FolioCore

/// The version is written down in several places; a release must change all of them.
struct AppInfoTests {
    private func text(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appending(path: path), encoding: .utf8)
    }

    @Test func theVersionIsTheNewestReleaseInTheChangelog() throws {
        let newest = try text("CHANGELOG.md").firstMatch(of: /(?m)^## \[(\d+\.\d+\.\d+)\]/)
        #expect(newest.map { String($0.1) } == AppInfo.version)
    }

    @Test(arguments: [
        "README.md", "docs/README.md", "docs/Handbuch.md", "docs/Testhandbuch.md", "docs/Entwicklerhandbuch.md",
        "docs/Manual.md", "docs/TestManual.md", "docs/DeveloperGuide.md",
    ])
    func theDocumentsNameTheVersion(_ path: String) throws {
        #expect(try text(path).lowercased().contains("version \(AppInfo.version)"))
    }

    @Test func theBadgeShowsTheVersion() throws {
        #expect(try text("README.md").contains("badge/Version-\(AppInfo.version)-"))
    }
}
