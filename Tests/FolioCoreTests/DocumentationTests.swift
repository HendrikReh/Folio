import Foundation
import Testing

/// The manuals exist in German and in English. These tests keep the two versions in
/// step and make sure every link in the documents leads somewhere.
struct DocumentationTests {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private static func text(_ path: String) throws -> String {
        try String(contentsOf: root.appending(path: path), encoding: .utf8)
    }

    /// The lines outside fenced code blocks.
    private static func prose(_ text: String) -> [Substring] {
        var inFence = false
        var lines: [Substring] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                inFence.toggle()
            } else if !inFence {
                lines.append(line)
            }
        }
        return lines
    }

    private static func headings(_ text: String) -> [(level: Int, title: String)] {
        prose(text).compactMap { line in
            guard let match = line.wholeMatch(of: /(#{1,6}) +(.+?) */) else { return nil }
            return (match.1.count, String(match.2))
        }
    }

    /// The anchors GitHub makes from the headings: lowercased, everything but letters,
    /// digits, spaces, hyphens and underscores dropped, spaces turned into hyphens, and
    /// a number appended to a repeated one.
    static func anchors(_ text: String) -> Set<String> {
        var seen: [String: Int] = [:]
        var anchors: Set<String> = []
        for heading in headings(text) {
            let base = heading.title.lowercased()
                .filter { $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" || $0 == "_" }
                .replacingOccurrences(of: " ", with: "-")
            let count = seen[base, default: 0]
            seen[base] = count + 1
            anchors.insert(count == 0 ? base : "\(base)-\(count)")
        }
        return anchors
    }

    /// The ids of the checks in the test manuals' tables, such as `IMP-1`.
    private static func checkIds(_ text: String) -> [String] {
        prose(text).compactMap { line in
            line.firstMatch(of: /^\| ([A-Z]{2,4}-\d+) \|/).map { String($0.1) }
        }
    }

    private static func count(_ text: String, linesStartingWith prefix: String) -> Int {
        text.split(separator: "\n").filter { $0.trimmingCharacters(in: .whitespaces).hasPrefix(prefix) }.count
    }

    @Test(arguments: [
        ("docs/Handbuch.md", "docs/Manual.md"),
        ("docs/Testhandbuch.md", "docs/TestManual.md"),
        ("docs/Entwicklerhandbuch.md", "docs/DeveloperGuide.md"),
    ])
    func bothLanguagesHaveTheSameStructure(german: String, english: String) throws {
        let de = try Self.text(german)
        let en = try Self.text(english)
        #expect(Self.headings(de).map(\.level) == Self.headings(en).map(\.level))
        #expect(Self.checkIds(de) == Self.checkIds(en))
        #expect(Self.count(de, linesStartingWith: "|") == Self.count(en, linesStartingWith: "|"))
        #expect(Self.count(de, linesStartingWith: "```") == Self.count(en, linesStartingWith: "```"))
        let germanName = german.split(separator: "/").last!
        let englishName = english.split(separator: "/").last!
        #expect(de.contains("](\(englishName))"), "the German version links to the English one")
        #expect(en.contains("](\(germanName))"), "the English version links to the German one")
    }

    /// Each automated claim links to a chapter and the test reporting that ID.
    /// The ordinary link check covers the chapter anchors and file paths.
    @Test(arguments: ["IMP-12", "VOR-4", "BAK-6", "EXP-20", "CLI-12", "BAK-7"])
    func manualGuaranteesHaveReportingTests(_ id: String) throws {
        for (plan, manual) in [("TestManual", "Manual"), ("Testhandbuch", "Handbuch")] {
            let text = try Self.text("docs/\(plan).md")
            #expect(Self.checkIds(text).filter { $0 == id }.count == 1, "\(plan) \(id)")
            let rows = Self.prose(text).filter { $0.hasPrefix("| [\(id)](\(manual).md#") }
            try #require(rows.count == 1, "\(plan) \(id)")
            let link = try #require(rows[0].firstMatch(of: /\]\(\.\.\/(Tests\/[^)]+)\) \|$/))
            let path = String(link.1)
            let source = try Self.text(path)
            let marker = path.hasSuffix(".swift") ? "@Test(\"\(id) · " : "print(\"\(id) · "
            #expect(source.contains(marker), "\(plan) \(id) → \(path)")
        }
    }

    @Test func everyLinkInTheDocumentsLeadsSomewhere() throws {
        let docs = try FileManager.default
            .contentsOfDirectory(atPath: Self.root.appending(path: "docs").path)
            .filter { $0.hasSuffix(".md") }
            .map { "docs/\($0)" }
        let files = ["README.md", "AGENTS.md", "CHANGELOG.md"] + docs.sorted()
        #expect(docs.count >= 7)

        var broken: [String] = []
        for file in files {
            let source = try Self.text(file)
            let folder = Self.root.appending(path: file).deletingLastPathComponent()
            let lines = Self.prose(source).map { $0.replacing(/`[^`]*`/, with: "") }
            var targets: [String] = []
            for line in lines {
                targets += line.matches(of: /\]\(([^)\s]+)\)/).map { String($0.1) }
                targets += line.matches(of: /(?:href|src)="([^"]+)"/).map { String($0.1) }
            }
            for target in targets where !target.contains("://") && !target.hasPrefix("mailto:") {
                let parts = target.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
                let path = String(parts[0])
                let fragment = parts.count > 1 ? (String(parts[1]).removingPercentEncoding ?? String(parts[1])) : ""
                let url = path.isEmpty ? Self.root.appending(path: file) : folder.appending(path: path)
                guard FileManager.default.fileExists(atPath: url.path) else {
                    broken.append("\(file): \(target) (no such file)")
                    continue
                }
                if !fragment.isEmpty, url.pathExtension == "md" {
                    let anchors = Self.anchors(try String(contentsOf: url, encoding: .utf8))
                    if !anchors.contains(fragment) { broken.append("\(file): \(target) (no such heading)") }
                }
            }
        }
        #expect(broken == [])
    }

    @Test func anchorsAreMadeLikeGitHubMakesThem() {
        let text = "## 5. Sichten: Lupe, Bewertung, Markierung\n## `AGENTS.md`\n## Status\n## Status\n"
        #expect(Self.anchors(text) == ["5-sichten-lupe-bewertung-markierung", "agentsmd", "status", "status-1"])
    }
}
