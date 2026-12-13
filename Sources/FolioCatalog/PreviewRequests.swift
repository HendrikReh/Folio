import FolioCore
import Foundation
import GRDB

/// A preview that is still to be made, and where the original for it lives.
///
/// The table `previewRequest` is a work list, not a record of what exists: the importer
/// puts the photos it read on it, the app the photos the user asked previews for, and
/// `PreviewGenerator` in FolioImport works it off. Because the list is in the catalog,
/// work that was interrupted goes on after the next start.
public struct PreviewRequest: Decodable, Sendable, Hashable, FetchableRecord {
    public var assetId: Int64
    public var uuid: String
    /// The largest preview asked for. `full` includes the standard preview.
    public var level: PreviewLevel
    public var volumeUUID: String
    public var folderPath: String
    public var fileName: String
    /// The develop settings of the photo as stored, if it has any.
    public var settingsJSON: String?

    /// The develop settings, nil if there are none or they change nothing.
    public var settings: DevelopSettings? {
        settingsJSON.flatMap { DevelopSettings(json: $0) }.flatMap { $0.isNeutral ? nil : $0 }
    }

    /// Path of the original relative to its volume root.
    public var relativePath: String {
        folderPath.isEmpty ? fileName : folderPath + "/" + fileName
    }

    /// Asks for previews of the given photos. A photo that is on the list already keeps
    /// the larger of the two levels.
    public static func add(_ db: Database, assetIds: [Int64], level: PreviewLevel) throws {
        guard level > .thumbnail else { return }
        try Keyword.forEachChunk(of: assetIds) { chunk in
            try db.execute(
                sql: """
                    INSERT INTO previewRequest (assetId, level)
                    SELECT id, ? FROM asset WHERE id IN (\(databaseQuestionMarks(count: chunk.count)))
                    ON CONFLICT(assetId) DO UPDATE SET level = MAX(level, excluded.level)
                    """,
                arguments: StatementArguments([Int64(level.rawValue)] + chunk))
        }
    }

    /// Asks for previews of every photo in the catalog.
    public static func addAll(_ db: Database, level: PreviewLevel) throws {
        guard level > .thumbnail else { return }
        try db.execute(
            sql: """
                INSERT INTO previewRequest (assetId, level)
                SELECT id, ? FROM asset WHERE true
                ON CONFLICT(assetId) DO UPDATE SET level = MAX(level, excluded.level)
                """,
            arguments: [level.rawValue])
    }

    /// The next requests in the order of their photos, starting behind `assetId`.
    public static func next(_ db: Database, after assetId: Int64, limit: Int) throws -> [PreviewRequest] {
        try PreviewRequest.fetchAll(
            db,
            sql: """
                \(selection), previewRequest.level
                \(source)
                JOIN previewRequest ON previewRequest.assetId = asset.id
                WHERE asset.id > ?
                ORDER BY asset.id
                LIMIT ?
                """,
            arguments: [assetId, limit])
    }

    /// The given photos as requests for `level`, without putting them on the list.
    public static func locate(_ db: Database, assetIds: [Int64], level: PreviewLevel) throws -> [PreviewRequest] {
        var requests: [PreviewRequest] = []
        try Keyword.forEachChunk(of: assetIds) { chunk in
            requests += try PreviewRequest.fetchAll(
                db,
                sql: """
                    \(selection), ? AS level
                    \(source)
                    WHERE asset.id IN (\(databaseQuestionMarks(count: chunk.count)))
                    """,
                arguments: StatementArguments([Int64(level.rawValue)] + chunk))
        }
        return requests
    }

    public static func count(_ db: Database) throws -> Int {
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM previewRequest") ?? 0
    }

    public static func remove(_ db: Database, assetIds: [Int64]) throws {
        try Keyword.forEachChunk(of: assetIds) { chunk in
            try db.execute(
                sql: "DELETE FROM previewRequest WHERE assetId IN (\(databaseQuestionMarks(count: chunk.count)))",
                arguments: StatementArguments(chunk))
        }
    }

    /// Empties the list and returns how many requests were on it.
    @discardableResult
    public static func removeAll(_ db: Database) throws -> Int {
        try db.execute(sql: "DELETE FROM previewRequest")
        return db.changesCount
    }

    private static let selection = """
        SELECT asset.id AS assetId, asset.uuid, volume.uuid AS volumeUUID,
               folder.path AS folderPath, file.name AS fileName,
               (SELECT edit.settingsJSON FROM edit WHERE edit.assetId = asset.id) AS settingsJSON
        """

    private static let source = """
        FROM asset
        JOIN file ON file.id = asset.fileId
        JOIN folder ON folder.id = file.folderId
        JOIN volume ON volume.id = folder.volumeId
        """
}
