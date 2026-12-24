import Foundation
import GRDB

/// A TIFF that Folio wrote for an image editor, see `ExternalDeveloper.Input.developed`.
///
/// The editor saves into this very file, an hour or a year later. So the catalog keeps
/// the photo marked for good, looks at the file again whenever it changed, and hands out
/// the file itself instead of a new copy: only it holds the editor's layers.
public struct EditedCopy: LocatedFile, Decodable, Sendable, Hashable, FetchableRecord {
    public var assetId: Int64
    public var volumeUUID: String
    public var folderPath: String
    public var fileName: String
    /// The file as the catalog read it last.
    public var size: Int64
    public var mtime: Date

    /// Every copy with where its file lies.
    public static func fetchAll(_ db: Database) throws -> [EditedCopy] {
        try EditedCopy.fetchAll(
            db,
            sql: """
                SELECT asset.id AS assetId, \(FileLocation.columns), file.size, file.mtime
                FROM editedCopy
                JOIN asset ON asset.id = editedCopy.assetId
                \(FileLocation.joins)
                ORDER BY asset.id
                """)
    }

    /// Those of the photos that are edited copies.
    public static func ids(_ db: Database, among assetIds: [Int64]) throws -> Set<Int64> {
        var found = Set<Int64>()
        try assetIds.forEachChunk { chunk in
            found.formUnion(
                try Int64.fetchAll(
                    db,
                    sql: "SELECT assetId FROM editedCopy WHERE assetId IN (\(databaseQuestionMarks(count: chunk.count)))",
                    arguments: StatementArguments(chunk)))
        }
        return found
    }

    /// Notes that `copy` was made from `source` for an image editor and stacks it on top.
    /// Rating, flag and keywords come along as for any result, see `PhotoStack.attach`. So
    /// do the color label and the capture time, which a file without one has from its last
    /// change: the copy takes the place of its source in the grid and in the timeline.
    public static func record(_ db: Database, copy: Int64, of source: Int64) throws {
        try db.execute(sql: "INSERT OR IGNORE INTO editedCopy (assetId) VALUES (?)", arguments: [copy])
        try PhotoStack.attach(db, result: copy, to: source)
        try db.execute(
            sql: """
                UPDATE asset SET (colorLabel, captureTime) =
                    (SELECT colorLabel, captureTime FROM asset WHERE id = :source)
                WHERE id = :copy
                """,
            arguments: ["source": source, "copy": copy])
    }
}

/// A folder with edited copies in it, for the folder watcher.
public struct EditedCopyFolder: Decodable, Sendable, Hashable, FetchableRecord {
    public var volumeUUID: String
    public var path: String

    public static func fetchAll(_ db: Database) throws -> [EditedCopyFolder] {
        try EditedCopyFolder.fetchAll(
            db,
            sql: """
                SELECT DISTINCT volume.uuid AS volumeUUID, folder.path
                FROM editedCopy
                JOIN asset ON asset.id = editedCopy.assetId
                \(FileLocation.joins)
                ORDER BY volume.uuid, folder.path
                """)
    }
}
