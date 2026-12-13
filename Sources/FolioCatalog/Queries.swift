import Foundation
import GRDB

/// One row in the folder sidebar.
public struct FolderSummary: Decodable, Sendable, Hashable, Identifiable, FetchableRecord {
    public var id: Int64
    public var path: String
    public var volumeName: String
    public var assetCount: Int

    public var displayName: String {
        path.isEmpty ? volumeName : (path as NSString).lastPathComponent
    }

    public static func fetchSummaries(_ db: Database) throws -> [FolderSummary] {
        try FolderSummary.fetchAll(
            db,
            sql: """
                SELECT folder.id, folder.path, volume.name AS volumeName,
                       COUNT(asset.id) AS assetCount
                FROM folder
                JOIN volume ON volume.id = folder.volumeId
                LEFT JOIN file ON file.folderId = folder.id
                LEFT JOIN asset ON asset.fileId = file.id
                GROUP BY folder.id
                ORDER BY volume.name, folder.path
                """
        )
    }
}

/// One cell in the thumbnail grid.
public struct GridPhoto: Decodable, Sendable, Hashable, Identifiable, FetchableRecord {
    public var id: Int64
    public var uuid: String
    public var captureTime: Date?
    public var rating: Int
    public var fileName: String

    /// Fetches the grid for one folder, or the whole catalog if `folderId` is nil.
    public static func fetchGrid(_ db: Database, folderId: Int64?) throws -> [GridPhoto] {
        var sql = """
            SELECT asset.id, asset.uuid, asset.captureTime, asset.rating,
                   file.name AS fileName
            FROM asset
            JOIN file ON file.id = asset.fileId
            """
        var arguments = StatementArguments()
        if let folderId {
            sql += " WHERE file.folderId = ?"
            arguments += [folderId]
        }
        sql += " ORDER BY asset.captureTime, file.name"
        return try GridPhoto.fetchAll(db, sql: sql, arguments: arguments)
    }
}

/// A file already in the catalog, used to skip unchanged files on re-import.
public struct KnownFile: Decodable, Sendable, FetchableRecord {
    public var fileId: Int64
    public var assetId: Int64
    public var assetUUID: String
    public var name: String
    public var size: Int64
    public var mtime: Date

    public static func fetchKnown(_ db: Database, folderId: Int64) throws -> [KnownFile] {
        try KnownFile.fetchAll(
            db,
            sql: """
                SELECT file.id AS fileId, asset.id AS assetId, asset.uuid AS assetUUID,
                       file.name, file.size, file.mtime
                FROM file
                JOIN asset ON asset.fileId = file.id
                WHERE file.folderId = ?
                """,
            arguments: [folderId]
        )
    }
}

/// Catalog-wide numbers for the command line tool.
public struct CatalogStats: Sendable {
    public var volumes: Int
    public var folders: Int
    public var assets: Int
    public var cameras: [(model: String, count: Int)]

    public static func fetch(_ db: Database) throws -> CatalogStats {
        let cameraRows = try Row.fetchAll(
            db,
            sql: """
                SELECT COALESCE(cameraModel, 'unbekannt') AS model, COUNT(*) AS count
                FROM exif GROUP BY model ORDER BY count DESC
                """
        )
        return CatalogStats(
            volumes: try Volume.fetchCount(db),
            folders: try Folder.fetchCount(db),
            assets: try Asset.fetchCount(db),
            cameras: cameraRows.map { row -> (model: String, count: Int) in
                let model: String = row["model"]
                let count: Int = row["count"]
                return (model: model, count: count)
            }
        )
    }
}
