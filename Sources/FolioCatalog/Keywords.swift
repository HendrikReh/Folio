import Foundation
import GRDB

/// A keyword that photos can carry. Names are unique without regard to case, also
/// across the tree: a keyword has one place in it, under `parentId` or at the top.
public struct Keyword: Codable, Sendable, FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "keyword"

    public var id: Int64?
    /// The name as it was first written.
    public var name: String
    /// The name folded for comparison, see `fold`. Unique in the table.
    public var foldedName: String
    /// The keyword this one sits under, nil at the top. Never one below it, see
    /// `setParent`.
    public var parentId: Int64? = nil

    public mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

extension Keyword {
    /// Tidies a name as typed or read from a file: surrounding space removed, runs of
    /// whitespace reduced to one space, and composed characters. Files written on a Mac
    /// often hold "ö" as "o" plus a combining mark, which would not compare equal.
    public static func clean(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .precomposedStringWithCanonicalMapping
    }

    /// What two names are compared by. "Island" and "island" are the same keyword,
    /// "Müller" and "Muller" are not.
    public static func fold(_ cleanName: String) -> String {
        cleanName.lowercased()
    }

    /// Splits what the user typed into names. Commas, semicolons and line breaks separate.
    public static func split(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == "," || $0 == ";" || $0.isNewline })
            .map { clean(String($0)) }
            .filter { !$0.isEmpty }
    }

    /// Splits what the user typed into paths: "Places > Iceland, Animals" is Iceland
    /// under Places, and Animals.
    public static func splitPaths(_ text: String) -> [[String]] {
        split(text).map { path(String($0), separator: ">") }.filter { !$0.isEmpty }
    }

    /// The names of one path, from the top: Lightroom writes "Places|Iceland|Reykjavík".
    static func path(_ text: String, separator: Character) -> [String] {
        text.split(separator: separator).map { clean(String($0)) }.filter { !$0.isEmpty }
    }

    /// The paths a file's keywords stand for. `hierarchical` is Lightroom's
    /// `lr:hierarchicalSubject`, one path a value. A plain name that occurs on one of
    /// those paths is left out: programs that write paths write every name on them
    /// into the plain list too, the parents as well, so other programs find them.
    public static func paths(names: [String], hierarchical: [String]) -> [[String]] {
        var result: [[String]] = []
        var seen = Set<[String]>()
        func add(_ path: [String]) {
            if !path.isEmpty, seen.insert(path.map(fold)).inserted { result.append(path) }
        }
        let tree = hierarchical.map { path($0, separator: "|") }
        let onPaths = Set(tree.flatMap { $0 }.map(fold))
        tree.forEach(add)
        for name in names.map(clean) where !name.isEmpty && !onPaths.contains(fold(name)) {
            add([name])
        }
        return result
    }

    /// Returns the id of the keyword with this name, creating it if needed. Nil if the
    /// name is empty.
    @discardableResult
    public static func findOrCreate(_ db: Database, name: String) throws -> Int64? {
        let cleanName = clean(name)
        guard !cleanName.isEmpty else { return nil }
        let folded = fold(cleanName)
        if let id = try Int64.fetchOne(
            db, sql: "SELECT id FROM keyword WHERE foldedName = ?", arguments: [folded])
        {
            return id
        }
        var keyword = Keyword(name: cleanName, foldedName: folded)
        try keyword.insert(db)
        guard let id = keyword.id else { throw CatalogError.missingRowID("keyword") }
        return id
    }

    /// The id of the last keyword of `path`, creating what is missing. A keyword that
    /// is created, or that has no place in the tree yet, goes under the one before it
    /// on the path; one that sits somewhere already stays there. Nil for an empty path.
    @discardableResult
    public static func findOrCreate(_ db: Database, path: [String]) throws -> Int64? {
        var parent: Int64?
        for name in path {
            guard let id = try findOrCreate(db, name: name) else { continue }
            if let parent, id != parent,
                try Int64.fetchOne(db, sql: "SELECT parentId FROM keyword WHERE id = ?", arguments: [id]) == nil
            {
                try setParent(db, id: id, parentId: parent)
            }
            parent = id
        }
        return parent
    }

    /// The SQL for a keyword and every keyword below it, with the keyword's id as its one
    /// argument. UNION, not UNION ALL, so it would end even in a circle.
    static let subtreeSQL = """
        WITH RECURSIVE below(id) AS (
            SELECT ? UNION SELECT keyword.id FROM keyword JOIN below ON keyword.parentId = below.id)
        SELECT id FROM below
        """

    /// The keyword and every keyword below it.
    public static func subtree(_ db: Database, of id: Int64) throws -> [Int64] {
        try Int64.fetchAll(db, sql: subtreeSQL, arguments: [id])
    }

    /// Puts a keyword under another, or at the top with nil. Its photos keep it, and the
    /// keywords below it move along. Returns false and changes nothing if `parentId` is
    /// the keyword itself or one below it, which would close a circle.
    @discardableResult
    public static func setParent(_ db: Database, id: Int64, parentId: Int64?) throws -> Bool {
        if let parentId, try subtree(db, of: id).contains(parentId) { return false }
        try db.execute(sql: "UPDATE keyword SET parentId = ? WHERE id = ?", arguments: [parentId, id])
        try queueSidecars(db, below: id)
        return true
    }

    /// The names from the top of the tree down to the keyword.
    public static func path(_ db: Database, id: Int64) throws -> [String] {
        try String.fetchAll(
            db,
            sql: """
                WITH RECURSIVE up(id, name, parentId, depth) AS (
                    SELECT id, name, parentId, 0 FROM keyword WHERE id = ?
                    UNION ALL
                    SELECT keyword.id, keyword.name, keyword.parentId, up.depth + 1
                    FROM keyword JOIN up ON keyword.id = up.parentId WHERE up.depth < 64)
                SELECT name FROM up ORDER BY depth DESC
                """,
            arguments: [id])
    }

    /// A sidecar names the parents of a photo's keywords too, so it is out of date
    /// whenever a keyword above one of its keywords is renamed or moved.
    static func queueSidecars(_ db: Database, below id: Int64) throws {
        try db.execute(
            sql: """
                INSERT INTO sidecarPending (assetId)
                SELECT DISTINCT assetId FROM assetKeyword
                WHERE keywordId IN (\(subtreeSQL))
                AND NOT EXISTS (SELECT 1 FROM sidecarPending WHERE sidecarPending.assetId = assetKeyword.assetId)
                """,
            arguments: [id])
    }

    /// The names of the keywords one photo carries, in alphabetical order.
    public static func names(_ db: Database, assetId: Int64) throws -> [String] {
        try String.fetchAll(
            db,
            sql: """
                SELECT keyword.name FROM assetKeyword
                JOIN keyword ON keyword.id = assetKeyword.keywordId
                WHERE assetKeyword.assetId = ?
                ORDER BY keyword.foldedName
                """,
            arguments: [assetId])
    }

    /// What goes into a file about one photo's keywords, see `FileKeywords`.
    public static func forFile(_ db: Database, assetId: Int64) throws -> FileKeywords {
        let rows = try Row.fetchAll(
            db,
            sql: """
                WITH RECURSIVE up(own, name, parentId, depth) AS (
                    SELECT keyword.id, keyword.name, keyword.parentId, 0
                    FROM assetKeyword JOIN keyword ON keyword.id = assetKeyword.keywordId
                    WHERE assetKeyword.assetId = ?
                    UNION ALL
                    SELECT up.own, keyword.name, keyword.parentId, up.depth + 1
                    FROM keyword JOIN up ON keyword.id = up.parentId WHERE up.depth < 64)
                SELECT own, name FROM up ORDER BY own, depth DESC
                """,
            arguments: [assetId])
        var paths: [Int64: [String]] = [:]
        var order: [Int64] = []
        for row in rows {
            let own: Int64 = row["own"]
            if paths[own] == nil { order.append(own) }
            paths[own, default: []].append(row["name"])
        }
        return FileKeywords(paths: order.compactMap { paths[$0] })
    }

    /// Adds keywords to photos. Keywords a photo already has stay as they are.
    public static func assign(_ db: Database, names: [String], to assetIds: [Int64]) throws {
        try assign(db, paths: names.map { [$0] }, to: assetIds)
    }

    /// Adds the last keyword of every path to photos, creating what is missing, see
    /// `findOrCreate(_:path:)`. A keyword that another one of them sits below is left
    /// out: a file that lists the parents of its keywords along with them, as Lightroom
    /// and Folio write them, would otherwise give the photo the parents too.
    public static func assign(_ db: Database, paths: [[String]], to assetIds: [Int64]) throws {
        guard !assetIds.isEmpty else { return }
        var ids: [Int64] = []
        for path in paths {
            if let id = try findOrCreate(db, path: path), !ids.contains(id) { ids.append(id) }
        }
        var parents = Set<Int64>()
        if ids.count > 1 {
            for id in ids {
                let above = try Int64.fetchAll(
                    db,
                    sql: """
                        WITH RECURSIVE up(id, depth) AS (
                            SELECT parentId, 1 FROM keyword WHERE id = ?
                            UNION ALL
                            SELECT keyword.parentId, up.depth + 1 FROM keyword JOIN up ON keyword.id = up.id
                            WHERE up.depth < 64)
                        SELECT id FROM up WHERE id IS NOT NULL
                        """,
                    arguments: [id])
                parents.formUnion(above)
            }
        }
        for id in ids where !parents.contains(id) {
            try assign(db, keywordId: id, to: assetIds)
        }
    }

    public static func assign(_ db: Database, keywordId: Int64, to assetIds: [Int64]) throws {
        let statement = try db.cachedStatement(
            sql: "INSERT OR IGNORE INTO assetKeyword (assetId, keywordId) VALUES (?, ?)"
        )
        for assetId in assetIds {
            try statement.execute(arguments: [assetId, keywordId])
        }
    }

    /// Takes a keyword off photos. The keyword itself stays in the catalog.
    public static func remove(_ db: Database, keywordId: Int64, from assetIds: [Int64]) throws {
        try forEachChunk(of: assetIds) { chunk in
            try db.execute(
                sql: """
                    DELETE FROM assetKeyword
                    WHERE keywordId = ? AND assetId IN (\(databaseQuestionMarks(count: chunk.count)))
                    """,
                arguments: StatementArguments([keywordId] + chunk)
            )
        }
    }

    /// Renames a keyword on every photo that has it. If the new name is another keyword
    /// already, the two become one: its photos get that keyword, the keywords below it
    /// move under that one, and this one is deleted. Returns the id the photos carry
    /// afterwards.
    @discardableResult
    public static func rename(_ db: Database, id: Int64, name: String) throws -> Int64 {
        let cleanName = clean(name)
        guard !cleanName.isEmpty else { return id }
        let folded = fold(cleanName)
        let other = try Int64.fetchOne(
            db, sql: "SELECT id FROM keyword WHERE foldedName = ? AND id <> ?", arguments: [folded, id])
        guard let other else {
            try db.execute(
                sql: "UPDATE keyword SET name = ?, foldedName = ? WHERE id = ?",
                arguments: [cleanName, folded, id])
            try queueSidecars(db, below: id)
            return id
        }
        try db.execute(
            sql: """
                INSERT OR IGNORE INTO assetKeyword (assetId, keywordId)
                SELECT assetId, ? FROM assetKeyword WHERE keywordId = ?
                """,
            arguments: [other, id])
        // The one that stays may sit below this one; it takes this one's place first,
        // so that the keywords moving under it do not close a circle.
        if try subtree(db, of: id).contains(other) {
            try db.execute(
                sql: "UPDATE keyword SET parentId = (SELECT parentId FROM keyword WHERE id = ?) WHERE id = ?",
                arguments: [id, other])
        }
        try db.execute(sql: "UPDATE keyword SET parentId = ? WHERE parentId = ?", arguments: [other, id])
        try queueSidecars(db, below: other)
        try Keyword.deleteOne(db, key: id)
        return other
    }

    /// Deletes the keyword and takes it off every photo. The keywords below it move up
    /// into its place.
    public static func delete(_ db: Database, id: Int64) throws {
        let children = try Int64.fetchAll(db, sql: "SELECT id FROM keyword WHERE parentId = ?", arguments: [id])
        try db.execute(
            sql: "UPDATE keyword SET parentId = (SELECT parentId FROM keyword WHERE id = ?) WHERE parentId = ?",
            arguments: [id, id])
        for child in children { try queueSidecars(db, below: child) }
        try Keyword.deleteOne(db, key: id)
    }

    /// In chunks, to stay below SQLite's limit on bound values in one statement.
    static func forEachChunk(of ids: [Int64], _ body: ([Int64]) throws -> Void) rethrows {
        var remaining = ids[...]
        while !remaining.isEmpty {
            let chunk = Array(remaining.prefix(5_000))
            remaining = remaining.dropFirst(chunk.count)
            try body(chunk)
        }
    }
}

/// A keyword with the number of photos that carry it, counted in some set of photos:
/// the whole catalog, a scope or a selection.
public struct KeywordSummary: Decodable, Sendable, Hashable, Identifiable, FetchableRecord {
    public var id: Int64
    public var name: String
    /// The keyword it sits under, nil at the top.
    public var parentId: Int64?
    /// The photos that carry this keyword itself.
    public var photoCount: Int
    /// The photos that carry it or one below it: what choosing it shows. Counted by
    /// `fetchSummaries` only; the other fetches give `photoCount` here.
    public var shownCount: Int

    public init(id: Int64, name: String, parentId: Int64? = nil, photoCount: Int, shownCount: Int? = nil) {
        self.id = id
        self.name = name
        self.parentId = parentId
        self.photoCount = photoCount
        self.shownCount = shownCount ?? photoCount
    }

    /// Every keyword of the catalog, also those no photo carries any more.
    public static func fetchSummaries(_ db: Database) throws -> [KeywordSummary] {
        sorted(
            try KeywordSummary.fetchAll(
                db,
                sql: """
                    WITH RECURSIVE below(top, id) AS (
                        SELECT id, id FROM keyword
                        UNION SELECT below.top, keyword.id FROM keyword JOIN below ON keyword.parentId = below.id)
                    SELECT keyword.id, keyword.name, keyword.parentId,
                        (SELECT COUNT(*) FROM assetKeyword WHERE assetKeyword.keywordId = keyword.id) AS photoCount,
                        (SELECT COUNT(DISTINCT assetKeyword.assetId) FROM below
                         JOIN assetKeyword ON assetKeyword.keywordId = below.id
                         WHERE below.top = keyword.id) AS shownCount
                    FROM keyword
                    """
            )
        )
    }

    /// The keywords that occur among the photos a filter matches.
    public static func fetch(_ db: Database, matching filter: PhotoFilter) throws -> [KeywordSummary] {
        let condition = filter.whereClause()
        return sorted(
            try KeywordSummary.fetchAll(
                db,
                sql: """
                    SELECT keyword.id, keyword.name, keyword.parentId, COUNT(*) AS photoCount, COUNT(*) AS shownCount
                    FROM assetKeyword
                    JOIN keyword ON keyword.id = assetKeyword.keywordId
                    WHERE assetKeyword.assetId IN (SELECT asset.id \(PhotoFilter.source) \(condition.sql))
                    GROUP BY keyword.id
                    """,
                arguments: condition.arguments
            )
        )
    }

    /// The keywords on the given photos. `photoCount` says how many of them carry each,
    /// so a keyword that only some have can be told apart.
    public static func fetch(_ db: Database, assetIds: [Int64]) throws -> [KeywordSummary] {
        var byId: [Int64: KeywordSummary] = [:]
        try Keyword.forEachChunk(of: assetIds) { chunk in
            let part = try KeywordSummary.fetchAll(
                db,
                sql: """
                    SELECT keyword.id, keyword.name, keyword.parentId, COUNT(*) AS photoCount, COUNT(*) AS shownCount
                    FROM assetKeyword
                    JOIN keyword ON keyword.id = assetKeyword.keywordId
                    WHERE assetKeyword.assetId IN (\(databaseQuestionMarks(count: chunk.count)))
                    GROUP BY keyword.id
                    """,
                arguments: StatementArguments(chunk)
            )
            for summary in part {
                var total = byId[summary.id]
                    ?? KeywordSummary(id: summary.id, name: summary.name, parentId: summary.parentId, photoCount: 0)
                total.photoCount += summary.photoCount
                total.shownCount = total.photoCount
                byId[summary.id] = total
            }
        }
        return sorted(Array(byId.values))
    }

    /// By name, the way Finder sorts.
    private static func sorted(_ summaries: [KeywordSummary]) -> [KeywordSummary] {
        summaries.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

/// A photo's keywords as a file states them: every keyword with the keywords it sits
/// under, from the top. Other programs know keywords as a plain list (IPTC, XMP's
/// `dc:subject`), which gets the parents too so that a search for "Animals" finds the
/// eagle, and Lightroom's paths (`lr:hierarchicalSubject`, "Animals|Birds|Eagle").
public struct FileKeywords: Sendable, Equatable {
    /// One path for every keyword the photo carries, the keyword last.
    public var paths: [[String]]

    public init(paths: [[String]] = []) {
        self.paths = paths
    }

    public var isEmpty: Bool { paths.isEmpty }

    /// Every name on the paths once, in alphabetical order.
    public var names: [String] {
        var seen = Set<String>()
        return paths.flatMap { $0 }
            .filter { seen.insert(Keyword.fold($0)).inserted }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// The paths as Lightroom writes them.
    public var hierarchical: [String] {
        paths.map { $0.joined(separator: "|") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

/// The keywords as a tree, to show and to choose from.
public struct KeywordTree: Sendable {
    public let summaries: [KeywordSummary]
    private let byId: [Int64: KeywordSummary]
    private let childrenById: [Int64?: [KeywordSummary]]

    /// `summaries` sorted by name, as `KeywordSummary` fetches them. A keyword whose
    /// parent is not among them stands at the top.
    public init(_ summaries: [KeywordSummary]) {
        self.summaries = summaries
        byId = Dictionary(summaries.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let known = Set(summaries.map(\.id))
        childrenById = Dictionary(
            grouping: summaries, by: { summary in summary.parentId.flatMap { known.contains($0) ? $0 : nil } })
    }

    public func children(of id: Int64?) -> [KeywordSummary] {
        childrenById[id] ?? []
    }

    /// The names from the top down to the keyword.
    public func path(of id: Int64) -> [String] {
        var names: [String] = []
        var next: Int64? = id
        while let current = next, let summary = byId[current], names.count < 64 {
            names.insert(summary.name, at: 0)
            next = summary.parentId
        }
        return names
    }

    /// "Animals › Birds › Eagle".
    public func pathText(of id: Int64) -> String {
        path(of: id).joined(separator: " › ")
    }

    /// The keyword and every keyword below it.
    public func subtree(of id: Int64) -> Set<Int64> {
        var result: Set<Int64> = [id]
        var queue = [id]
        while let next = queue.popLast() {
            for child in children(of: next) where result.insert(child.id).inserted {
                queue.append(child.id)
            }
        }
        return result
    }

    /// Every keyword in the order of the tree, each with its depth.
    public func flattened() -> [(summary: KeywordSummary, depth: Int)] {
        var result: [(KeywordSummary, Int)] = []
        func walk(_ id: Int64?, _ depth: Int) {
            for child in children(of: id) where depth < 64 {
                result.append((child, depth))
                walk(child.id, depth + 1)
            }
        }
        walk(nil, 0)
        return result
    }
}
