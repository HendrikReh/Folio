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
    public var flag: PhotoFlag
    public var fileName: String

    /// Fetches the grid for everything the filter matches. The default filter matches
    /// the whole catalog.
    public static func fetchGrid(_ db: Database, filter: PhotoFilter = PhotoFilter()) throws -> [GridPhoto] {
        let condition = filter.whereClause()
        return try GridPhoto.fetchAll(
            db,
            sql: """
                SELECT asset.id, asset.uuid, asset.captureTime, asset.rating, asset.flag,
                       file.name AS fileName
                \(PhotoFilter.source)
                \(condition.sql)
                ORDER BY asset.captureTime, file.name
                """,
            arguments: condition.arguments
        )
    }
}

/// Everything the loupe needs about one photo: where the original lives and how it was shot.
public struct PhotoDetail: Decodable, Sendable, Hashable, Identifiable, FetchableRecord {
    public var id: Int64
    public var uuid: String
    public var fileName: String
    public var folderPath: String
    public var volumeUUID: String
    public var volumeName: String
    public var width: Int?
    public var height: Int?
    public var orientation: Int
    public var captureTime: Date?
    public var cameraModel: String?
    public var lens: String?
    public var iso: Int?
    public var exposureTime: Double?
    public var fNumber: Double?
    public var focalLength: Double?
    /// The keywords in one string, see `keywords`.
    var keywordList: String?

    /// The photo's keywords, sorted by name.
    public var keywords: [String] {
        keywordList?.split(separator: Self.keywordSeparator).map(String.init) ?? []
    }

    /// The unit separator, which no keyword contains.
    private static let keywordSeparator: Character = "\u{1F}"

    /// Path of the original relative to its volume root.
    public var relativePath: String {
        folderPath.isEmpty ? fileName : folderPath + "/" + fileName
    }

    /// Pixel size as displayed. EXIF orientations 5 to 8 turn the image by 90°, so
    /// width and height swap.
    public var displaySize: (width: Int, height: Int)? {
        guard let width, let height, width > 0, height > 0 else { return nil }
        return (5...8).contains(orientation) ? (height, width) : (width, height)
    }

    public static func fetch(_ db: Database, assetId: Int64) throws -> PhotoDetail? {
        try PhotoDetail.fetchOne(
            db,
            sql: """
                SELECT asset.id, asset.uuid, file.name AS fileName, folder.path AS folderPath,
                       volume.uuid AS volumeUUID, volume.name AS volumeName,
                       asset.width, asset.height, asset.orientation, asset.captureTime,
                       exif.cameraModel, exif.lens, exif.iso, exif.exposureTime,
                       exif.fNumber, exif.focalLength,
                       (SELECT GROUP_CONCAT(name, char(31)) FROM (
                            SELECT keyword.name FROM assetKeyword
                            JOIN keyword ON keyword.id = assetKeyword.keywordId
                            WHERE assetKeyword.assetId = asset.id
                            ORDER BY keyword.foldedName)) AS keywordList
                \(PhotoFilter.source)
                JOIN volume ON volume.id = folder.volumeId
                WHERE asset.id = ?
                """,
            arguments: [assetId]
        )
    }
}

extension Asset {
    /// Sets the star rating of the given photos. Values outside 0...5 are clamped.
    public static func setRating(_ db: Database, assetIds: [Int64], rating: Int) throws {
        try update(db, assetIds: assetIds, Column("rating").set(to: min(max(rating, 0), 5)))
    }

    /// Sets the pick or reject flag of the given photos.
    public static func setFlag(_ db: Database, assetIds: [Int64], flag: PhotoFlag) throws {
        try update(db, assetIds: assetIds, Column("flag").set(to: flag.rawValue))
    }

    /// Updates in chunks, so a selection of the whole catalog stays below SQLite's
    /// limit on the number of bound values in one statement.
    private static func update(
        _ db: Database, assetIds: [Int64], _ assignment: ColumnAssignment
    ) throws {
        var remaining = assetIds[...]
        while !remaining.isEmpty {
            let chunk = Array(remaining.prefix(5_000))
            remaining = remaining.dropFirst(chunk.count)
            try Asset.filter(keys: chunk).updateAll(db, assignment)
        }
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
