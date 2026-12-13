import FolioCore
import Foundation
import GRDB

/// The develop settings of photos: table `edit` from migration `v8-develop`, one row
/// per photo that was ever developed, holding the settings as JSON.
///
/// Thumbnails and previews show the developed picture, and making them takes a decode
/// of the original. So a row also says whether its previews are up to date:
/// `renderedAt` is the `updatedAt` the previews were last made for. A row where the two
/// differ is waiting for `EditRenderer` in FolioImport, which is how the work survives
/// quitting and volumes that are not connected. A photo set back to "as shot" keeps
/// its row, neutral, until its previews are made again; then the row goes.
public enum Edit {
    /// The settings of a photo, or nil if it was never developed.
    public static func settings(_ db: Database, assetId: Int64) throws -> DevelopSettings? {
        try String.fetchOne(db, sql: "SELECT settingsJSON FROM edit WHERE assetId = ?", arguments: [assetId])
            .flatMap { DevelopSettings(json: $0) }
    }

    /// Stores the settings of one photo.
    public static func save(_ db: Database, assetId: Int64, settings: DevelopSettings, now: Date = .now) throws {
        // Without a row and without changes there is nothing to note or render.
        if settings.isNeutral, try !exists(db, assetId: assetId) { return }
        try db.execute(
            sql: """
                INSERT INTO edit (assetId, settingsJSON, isNeutral, updatedAt)
                SELECT id, ?, ?, ? FROM asset WHERE id = ?
                ON CONFLICT(assetId) DO UPDATE SET
                    settingsJSON = excluded.settingsJSON, isNeutral = excluded.isNeutral, updatedAt = excluded.updatedAt
                WHERE settingsJSON <> excluded.settingsJSON
                """,
            arguments: [settings.json, settings.isNeutral, now, assetId])
    }

    /// Gives the photos these settings. Each keeps its own crop: a crop belongs to one
    /// picture. Returns how many photos changed.
    @discardableResult
    public static func paste(
        _ db: Database, assetIds: [Int64], settings: DevelopSettings, now: Date = .now
    ) throws -> Int {
        var changed = 0
        for assetId in assetIds {
            let current = try Edit.settings(db, assetId: assetId)
            let pasted = settings.keepingGeometry(of: current)
            guard pasted != (current ?? DevelopSettings()) else { continue }
            try save(db, assetId: assetId, settings: pasted, now: now)
            changed += 1
        }
        return changed
    }

    /// Sets the photos back to how they came. Returns how many were developed.
    @discardableResult
    public static func reset(_ db: Database, assetIds: [Int64], now: Date = .now) throws -> Int {
        var changed = 0
        let neutral = DevelopSettings()
        try Keyword.forEachChunk(of: assetIds) { chunk in
            try db.execute(
                sql: """
                    UPDATE edit SET settingsJSON = ?, isNeutral = 1, updatedAt = ?
                    WHERE NOT isNeutral AND assetId IN (\(databaseQuestionMarks(count: chunk.count)))
                    """,
                arguments: StatementArguments([neutral.json, now] as [any DatabaseValueConvertible]) + StatementArguments(chunk))
            changed += db.changesCount
        }
        return changed
    }

    /// How many of the photos are developed.
    public static func editedCount(_ db: Database, assetIds: [Int64]) throws -> Int {
        var count = 0
        try Keyword.forEachChunk(of: assetIds) { chunk in
            count +=
                try Int.fetchOne(
                    db,
                    sql: """
                        SELECT COUNT(*) FROM edit
                        WHERE NOT isNeutral AND assetId IN (\(databaseQuestionMarks(count: chunk.count)))
                        """,
                    arguments: StatementArguments(chunk)) ?? 0
        }
        return count
    }

    /// How many photos in the catalog are developed.
    public static func editedCount(_ db: Database) throws -> Int {
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM edit WHERE NOT isNeutral") ?? 0
    }

    // MARK: Previews of developed photos

    /// A photo whose previews do not show its settings yet.
    public struct Pending: Decodable, Sendable, Hashable, FetchableRecord {
        public var assetId: Int64
        public var uuid: String
        public var volumeUUID: String
        public var folderPath: String
        public var fileName: String
        public var settingsJSON: String
        public var updatedAt: Date

        public var relativePath: String {
            folderPath.isEmpty ? fileName : folderPath + "/" + fileName
        }

        public var settings: DevelopSettings { DevelopSettings(json: settingsJSON) ?? DevelopSettings() }
    }

    private static let isPending = "(edit.renderedAt IS NULL OR edit.renderedAt <> edit.updatedAt)"

    public static func pending(_ db: Database, after assetId: Int64 = 0, limit: Int) throws -> [Pending] {
        try Pending.fetchAll(
            db,
            sql: """
                SELECT asset.id AS assetId, asset.uuid, volume.uuid AS volumeUUID, folder.path AS folderPath,
                       file.name AS fileName, edit.settingsJSON, edit.updatedAt
                FROM edit
                JOIN asset ON asset.id = edit.assetId
                JOIN file ON file.id = asset.fileId
                JOIN folder ON folder.id = file.folderId
                JOIN volume ON volume.id = folder.volumeId
                WHERE \(isPending) AND asset.id > ?
                ORDER BY asset.id
                LIMIT ?
                """,
            arguments: [assetId, limit])
    }

    public static func pendingCount(_ db: Database) throws -> Int {
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM edit WHERE \(isPending)") ?? 0
    }

    /// Notes that the previews now show the settings as of `updatedAt`. If the
    /// settings changed meanwhile the photo stays pending. A photo that is neutral
    /// again loses its row.
    public static func markRendered(_ db: Database, assetId: Int64, updatedAt: Date) throws {
        try db.execute(
            sql: "UPDATE edit SET renderedAt = updatedAt WHERE assetId = ? AND updatedAt = ?",
            arguments: [assetId, updatedAt])
        try db.execute(
            sql: "DELETE FROM edit WHERE assetId = ? AND isNeutral AND renderedAt = updatedAt", arguments: [assetId])
    }

    /// Notes that the previews of these photos were made without their settings, as
    /// an import does when a file changed.
    public static func markStale(_ db: Database, assetIds: [Int64]) throws {
        try Keyword.forEachChunk(of: assetIds) { chunk in
            try db.execute(
                sql: "UPDATE edit SET renderedAt = NULL WHERE assetId IN (\(databaseQuestionMarks(count: chunk.count)))",
                arguments: StatementArguments(chunk))
        }
    }

    private static func exists(_ db: Database, assetId: Int64) throws -> Bool {
        try Bool.fetchOne(db, sql: "SELECT EXISTS(SELECT 1 FROM edit WHERE assetId = ?)", arguments: [assetId]) ?? false
    }
}

/// Develop settings saved under a name, to apply to other photos. A preset never
/// holds a crop.
public struct DevelopPreset: Codable, Sendable, Hashable, Identifiable, FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "developPreset"

    public var id: Int64?
    public var name: String
    public var foldedName: String
    public var settingsJSON: String

    public var settings: DevelopSettings { DevelopSettings(json: settingsJSON) ?? DevelopSettings() }

    public mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }

    public static func fetchAll(_ db: Database) throws -> [DevelopPreset] {
        try DevelopPreset.order(Column("foldedName")).fetchAll(db)
    }

    /// Saves settings under a name. A preset of that name is replaced; case does not
    /// count. Nil if the name is empty.
    @discardableResult
    public static func save(_ db: Database, name: String, settings: DevelopSettings) throws -> DevelopPreset? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let folded = Keyword.fold(trimmed)
        let json = settings.keepingGeometry(of: nil).json
        if var existing = try DevelopPreset.filter(Column("foldedName") == folded).fetchOne(db) {
            existing.name = trimmed
            existing.settingsJSON = json
            try existing.update(db)
            return existing
        }
        var preset = DevelopPreset(id: nil, name: trimmed, foldedName: folded, settingsJSON: json)
        try preset.insert(db)
        return preset
    }

    public static func remove(_ db: Database, id: Int64) throws {
        try DevelopPreset.deleteOne(db, key: id)
    }
}
