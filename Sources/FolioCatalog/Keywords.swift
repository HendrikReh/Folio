import Foundation
import GRDB

/// A keyword that photos can carry. Names are unique without regard to case.
public struct Keyword: Codable, Sendable, FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "keyword"

    public var id: Int64?
    /// The name as it was first written.
    public var name: String
    /// The name folded for comparison, see `fold`. Unique in the table.
    public var foldedName: String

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
    static func fold(_ cleanName: String) -> String {
        cleanName.lowercased()
    }

    /// Splits what the user typed into names. Commas, semicolons and line breaks separate.
    public static func split(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == "," || $0 == ";" || $0.isNewline })
            .map { clean(String($0)) }
            .filter { !$0.isEmpty }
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

    /// Adds keywords to photos. Keywords a photo already has stay as they are.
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

    public static func assign(_ db: Database, names: [String], to assetIds: [Int64]) throws {
        guard !assetIds.isEmpty else { return }
        for name in names {
            guard let id = try findOrCreate(db, name: name) else { continue }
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
    /// already, the two become one: its photos get that keyword and this one is deleted.
    /// Returns the id the photos carry afterwards.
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
            return id
        }
        try db.execute(
            sql: """
                INSERT OR IGNORE INTO assetKeyword (assetId, keywordId)
                SELECT assetId, ? FROM assetKeyword WHERE keywordId = ?
                """,
            arguments: [other, id])
        try delete(db, id: id)
        return other
    }

    /// Deletes the keyword and takes it off every photo.
    public static func delete(_ db: Database, id: Int64) throws {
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
    public var photoCount: Int

    public init(id: Int64, name: String, photoCount: Int) {
        self.id = id
        self.name = name
        self.photoCount = photoCount
    }

    /// Every keyword of the catalog, also those no photo carries any more.
    public static func fetchSummaries(_ db: Database) throws -> [KeywordSummary] {
        sorted(
            try KeywordSummary.fetchAll(
                db,
                sql: """
                    SELECT keyword.id, keyword.name, COUNT(assetKeyword.assetId) AS photoCount
                    FROM keyword
                    LEFT JOIN assetKeyword ON assetKeyword.keywordId = keyword.id
                    GROUP BY keyword.id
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
                    SELECT keyword.id, keyword.name, COUNT(*) AS photoCount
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
                    SELECT keyword.id, keyword.name, COUNT(*) AS photoCount
                    FROM assetKeyword
                    JOIN keyword ON keyword.id = assetKeyword.keywordId
                    WHERE assetKeyword.assetId IN (\(databaseQuestionMarks(count: chunk.count)))
                    GROUP BY keyword.id
                    """,
                arguments: StatementArguments(chunk)
            )
            for summary in part {
                byId[summary.id, default: KeywordSummary(id: summary.id, name: summary.name, photoCount: 0)]
                    .photoCount += summary.photoCount
            }
        }
        return sorted(Array(byId.values))
    }

    /// By name, the way Finder sorts.
    private static func sorted(_ summaries: [KeywordSummary]) -> [KeywordSummary] {
        summaries.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
