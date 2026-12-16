import FolioCore
import Foundation
import GRDB

/// The photos whose XMP sidecar is out of date: a work list like `PreviewRequest`.
/// Triggers put a photo on it whenever its rating, flag, keywords, develop settings,
/// title, description or named faces change, so code that writes to the catalog does
/// not have to think of it. The list
/// fills whether or not sidecars are switched on; `SidecarWriter` only works it off
/// when they are.
public enum SidecarQueue {
    static let enabledKey = "sidecars.write"

    /// The triggers leave out what is on the list already instead of using OR IGNORE:
    /// inside an upsert the statement's own conflict handling would override it.
    static func create(_ db: Database) throws {
        try db.execute(
            sql: """
                CREATE TABLE sidecarPending (
                    assetId INTEGER PRIMARY KEY REFERENCES asset(id) ON DELETE CASCADE
                );
                CREATE TRIGGER sidecar_asset_au AFTER UPDATE OF rating, flag ON asset
                WHEN old.rating <> new.rating OR old.flag <> new.flag BEGIN
                    INSERT INTO sidecarPending (assetId) SELECT new.id WHERE NOT EXISTS (SELECT 1 FROM sidecarPending WHERE assetId = new.id);
                END;
                CREATE TRIGGER sidecar_assetKeyword_ai AFTER INSERT ON assetKeyword BEGIN
                    INSERT INTO sidecarPending (assetId) SELECT new.assetId WHERE NOT EXISTS (SELECT 1 FROM sidecarPending WHERE assetId = new.assetId);
                END;
                CREATE TRIGGER sidecar_assetKeyword_ad AFTER DELETE ON assetKeyword BEGIN
                    INSERT INTO sidecarPending (assetId) SELECT id FROM asset WHERE id = old.assetId AND NOT EXISTS (SELECT 1 FROM sidecarPending WHERE sidecarPending.assetId = old.assetId);
                END;
                CREATE TRIGGER sidecar_keyword_au AFTER UPDATE OF name ON keyword BEGIN
                    INSERT INTO sidecarPending (assetId)
                    SELECT assetId FROM assetKeyword WHERE keywordId = new.id
                    AND NOT EXISTS (SELECT 1 FROM sidecarPending WHERE sidecarPending.assetId = assetKeyword.assetId);
                END;
                CREATE TRIGGER sidecar_edit_ai AFTER INSERT ON edit BEGIN
                    INSERT INTO sidecarPending (assetId) SELECT new.assetId WHERE NOT EXISTS (SELECT 1 FROM sidecarPending WHERE assetId = new.assetId);
                END;
                CREATE TRIGGER sidecar_edit_au AFTER UPDATE OF settingsJSON ON edit BEGIN
                    INSERT INTO sidecarPending (assetId) SELECT new.assetId WHERE NOT EXISTS (SELECT 1 FROM sidecarPending WHERE assetId = new.assetId);
                END;
                CREATE TRIGGER sidecar_edit_ad AFTER DELETE ON edit BEGIN
                    INSERT INTO sidecarPending (assetId) SELECT id FROM asset WHERE id = old.assetId AND NOT EXISTS (SELECT 1 FROM sidecarPending WHERE sidecarPending.assetId = old.assetId);
                END;
                """)
    }

    /// Title, description and the names of people go into the sidecar too: migration
    /// `v13-captions`. A face counts only while it is named.
    static func addCaptionsAndPeople(_ db: Database) throws {
        try db.execute(
            sql: """
                CREATE TRIGGER sidecar_asset_caption_au AFTER UPDATE OF title, caption ON asset
                WHEN old.title IS NOT new.title OR old.caption IS NOT new.caption BEGIN
                    INSERT INTO sidecarPending (assetId) SELECT new.id WHERE NOT EXISTS (SELECT 1 FROM sidecarPending WHERE assetId = new.id);
                END;
                CREATE TRIGGER sidecar_face_ai AFTER INSERT ON face WHEN new.personId IS NOT NULL BEGIN
                    INSERT INTO sidecarPending (assetId) SELECT new.assetId WHERE NOT EXISTS (SELECT 1 FROM sidecarPending WHERE assetId = new.assetId);
                END;
                CREATE TRIGGER sidecar_face_au AFTER UPDATE OF personId ON face
                WHEN old.personId IS NOT new.personId BEGIN
                    INSERT INTO sidecarPending (assetId) SELECT new.assetId WHERE NOT EXISTS (SELECT 1 FROM sidecarPending WHERE assetId = new.assetId);
                END;
                CREATE TRIGGER sidecar_face_ad AFTER DELETE ON face WHEN old.personId IS NOT NULL BEGIN
                    INSERT INTO sidecarPending (assetId) SELECT id FROM asset WHERE id = old.assetId AND NOT EXISTS (SELECT 1 FROM sidecarPending WHERE sidecarPending.assetId = old.assetId);
                END;
                CREATE TRIGGER sidecar_person_au AFTER UPDATE OF name ON person BEGIN
                    INSERT INTO sidecarPending (assetId)
                    SELECT DISTINCT assetId FROM face WHERE personId = new.id
                    AND NOT EXISTS (SELECT 1 FROM sidecarPending WHERE sidecarPending.assetId = face.assetId);
                END;
                """)
        // Sidecars written before lack the people named meanwhile; there were no titles.
        if try isEnabled(db) {
            try db.execute(
                sql: "INSERT OR IGNORE INTO sidecarPending (assetId) SELECT DISTINCT assetId FROM face WHERE personId IS NOT NULL")
        }
    }

    /// One clock for the catalog. A new request for an already pending photo must
    /// advance it too. Completing work does not advance it, so the app can observe
    /// new requests without scheduling another pass in response to its own writes.
    static func addRevisions(_ db: Database) throws {
        try db.execute(
            sql: """
                ALTER TABLE sidecarPending ADD COLUMN revision INTEGER NOT NULL DEFAULT 0;
                CREATE TABLE sidecarClock (revision INTEGER NOT NULL);
                INSERT INTO sidecarClock VALUES (0);

                CREATE VIEW sidecarRequest AS SELECT assetId FROM sidecarPending;
                CREATE TRIGGER sidecar_request INSTEAD OF INSERT ON sidecarRequest BEGIN
                    UPDATE sidecarClock SET revision = revision + 1;
                    INSERT INTO sidecarPending (assetId, revision)
                    VALUES (new.assetId, (SELECT revision FROM sidecarClock))
                    ON CONFLICT(assetId) DO UPDATE SET revision = excluded.revision;
                END;
                """)

        // Replace the v9 and v13 triggers, retaining all pending requests at revision 0.
        func replace(_ name: String, _ event: String, _ select: String) throws {
            try db.execute(
                sql: """
                    DROP TRIGGER sidecar_\(name);
                    CREATE TRIGGER sidecar_\(name) AFTER \(event) BEGIN
                        INSERT INTO sidecarRequest (assetId) \(select);
                    END;
                    """)
        }
        let existing = "SELECT id FROM asset WHERE id = old.assetId"
        try replace(
            "asset_au", "UPDATE OF rating, flag ON asset WHEN old.rating <> new.rating OR old.flag <> new.flag",
            "SELECT new.id")
        try replace(
            "asset_caption_au", "UPDATE OF title, caption ON asset WHEN old.title IS NOT new.title OR old.caption IS NOT new.caption",
            "SELECT new.id")
        try replace("assetKeyword_ai", "INSERT ON assetKeyword", "SELECT new.assetId")
        try replace("assetKeyword_ad", "DELETE ON assetKeyword", existing)
        try replace("keyword_au", "UPDATE OF name ON keyword", "SELECT assetId FROM assetKeyword WHERE keywordId = new.id")
        try replace("edit_ai", "INSERT ON edit", "SELECT new.assetId")
        try replace("edit_au", "UPDATE OF settingsJSON, isNeutral ON edit", "SELECT new.assetId")
        try replace("edit_ad", "DELETE ON edit", existing)
        try replace("face_ai", "INSERT ON face WHEN new.personId IS NOT NULL", "SELECT new.assetId")
        try replace(
            "face_au", "UPDATE OF personId ON face WHEN old.personId IS NOT new.personId", "SELECT new.assetId")
        try replace("face_ad", "DELETE ON face WHEN old.personId IS NOT NULL", existing)
        try replace("person_au", "UPDATE OF name ON person", "SELECT DISTINCT assetId FROM face WHERE personId = new.id")
    }

    static func trackRegionChanges(_ db: Database) throws {
        // A re-import can change the stored frame. MWG face regions are
        // expressed in that frame, even when the person's name stays the same.
        try db.execute(
            sql: """
                CREATE TRIGGER sidecar_asset_frame_au AFTER UPDATE OF orientation, width, height ON asset
                WHEN old.orientation <> new.orientation OR old.width IS NOT new.width OR old.height IS NOT new.height
                BEGIN
                    INSERT INTO sidecarRequest (assetId) SELECT new.id
                    WHERE EXISTS (SELECT 1 FROM face WHERE assetId = new.id AND personId IS NOT NULL);
                END;
                """)
        try db.execute(
            sql: """
                DROP TRIGGER sidecar_face_au;
                CREATE TRIGGER sidecar_face_au AFTER UPDATE OF personId, x, y, w, h ON face
                WHEN old.personId IS NOT new.personId OR
                    (new.personId IS NOT NULL AND (old.x <> new.x OR old.y <> new.y OR old.w <> new.w OR old.h <> new.h))
                BEGIN
                    INSERT INTO sidecarRequest (assetId) SELECT new.assetId;
                END;
                """)
    }

    public static func revision(_ db: Database) throws -> Int64 {
        try Int64.fetchOne(db, sql: "SELECT revision FROM sidecarClock") ?? 0
    }

    /// Whether Folio writes sidecars. Off unless the user switched it on: a sidecar
    /// is a file next to the original.
    public static func isEnabled(_ db: Database) throws -> Bool {
        try CatalogSetting.value(db, key: enabledKey) == "1"
    }

    /// Switching sidecars on queues every photo that has something to write, so the
    /// first run brings all sidecars up to date.
    public static func setEnabled(_ db: Database, _ enabled: Bool) throws {
        let was = try isEnabled(db)
        try CatalogSetting.set(db, key: enabledKey, value: enabled ? "1" : "0")
        if enabled, !was { try queueAll(db) }
    }

    /// Queues every photo with a rating, a flag, a keyword, develop settings, a title,
    /// a description or a named face.
    @discardableResult
    public static func queueAll(_ db: Database) throws -> Int {
        try db.execute(
            sql: """
                INSERT INTO sidecarRequest (assetId)
                SELECT id FROM asset
                WHERE rating > 0 OR flag <> 0 OR title IS NOT NULL OR caption IS NOT NULL
                   OR EXISTS (SELECT 1 FROM assetKeyword WHERE assetKeyword.assetId = asset.id)
                   OR EXISTS (SELECT 1 FROM edit WHERE edit.assetId = asset.id AND NOT edit.isNeutral)
                   OR EXISTS (SELECT 1 FROM face WHERE face.assetId = asset.id AND face.personId IS NOT NULL)
                """)
        return try pendingCount(db)
    }

    public static func pendingCount(_ db: Database) throws -> Int {
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM sidecarPending") ?? 0
    }

    /// What goes into the sidecars of the next photos on the list.
    public static func next(_ db: Database, after assetId: Int64 = 0, limit: Int) throws -> [SidecarContent] {
        let rows = try Row.fetchAll(
            db,
            sql: """
                SELECT files.*, pending.revision FROM sidecarPending pending
                JOIN (\(AssetFile.selection)) files ON files.assetId = pending.assetId
                WHERE pending.assetId > ? ORDER BY pending.assetId LIMIT ?
                """,
            arguments: [assetId, limit])
        return try rows.map { row in
            let file = try AssetFile(row: row)
            return SidecarContent(
                file: file, keywords: try Keyword.forFile(db, assetId: file.assetId),
                people: try NamedFace.fetch(db, assetId: file.assetId), revision: row["revision"])
        }
    }

    /// An edit made after the batch read belongs to a later pass.
    public static func done(_ db: Database, written: [SidecarContent]) throws {
        let delete = try db.cachedStatement(sql: "DELETE FROM sidecarPending WHERE assetId = ? AND revision = ?")
        for content in written {
            try delete.execute(arguments: [content.file.assetId, content.revision])
        }
    }
}

/// Everything Folio writes into one photo's sidecar.
public struct SidecarContent: Sendable, Equatable {
    public var file: AssetFile
    public var keywords: FileKeywords
    /// The named faces, from left to right.
    public var people: [NamedFace]
    public let revision: Int64

    public init(file: AssetFile, keywords: FileKeywords, people: [NamedFace] = [], revision: Int64 = 0) {
        self.file = file
        self.keywords = keywords
        self.people = people
        self.revision = revision
    }

    /// True if the sidecar would say nothing.
    public var isEmpty: Bool {
        file.rating == 0 && file.flag == .unflagged && keywords.isEmpty && file.settingsJSON == nil
            && file.title == nil && file.caption == nil && people.isEmpty
    }
}

/// A photo and where its original lies: what the export, the smart previews and the
/// sidecars need to know about it.
public struct AssetFile: Decodable, Sendable, Hashable, FetchableRecord, Identifiable {
    public var assetId: Int64
    public var uuid: String
    public var volumeUUID: String
    public var folderPath: String
    public var fileName: String
    public var captureTime: Date?
    public var rating: Int
    public var flag: PhotoFlag
    public var settingsJSON: String?
    public var title: String?
    /// The description.
    public var caption: String?
    /// The pixel size as stored, before the orientation is applied.
    public var width: Int?
    public var height: Int?
    public var orientation = 1

    public var id: Int64 { assetId }

    public var relativePath: String {
        folderPath.isEmpty ? fileName : folderPath + "/" + fileName
    }

    public var settings: DevelopSettings {
        settingsJSON.flatMap { DevelopSettings(json: $0) } ?? DevelopSettings()
    }

    /// True if developing leaves the frame as it is: no crop, no turn, no straightening.
    /// Only then do the faces Folio keeps lie where a region in a sidecar or an export
    /// says: the analysis looks at the developed picture, and a crop made after it does
    /// not move them.
    public var keepsFrame: Bool {
        settings.crop.map { $0 == DevelopSettings.Crop() } ?? true
    }

    static let selection = """
        SELECT asset.id AS assetId, asset.uuid, volume.uuid AS volumeUUID, folder.path AS folderPath,
               file.name AS fileName, asset.captureTime, asset.rating, asset.flag,
               (SELECT settingsJSON FROM edit WHERE edit.assetId = asset.id AND NOT edit.isNeutral) AS settingsJSON,
               asset.title, asset.caption, asset.width, asset.height, asset.orientation
        FROM asset
        JOIN file ON file.id = asset.fileId
        JOIN folder ON folder.id = file.folderId
        JOIN volume ON volume.id = folder.volumeId

        """

    /// The photos with these ids, in the order of `assetIds`.
    public static func fetch(_ db: Database, assetIds: [Int64]) throws -> [AssetFile] {
        guard !assetIds.isEmpty else { return [] }
        var found: [Int64: AssetFile] = [:]
        // SQLite takes a limited number of values per statement.
        for start in stride(from: 0, to: assetIds.count, by: 500) {
            let chunk = assetIds[start..<min(start + 500, assetIds.count)]
            let list = chunk.map(String.init).joined(separator: ",")
            for file in try AssetFile.fetchAll(db, sql: selection + " WHERE asset.id IN (\(list))") {
                found[file.assetId] = file
            }
        }
        return assetIds.compactMap { found[$0] }
    }

    /// Every photo a filter matches, in grid order.
    public static func fetch(_ db: Database, matching filter: PhotoFilter) throws -> [AssetFile] {
        try fetch(db, assetIds: GridPhoto.fetchGrid(db, filter: filter).map(\.id))
    }
}
