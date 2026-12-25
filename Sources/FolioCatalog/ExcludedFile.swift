import Foundation
import GRDB

/// A photo the user rejected and took out of the catalog. Its file stays where it is and
/// Folio never touches it. The catalog only remembers the file, so that adding the folder
/// again does not bring the photo back.
public struct ExcludedFile: LocatedFile, Decodable, Sendable, Hashable, FetchableRecord {
    public var folderId: Int64
    public var volumeUUID: String
    public var folderPath: String
    public var fileName: String
    /// The file as the catalog last read it. Another photo that takes over the name later
    /// is not excluded.
    public var size: Int64
    public var mtime: Date
    public var partialHash: String

    static func createTable(_ db: Database) throws {
        try db.create(table: "excludedFile") { t in
            t.column("folderId", .integer).notNull().references("folder", onDelete: .cascade)
            t.column("name", .text).notNull()
            t.column("size", .integer).notNull()
            t.column("mtime", .datetime).notNull()
            t.column("partialHash", .text).notNull()
            t.column("excludedAt", .datetime).notNull()
            t.primaryKey(["folderId", "name"])
        }
    }

    private static let select = """
        SELECT excludedFile.folderId, volume.uuid AS volumeUUID, folder.path AS folderPath,
               excludedFile.name AS fileName, excludedFile.size, excludedFile.mtime, excludedFile.partialHash
        FROM excludedFile
        JOIN folder ON folder.id = excludedFile.folderId
        JOIN volume ON volume.id = folder.volumeId
        """

    public static func fetchAll(_ db: Database) throws -> [ExcludedFile] {
        try fetchAll(db, sql: "\(select) ORDER BY volume.uuid, folder.path, excludedFile.name")
    }

    /// The excluded files of one folder by name.
    public static func fetch(_ db: Database, volumeUUID: String, folderPath: String) throws -> [String: ExcludedFile] {
        let files = try fetchAll(
            db, sql: "\(select) WHERE volume.uuid = ? AND folder.path = ?", arguments: [volumeUUID, folderPath])
        return Dictionary(files.map { ($0.fileName, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Lets the files of these names back in.
    public static func forget(_ db: Database, folderId: Int64, names: [String]) throws {
        for name in names {
            try db.execute(
                sql: "DELETE FROM excludedFile WHERE folderId = ? AND name = ?", arguments: [folderId, name])
        }
    }
}

extension Catalog {
    /// Takes those of the given photos that are flagged as rejected out of the catalog and
    /// remembers their files as excluded. Any other photo is left alone, so one whose
    /// rejection was taken back in the meantime stays. Only the catalog and the previews
    /// change: the originals and their sidecars are not touched, nor does their volume have
    /// to be connected. Returns how many photos left the catalog.
    @discardableResult
    public func excludeRejected(assetIds: [Int64]) async throws -> Int {
        let uuids = try await dbPool.write { db in try Asset.excludeRejected(db, assetIds: assetIds) }
        for uuid in uuids {
            previews.remove(for: uuid)
            previews.removeSmart(for: uuid)
        }
        return uuids.count
    }
}

extension Asset {
    static func excludeRejected(_ db: Database, assetIds: [Int64]) throws -> [String] {
        var uuids: [String] = []
        try assetIds.forEachChunk { chunk in
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT id, uuid FROM asset
                    WHERE flag = \(PhotoFlag.rejected.rawValue) AND id IN (\(databaseQuestionMarks(count: chunk.count)))
                    """,
                arguments: StatementArguments(chunk))
            let ids: [Int64] = rows.map { $0["id"] }
            guard !ids.isEmpty else { return }
            try db.execute(
                sql: """
                    INSERT OR REPLACE INTO excludedFile (folderId, name, size, mtime, partialHash, excludedAt)
                    SELECT file.folderId, file.name, file.size, file.mtime, file.partialHash, ?
                    FROM file JOIN asset ON asset.fileId = file.id
                    WHERE asset.id IN (\(databaseQuestionMarks(count: ids.count)))
                    """,
                arguments: StatementArguments([Date.now]) + StatementArguments(ids))
            try Asset.remove(db, assetIds: ids)
            uuids += rows.map { $0["uuid"] }
        }
        return uuids
    }
}
