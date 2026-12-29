import Foundation
import GRDB

/// A disk or partition that holds original files.
public struct Volume: Codable, Sendable, FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "volume"

    public var id: Int64?
    public var uuid: String
    public var name: String
    public var lastSeenAt: Date

    public init(id: Int64? = nil, uuid: String, name: String, lastSeenAt: Date = .now) {
        self.id = id
        self.uuid = uuid
        self.name = name
        self.lastSeenAt = lastSeenAt
    }

    public mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

/// A folder, stored relative to the root of its volume.
public struct Folder: Codable, Sendable, FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "folder"

    public var id: Int64?
    public var volumeId: Int64
    public var path: String

    public init(id: Int64? = nil, volumeId: Int64, path: String) {
        self.id = id
        self.volumeId = volumeId
        self.path = path
    }

    public mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

/// A physical file on disk. The column `damage` is not part of the record:
/// `Asset.setDamage` writes it.
public struct FileRecord: Codable, Sendable, FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "file"

    public var id: Int64?
    public var folderId: Int64
    public var name: String
    public var size: Int64
    public var mtime: Date
    public var partialHash: String

    public init(
        id: Int64? = nil,
        folderId: Int64,
        name: String,
        size: Int64,
        mtime: Date,
        partialHash: String
    ) {
        self.id = id
        self.folderId = folderId
        self.name = name
        self.size = size
        self.mtime = mtime
        self.partialHash = partialHash
    }

    public mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

/// A photo in the catalog. The columns `stackId` and `derivedFromId` are not part of the
/// record: `PhotoStack` writes them, and an import must not reset them.
public struct Asset: Codable, Sendable, FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "asset"

    public var id: Int64?
    public var uuid: String
    public var fileId: Int64
    public var captureTime: Date?
    public var width: Int?
    public var height: Int?
    public var orientation: Int
    public var rating: Int
    public var flag: Int
    public var importedAt: Date

    public init(
        id: Int64? = nil,
        uuid: String,
        fileId: Int64,
        captureTime: Date?,
        width: Int?,
        height: Int?,
        orientation: Int = 1,
        rating: Int = 0,
        flag: Int = 0,
        importedAt: Date = .now
    ) {
        self.id = id
        self.uuid = uuid
        self.fileId = fileId
        self.captureTime = captureTime
        self.width = width
        self.height = height
        self.orientation = orientation
        self.rating = rating
        self.flag = flag
        self.importedAt = importedAt
    }

    public mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

/// Capture settings read from the file.
public struct ExifRecord: Codable, Sendable, Equatable, FetchableRecord, PersistableRecord {
    public static let databaseTableName = "exif"

    public var assetId: Int64
    public var cameraMake: String?
    public var cameraModel: String?
    public var lens: String?
    public var iso: Int?
    public var exposureTime: Double?
    public var fNumber: Double?
    public var focalLength: Double?
    public var gpsLatitude: Double?
    public var gpsLongitude: Double?

    public init(
        assetId: Int64,
        cameraMake: String? = nil,
        cameraModel: String? = nil,
        lens: String? = nil,
        iso: Int? = nil,
        exposureTime: Double? = nil,
        fNumber: Double? = nil,
        focalLength: Double? = nil,
        gpsLatitude: Double? = nil,
        gpsLongitude: Double? = nil
    ) {
        self.assetId = assetId
        self.cameraMake = cameraMake
        self.cameraModel = cameraModel
        self.lens = lens
        self.iso = iso
        self.exposureTime = exposureTime
        self.fNumber = fNumber
        self.focalLength = focalLength
        self.gpsLatitude = gpsLatitude
        self.gpsLongitude = gpsLongitude
    }

    /// How many photos know where they were taken.
    public static func withPlaceCount(_ db: Database) throws -> Int {
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM exif WHERE gpsLatitude IS NOT NULL") ?? 0
    }
}
