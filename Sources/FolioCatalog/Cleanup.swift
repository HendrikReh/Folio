import Foundation
import GRDB

/// The numbers behind the sidebar's clean-up entries.
public struct CleanupSummary: Decodable, Sendable, Equatable, FetchableRecord {
    /// Photos flagged as rejected.
    public var rejectedCount: Int
    /// Photos whose file content is in the catalog more than once.
    public var duplicateCount: Int
    /// Groups of such photos: each group is one content with all its copies.
    public var duplicateGroupCount: Int
    /// Copies beyond the one to keep in each group that are not rejected yet.
    public var surplusCount: Int

    public init(
        rejectedCount: Int = 0, duplicateCount: Int = 0, duplicateGroupCount: Int = 0, surplusCount: Int = 0
    ) {
        self.rejectedCount = rejectedCount
        self.duplicateCount = duplicateCount
        self.duplicateGroupCount = duplicateGroupCount
        self.surplusCount = surplusCount
    }

    public static func fetch(_ db: Database) throws -> CleanupSummary {
        try CleanupSummary.fetchOne(
            db,
            sql: """
                \(Duplicates.ranked)
                SELECT (SELECT COUNT(*) FROM asset WHERE flag = \(PhotoFlag.rejected.rawValue)) AS rejectedCount,
                       COUNT(*) AS duplicateCount,
                       COALESCE(SUM(position = 1), 0) AS duplicateGroupCount,
                       COALESCE(SUM(position > 1 AND flag <> \(PhotoFlag.rejected.rawValue)), 0) AS surplusCount
                FROM ranked
                """
        ) ?? CleanupSummary()
    }
}

/// Partial hashes identify candidates. Bulk rejection checks every byte and
/// verifies the group's membership and metadata again in the write transaction.
public enum Duplicates {
    /// The condition `PhotoFilter.duplicatesOnly` adds.
    static let condition = """
        file.partialHash IN (SELECT partialHash FROM file GROUP BY partialHash HAVING COUNT(*) > 1)
        """

    /// Every duplicate with its position in its group. Position 1 is the copy to keep:
    /// a picked one before an unflagged before a rejected one, then the best rated,
    /// then the one with the most keywords, then the one imported first.
    static let ranked = """
        WITH ranked AS (
            SELECT asset.id AS assetId, file.partialHash AS hash, asset.flag AS flag, asset.rating AS rating,
                   ROW_NUMBER() OVER (
                       PARTITION BY file.partialHash
                       ORDER BY asset.flag DESC, asset.rating DESC,
                                (SELECT COUNT(*) FROM assetKeyword WHERE assetKeyword.assetId = asset.id) DESC,
                                asset.id
                   ) AS position
            FROM file
            JOIN asset ON asset.fileId = file.id
            WHERE \(condition)
        )
        """

    /// Flags every copy but one of each group as rejected. Nothing of the user's work
    /// is lost with the copies: the one that stays gets their keywords, their places
    /// in manual collections and the best rating of the group. Returns how many
    /// photos were newly rejected.
    @discardableResult
    static func rejectSurplus(_ db: Database, verified: Set<String>) throws -> Int {
        let rows = try Row.fetchAll(
            db, sql: "\(ranked) SELECT assetId, hash, flag, rating, position FROM ranked ORDER BY hash, position")
        var keeper: Int64 = 0
        var bestRating = 0
        var rejected = 0

        for row in rows {
            guard verified.contains(row["hash"]) else { continue }
            let assetId: Int64 = row["assetId"]
            let rating: Int = row["rating"]
            if row["position"] == 1 {
                keeper = assetId
                bestRating = rating
                continue
            }
            try db.execute(
                sql: """
                    INSERT OR IGNORE INTO assetKeyword (assetId, keywordId)
                    SELECT ?, keywordId FROM assetKeyword WHERE assetId = ?
                    """,
                arguments: [keeper, assetId])
            try db.execute(
                sql: """
                    INSERT OR IGNORE INTO collectionAsset (collectionId, assetId, addedAt)
                    SELECT collectionId, ?, addedAt FROM collectionAsset WHERE assetId = ?
                    """,
                arguments: [keeper, assetId])
            if rating > bestRating {
                bestRating = rating
                try Asset.setRating(db, assetIds: [keeper], rating: rating)
            }
            if row["flag"] != PhotoFlag.rejected.rawValue {
                try Asset.setFlag(db, assetIds: [assetId], flag: .rejected)
                rejected += 1
            }
        }
        return rejected
    }
}

/// Where the original of a photo lives, for moving it to the Trash.
public struct PhotoLocation: Decodable, Sendable, Hashable, FetchableRecord {
    public var assetId: Int64
    public var uuid: String
    public var volumeUUID: String
    public var folderPath: String
    public var fileName: String

    /// Path of the original relative to its volume root.
    public var relativePath: String {
        folderPath.isEmpty ? fileName : folderPath + "/" + fileName
    }

    /// The locations of those of the given photos that are flagged as rejected. A photo
    /// whose rejection was taken back in the meantime is left out.
    public static func fetchRejected(_ db: Database, assetIds: [Int64]) throws -> [PhotoLocation] {
        var locations: [PhotoLocation] = []
        try Keyword.forEachChunk(of: assetIds) { chunk in
            locations += try PhotoLocation.fetchAll(
                db,
                sql: """
                    SELECT asset.id AS assetId, asset.uuid, volume.uuid AS volumeUUID,
                           folder.path AS folderPath, file.name AS fileName
                    FROM asset
                    JOIN file ON file.id = asset.fileId
                    JOIN folder ON folder.id = file.folderId
                    JOIN volume ON volume.id = folder.volumeId
                    WHERE asset.flag = \(PhotoFlag.rejected.rawValue)
                      AND asset.id IN (\(databaseQuestionMarks(count: chunk.count)))
                    ORDER BY folder.path, file.name
                    """,
                arguments: StatementArguments(chunk))
        }
        return locations
    }
}

extension Asset {
    /// Takes photos out of the catalog: the file row and with it the asset, its EXIF,
    /// its keywords, its places in collections and its row in the search index. The
    /// original on disk and the thumbnail are the caller's business.
    public static func remove(_ db: Database, assetIds: [Int64]) throws {
        try Keyword.forEachChunk(of: assetIds) { chunk in
            try db.execute(
                sql: """
                    DELETE FROM file WHERE id IN (
                        SELECT fileId FROM asset WHERE id IN (\(databaseQuestionMarks(count: chunk.count))))
                    """,
                arguments: StatementArguments(chunk))
        }
    }
}
