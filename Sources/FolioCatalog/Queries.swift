import CoreGraphics
import FolioCore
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
    public var colorLabel: PhotoColor
    public var fileName: String
    /// The stack the photo is in, and how many photos that stack has. 0 without a stack.
    public var stackId: Int64?
    public var stackCount: Int
    /// True for the photo that stands for its stack: the cover, or in a collapsed grid
    /// whichever member is shown.
    public var isStackCover: Bool
    /// True if the photo is developed.
    public var isEdited = false
    /// Changes whenever the thumbnail was made again for other develop settings, so a
    /// thumbnail kept in memory is known to be old.
    public var renderStamp: String?

    /// Reads the columns by position, in the order of `columns`. Decoding by name took
    /// about half of the 225 ms the whole grid of 100,000 photos took (release build),
    /// and the app reads the grid again after every change.
    public init(row: Row) throws {
        id = row[0]
        uuid = row[1]
        captureTime = row[2]
        rating = row[3]
        flag = row[4]
        fileName = row[5]
        stackId = row[6]
        stackCount = row[7]
        isStackCover = row[8]
        isEdited = row[9]
        renderStamp = row[10]
        colorLabel = row[11]
    }

    private static let columns = """
        asset.id, asset.uuid, asset.captureTime, asset.rating, asset.flag, file.name AS fileName,
        asset.stackId,
        CASE WHEN asset.stackId IS NULL THEN 0 ELSE
            (SELECT COUNT(*) FROM asset AS member WHERE member.stackId = asset.stackId)
        END AS stackCount,
        COALESCE(asset.id = stack.coverAssetId, 0) AS isStackCover,
        COALESCE(NOT gridEdit.isNeutral, 0) AS isEdited,
        CAST(gridEdit.renderedAt AS TEXT) AS renderStamp,
        asset.colorLabel
        """

    /// One edit at most per asset. Read the badge and stamp together, and
    /// leave this join out of the ID-only query.
    private static let gridSource = """
        \(PhotoFilter.source)
        LEFT JOIN edit AS gridEdit ON gridEdit.assetId = asset.id
        """

    /// The photos `condition` leaves, sorted as the grid shows them with open stacks.
    /// The id comes last, so that photos with the same time and name keep one order
    /// whichever columns a query asks for.
    private static func inGridOrder(_ condition: String, from source: String = PhotoFilter.source) -> String {
        """
        \(source)
        LEFT JOIN stack ON stack.id = asset.stackId
        LEFT JOIN asset AS cover ON cover.id = stack.coverAssetId
        LEFT JOIN file AS coverFile ON coverFile.id = cover.fileId
        \(condition)
        ORDER BY COALESCE(cover.captureTime, asset.captureTime), COALESCE(coverFile.name, file.name),
                 asset.stackId, asset.id <> stack.coverAssetId, asset.captureTime, file.name, asset.id
        """
    }

    /// The ids of everything the filter matches, in the order of `fetchGrid` with open
    /// stacks, without reading the rest of the grid.
    public static func fetchIds(_ db: Database, filter: PhotoFilter = PhotoFilter()) throws -> [Int64] {
        let condition = filter.whereClause()
        return try Int64.fetchAll(
            db, sql: "SELECT asset.id \(inGridOrder(condition.sql))", arguments: condition.arguments)
    }

    /// Fetches the grid for everything the filter matches. The default filter matches
    /// the whole catalog.
    ///
    /// With `collapsingStacks` each stack shows one photo: its cover if the filter
    /// matches that, else the first member the filter does match. So a stack never
    /// hides a photo the filter is looking for. Otherwise the members of a stack stand
    /// together where its cover belongs, the cover first.
    public static func fetchGrid(
        _ db: Database, filter: PhotoFilter = PhotoFilter(), collapsingStacks: Bool = false
    ) throws -> [GridPhoto] {
        guard collapsingStacks else {
            let condition = filter.whereClause()
            return try GridPhoto.fetchAll(
                db,
                sql: """
                    SELECT \(columns)
                    \(inGridOrder(condition.sql, from: gridSource))
                    """,
                arguments: condition.arguments
            )
        }
        // Photos without a stack take the plain path; only stacked ones are ranked.
        let single = filter.whereClause(extra: ["asset.stackId IS NULL"])
        let stacked = filter.whereClause(extra: ["asset.stackId IS NOT NULL"])
        return try GridPhoto.fetchAll(
            db,
            sql: """
                SELECT \(columns)
                \(gridSource)
                LEFT JOIN stack ON stack.id = asset.stackId
                \(single.sql)
                UNION ALL
                SELECT id, uuid, captureTime, rating, flag, fileName, stackId, stackCount, 1 AS isStackCover,
                       isEdited, renderStamp, colorLabel FROM (
                    SELECT \(columns),
                           ROW_NUMBER() OVER (
                               PARTITION BY asset.stackId
                               ORDER BY asset.id <> stack.coverAssetId, asset.captureTime, asset.id
                           ) AS position
                    \(gridSource)
                    LEFT JOIN stack ON stack.id = asset.stackId
                    \(stacked.sql)
                ) WHERE position = 1
                ORDER BY captureTime, fileName
                """,
            arguments: single.arguments + stacked.arguments
        )
    }
}

/// Everything the loupe needs about one photo: where the original lives and how it was shot.
public struct PhotoDetail: LocatedFile, Decodable, Sendable, Hashable, Identifiable, FetchableRecord {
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
    /// Changes whenever the file was read again because another app saved it.
    public var fileStamp = ""
    /// How many photos the photo's stack has. 0 without a stack.
    public var stackCount = 0
    /// The file name of the photo this one was developed from by an external developer.
    public var originalName: String?
    /// The develop settings as stored, nil for a photo that was never developed.
    public var editJSON: String?
    /// Changes with every change of the develop settings.
    public var editStamp: String?
    /// True while the cached previews do not show the develop settings yet.
    public var editPending = false
    /// The keywords in one string, see `keywords`.
    var keywordList: String?
    public var title: String?
    /// The description, `dc:description` in a sidecar.
    public var caption: String?
    /// What is wrong with the original, nil if nothing was found.
    public var damage: FileDamage?

    /// The photo's keywords, sorted by name.
    public var keywords: [String] {
        keywordList?.split(separator: Self.keywordSeparator).map(String.init) ?? []
    }

    /// The unit separator, which no keyword contains.
    private static let keywordSeparator: Character = "\u{1F}"

    /// The develop settings, nil if there are none or they change nothing.
    public var settings: DevelopSettings? {
        editJSON.map { DevelopSettings(storedJSON: $0) }.flatMap { $0.isNeutral ? nil : $0 }
    }

    /// Pixel size of the original, upright. EXIF orientations 5 to 8 turn the image
    /// by 90°, so width and height swap.
    public var originalSize: (width: Int, height: Int)? {
        guard let width, let height, width > 0, height > 0 else { return nil }
        return (5...8).contains(orientation) ? (height, width) : (width, height)
    }

    /// Pixel size as displayed: the original's, or what the crop leaves of it.
    public var displaySize: (width: Int, height: Int)? {
        guard let original = originalSize else { return nil }
        guard let crop = settings?.crop else { return original }
        let size = crop.outputSize(for: CGSize(width: original.width, height: original.height))
        return (max(Int(size.width.rounded()), 1), max(Int(size.height.rounded()), 1))
    }

    public static func fetch(_ db: Database, assetId: Int64) throws -> PhotoDetail? {
        try PhotoDetail.fetchOne(
            db,
            sql: """
                SELECT asset.id, asset.uuid, \(FileLocation.columns),
                       volume.name AS volumeName,
                       asset.width, asset.height, asset.orientation, asset.captureTime,
                       exif.cameraModel, exif.lens, exif.iso, exif.exposureTime,
                       exif.fNumber, exif.focalLength,
                       file.size || ' ' || CAST(file.mtime AS TEXT) AS fileStamp,
                       (SELECT COUNT(*) FROM asset AS member WHERE member.stackId = asset.stackId) AS stackCount,
                       (SELECT originalFile.name FROM asset AS original
                        JOIN file AS originalFile ON originalFile.id = original.fileId
                        WHERE original.id = asset.derivedFromId) AS originalName,
                       edit.settingsJSON AS editJSON, CAST(edit.updatedAt AS TEXT) AS editStamp,
                       -- Without an edit row the join leaves renderedAt NULL too: such a
                       -- photo was never developed, or is back to how it came, and its
                       -- cached previews are right.
                       (edit.assetId IS NOT NULL
                        AND (edit.renderedAt IS NULL OR edit.renderedAt <> edit.updatedAt)) AS editPending,
                       (SELECT GROUP_CONCAT(name, char(31)) FROM (
                            SELECT keyword.name FROM assetKeyword
                            JOIN keyword ON keyword.id = assetKeyword.keywordId
                            WHERE assetKeyword.assetId = asset.id
                            ORDER BY keyword.foldedName)) AS keywordList,
                       asset.title, asset.caption, file.damage
                FROM asset
                \(FileLocation.joins)
                LEFT JOIN exif ON exif.assetId = asset.id
                LEFT JOIN edit ON edit.assetId = asset.id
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

    static func update(
        _ db: Database, assetIds: [Int64], _ assignment: ColumnAssignment
    ) throws {
        try assetIds.forEachChunk { chunk in
            _ = try Asset.filter(keys: chunk).updateAll(db, assignment)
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
    public var damage: FileDamage?

    public static func fetchKnown(_ db: Database, folderId: Int64) throws -> [KnownFile] {
        try KnownFile.fetchAll(
            db,
            sql: """
                SELECT file.id AS fileId, asset.id AS assetId, asset.uuid AS assetUUID,
                       file.name, file.size, file.mtime, file.damage
                FROM file
                JOIN asset ON asset.fileId = file.id
                WHERE file.folderId = ?
                """,
            arguments: [folderId]
        )
    }

    /// The same for a folder the catalog may not have, by name.
    public static func fetchKnown(
        _ db: Database, volumeUUID: String, folderPath: String
    ) throws -> [String: KnownFile] {
        let folderId = try Int64.fetchOne(
            db,
            sql: """
                SELECT folder.id FROM folder JOIN volume ON volume.id = folder.volumeId
                WHERE volume.uuid = ? AND folder.path = ?
                """,
            arguments: [volumeUUID, folderPath])
        guard let folderId else { return [:] }
        return Dictionary(
            try fetchKnown(db, folderId: folderId).map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
    }
}

/// Catalog-wide numbers for the command line tool.
public struct CatalogStats: Sendable {
    public var volumes: Int
    public var folders: Int
    public var assets: Int
    /// The model is nil for photos that name no camera.
    public var cameras: [(model: String?, count: Int)]

    public static func fetch(_ db: Database) throws -> CatalogStats {
        let cameraRows = try Row.fetchAll(
            db,
            sql: """
                SELECT cameraModel AS model, COUNT(*) AS count
                FROM exif GROUP BY model ORDER BY count DESC
                """
        )
        return CatalogStats(
            volumes: try Volume.fetchCount(db),
            folders: try Folder.fetchCount(db),
            assets: try Asset.fetchCount(db),
            cameras: cameraRows.map { row -> (model: String?, count: Int) in
                let model: String? = row["model"]
                let count: Int = row["count"]
                return (model: model, count: count)
            }
        )
    }
}
