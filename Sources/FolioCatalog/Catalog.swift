import FolioCore
import Foundation
import GRDB

/// A Folio catalog: a `.folio` package holding the SQLite database and previews.
public final class Catalog: Sendable {
    public let url: URL
    public let dbPool: DatabasePool
    public let previews: PreviewStore

    /// `~/Pictures/Folio/Folio.folio`
    public static var defaultURL: URL {
        URL.picturesDirectory
            .appending(path: "Folio", directoryHint: .isDirectory)
            .appending(path: "Folio.folio", directoryHint: .isDirectory)
    }

    /// Opens the catalog at `url`, or makes an empty one there.
    public convenience init(url: URL) throws {
        try self.init(url: url, restoring: nil)
    }

    /// True if there is a catalog, also one that waits for a backup to take its place.
    public static func exists(at url: URL) -> Bool {
        [CatalogBackup.databaseURL(of: url), CatalogBackup.stagedURL(of: url)]
            .contains { (try? CatalogBackup.isRegularFile($0)) == true }
    }

    /// Opens a catalog that has to be there. `init` would make an empty one, e.g. while
    /// the volume with the real one is not connected.
    public static func open(existing url: URL) throws -> Catalog {
        try check(url)
        return try Catalog(url: url)
    }

    /// Read the installed database without preparing directories, applying a
    /// staged restore or upgrading the schema. Keep the usual shared lock.
    public static func inspect(at url: URL) throws -> Catalog {
        let database = CatalogBackup.databaseURL(of: url)
        guard try CatalogBackup.exists(database), try CatalogBackup.isRegularFile(database) else {
            throw CatalogError.notACatalog(url)
        }
        let access = try CatalogLock(url, exclusive: false, readOnly: true)
        let pool = try access.openReader(at: database) { path in
            try makePool(path: path, access: access, readOnly: true)
        }
        let migrator = Self.migrator
        let applied = try pool.read { try migrator.appliedIdentifiers($0) }
        guard !applied.isEmpty else { throw CatalogError.damagedCatalog(url) }
        guard applied == Set(migrator.migrations) else { throw CatalogError.incompatibleSchema }
        return Catalog(url: url, inspecting: pool)
    }

    private init(url: URL, inspecting pool: DatabasePool) {
        self.url = url
        self.dbPool = pool
        self.previews = PreviewStore(root: url.appending(path: "previews", directoryHint: .isDirectory))
    }

    /// Throws if there is no catalog at `url` that can be opened. `init` would take an
    /// empty or foreign database for a new catalog. Nothing is migrated here. Only the
    /// list of migrations is read, `CatalogBackup.problems` looks at everything.
    public static func check(_ url: URL) throws {
        guard exists(at: url) else { throw CatalogError.notACatalog(url) }
        // A backup that is about to take the database's place was checked when it was chosen.
        guard try !CatalogBackup.exists(CatalogBackup.stagedURL(of: url)) else { return }
        let access = try CatalogLock(url, exclusive: false)
        try withExtendedLifetime(access) {
            do {
                let known = try access.openReader(at: CatalogBackup.databaseURL(of: url)) { path in
                    try CatalogBackup.reader(path: path).read(migrator.appliedMigrations)
                }
                guard !known.isEmpty else { throw CatalogError.damagedCatalog(url) }
            } catch let error as DatabaseError
                where error.resultCode == .SQLITE_CORRUPT || error.resultCode == .SQLITE_NOTADB {
                throw CatalogError.damagedCatalog(url)
            }
        }
    }

    /// Makes an empty catalog. Whatever is at `url` already stays untouched.
    public static func create(at url: URL) throws {
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        } catch CocoaError.fileWriteFileExists {
            throw CatalogError.nameTaken(url.lastPathComponent)
        }
        _ = try Catalog(url: url)
    }

    init(url: URL, restoring backup: URL?) throws {
        let fileManager = FileManager.default
        let previewsURL = url.appending(path: "previews", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: previewsURL, withIntermediateDirectories: true)

        self.url = url
        self.previews = PreviewStore(root: previewsURL)
        let dbPath = url.appending(path: "catalog.sqlite", directoryHint: .notDirectory).path
        let access = try CatalogLock(url, exclusive: backup != nil)
        if let backup { try CatalogBackup.stageRestore(of: backup, catalogURL: url) }
        let isRestoring = try CatalogBackup.exists(CatalogBackup.stagedURL(of: url))
        if isRestoring {
            try access.lock(exclusive: true)
            try CatalogBackup.applyStagedRestore(catalogURL: url)
            try access.lock(exclusive: false)
        }

        self.dbPool = try Self.makePool(path: dbPath, access: access, readOnly: false)
        // A catalog that is about to change its schema is saved as it is.
        let pool = dbPool
        let isOutdated = try pool.read { db in
            try !Self.migrator.appliedIdentifiers(db).isEmpty && !Self.migrator.hasCompletedMigrations(db)
        }
        if isOutdated {
            _ = try CatalogBackup.write(pool, to: CatalogBackup.directory(of: url), label: "pre-migration")
        }
        try Self.migrator.migrate(dbPool)
        if isRestoring { try dbPool.write(SharedSettings.forgetCopy) }
    }

    private static func makePool(path: String, access: CatalogLock, readOnly: Bool) throws -> DatabasePool {
        var configuration = Configuration()
        configuration.readonly = readOnly
        configuration.prepareDatabase { [weak access] db in
            // The writer holds the lock while the pool can open new readers.
            guard let access else { throw CatalogError.catalogInUse }
            try access.holdUntilClose(of: db)
            // The search index's view and triggers call this function.
            db.add(function: SearchIndex.foldFunction)
        }
        return try withExtendedLifetime(access) {
            try DatabasePool(path: path, configuration: configuration)
        }
    }

    /// The newest step of the schema, e.g. for a bug report. Every open catalog has it.
    public static var schemaVersion: String { migrator.migrations.last ?? "" }

    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("v1-core") { db in
            try db.create(table: "volume") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("uuid", .text).notNull().unique()
                t.column("name", .text).notNull()
                t.column("lastSeenAt", .datetime).notNull()
            }

            try db.create(table: "folder") { t in
                t.autoIncrementedPrimaryKey("id")
                t.belongsTo("volume", onDelete: .cascade).notNull()
                t.column("path", .text).notNull()
                t.uniqueKey(["volumeId", "path"])
            }

            try db.create(table: "file") { t in
                t.autoIncrementedPrimaryKey("id")
                t.belongsTo("folder", onDelete: .cascade).notNull()
                t.column("name", .text).notNull()
                t.column("size", .integer).notNull()
                t.column("mtime", .datetime).notNull()
                t.column("partialHash", .text).notNull().indexed()
                t.uniqueKey(["folderId", "name"])
            }

            try db.create(table: "asset") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("uuid", .text).notNull().unique()
                t.belongsTo("file", onDelete: .cascade).notNull().unique()
                t.column("captureTime", .datetime).indexed()
                t.column("width", .integer)
                t.column("height", .integer)
                t.column("orientation", .integer).notNull().defaults(to: 1)
                t.column("rating", .integer).notNull().defaults(to: 0)
                t.column("flag", .integer).notNull().defaults(to: 0)
                t.column("importedAt", .datetime).notNull()
            }

            try db.create(table: "exif") { t in
                t.primaryKey("assetId", .integer)
                    .references("asset", onDelete: .cascade)
                t.column("cameraMake", .text)
                t.column("cameraModel", .text)
                t.column("lens", .text)
                t.column("iso", .integer)
                t.column("exposureTime", .double)
                t.column("fNumber", .double)
                t.column("focalLength", .double)
                t.column("gpsLatitude", .double)
                t.column("gpsLongitude", .double)
            }
        }

        migrator.registerMigration("v2-collections") { db in
            try db.create(table: "collection") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("kind", .text).notNull()
                t.column("name", .text).notNull()
                // The rule of a smart collection: a PhotoFilter as JSON.
                t.column("ruleJSON", .text)
                t.column("createdAt", .datetime).notNull()
            }
            // Which photos were put into which collection by hand.
            try db.create(table: "collectionAsset") { t in
                t.column("collectionId", .integer).notNull()
                    .references("collection", onDelete: .cascade)
                t.column("assetId", .integer).notNull()
                    .references("asset", onDelete: .cascade)
                t.column("addedAt", .datetime).notNull()
                t.primaryKey(["collectionId", "assetId"])
            }
            try db.create(index: "collectionAsset_on_assetId", on: "collectionAsset", columns: ["assetId"])
        }

        migrator.registerMigration("v3-keywords") { db in
            try db.create(table: "keyword") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull()
                // The name folded for comparison, see Keyword.fold.
                t.column("foldedName", .text).notNull().unique()
            }
            try db.create(table: "assetKeyword") { t in
                t.column("assetId", .integer).notNull()
                    .references("asset", onDelete: .cascade)
                t.column("keywordId", .integer).notNull()
                    .references("keyword", onDelete: .cascade)
                t.primaryKey(["assetId", "keywordId"])
            }
            try db.create(index: "assetKeyword_on_keywordId", on: "assetKeyword", columns: ["keywordId"])
        }

        migrator.registerMigration("v4-search") { db in
            try SearchIndex.create(db)
        }

        migrator.registerMigration("v5-previews") { db in
            // Previews that are still to be made, see PreviewRequest. Which previews
            // exist is not in the catalog: the files in `previews/` say so.
            try db.create(table: "previewRequest") { t in
                t.primaryKey("assetId", .integer)
                    .references("asset", onDelete: .cascade)
                // A PreviewLevel: 1 for standard, 2 for full size.
                t.column("level", .integer).notNull()
            }
        }

        migrator.registerMigration("v6-stacks") { db in
            try db.create(table: "stack") { t in
                t.autoIncrementedPrimaryKey("id")
                // The photo that stands for the stack while it is collapsed.
                t.column("coverAssetId", .integer).indexed().references("asset", onDelete: .setNull)
            }
            try db.alter(table: "asset") { t in
                t.add(column: "stackId", .integer).references("stack", onDelete: .setNull)
                t.add(column: "derivedFromId", .integer).references("asset", onDelete: .setNull)
            }
            // Without these every deleted photo would scan the table for its children.
            try db.create(index: "asset_on_stackId", on: "asset", columns: ["stackId"])
            try db.create(index: "asset_on_derivedFromId", on: "asset", columns: ["derivedFromId"])
            try PhotoStack.createTriggers(db)
        }

        migrator.registerMigration("v7-external") { db in
            try db.create(table: "externalDeveloper") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull()
                t.column("appPath", .text).notNull()
                // Where the app writes its results, see ExternalDeveloper.OutputKind.
                t.column("outputKind", .text).notNull()
                t.column("outputPath", .text).notNull()
                t.column("resultTypes", .text).notNull()
            }
            // Originals that were handed to a developer and whose result is awaited.
            try db.create(table: "externalHandoff") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("assetId", .integer).notNull().references("asset", onDelete: .cascade)
                t.column("developerId", .integer).notNull()
                    .references("externalDeveloper", onDelete: .cascade)
                t.column("sentAt", .datetime).notNull()
                // Set when the first result has come in.
                t.column("collectedAt", .datetime)
                t.uniqueKey(["assetId", "developerId"])
            }
            try db.create(index: "externalHandoff_on_developerId", on: "externalHandoff", columns: ["developerId"])
            // Things the catalog remembers about itself, e.g. that it was looked for PureRAW.
            try db.create(table: "setting") { t in
                t.primaryKey("key", .text)
                t.column("value", .text).notNull()
            }
        }

        migrator.registerMigration("v8-develop") { db in
            // The develop settings of a photo, see `Edit`.
            try db.create(table: "edit") { t in
                t.column("assetId", .integer).primaryKey().references("asset", onDelete: .cascade)
                t.column("settingsJSON", .text).notNull()
                t.column("isNeutral", .boolean).notNull().defaults(to: false)
                t.column("updatedAt", .datetime).notNull()
                // The `updatedAt` the thumbnail and previews were last made for.
                t.column("renderedAt", .datetime)
            }
            try db.create(table: "developPreset") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull()
                t.column("foldedName", .text).notNull().unique()
                t.column("settingsJSON", .text).notNull()
            }
        }

        migrator.registerMigration("v9-sidecars") { db in
            try SidecarQueue.create(db)
        }

        migrator.registerMigration("v10-analysis") { db in
            // What looking at a photo's thumbnail found, see `PhotoAnalysis`.
            try db.create(table: "analysis") { t in
                t.column("assetId", .integer).primaryKey().references("asset", onDelete: .cascade)
                t.column("featurePrint", .blob)
                t.column("faceCount", .integer).notNull().defaults(to: 0)
            }
        }

        migrator.registerMigration("v11-keyword-tree") { db in
            // The keyword a keyword sits under, see `Keyword.setParent`. Names stay
            // unique in the whole catalog: a keyword has one place in the tree.
            try db.alter(table: "keyword") { t in
                t.add(column: "parentId", .integer).references("keyword", onDelete: .setNull)
            }
            try db.create(index: "keyword_on_parentId", on: "keyword", columns: ["parentId"])
        }

        migrator.registerMigration("v12-people") { db in
            try People.create(db)
        }

        migrator.registerMigration("v13-captions") { db in
            try Captions.create(db)
        }

        migrator.registerMigration("v14-sidecar-revisions") { db in
            try SidecarQueue.addRevisions(db)
        }

        migrator.registerMigration("v15-sidecar-regions") { db in
            try SidecarQueue.trackRegionChanges(db)
        }

        migrator.registerMigration("v16-color-labels") { db in
            try db.execute(sql: """
                ALTER TABLE asset ADD COLUMN colorLabel INTEGER NOT NULL DEFAULT 0
                CHECK (colorLabel BETWEEN 0 AND 5)
                """)
        }

        migrator.registerMigration("v17-image-editors") { db in
            // What the app gets from Folio, see ExternalDeveloper.Input.
            try db.alter(table: "externalDeveloper") { t in
                t.add(column: "input", .text).notNull().defaults(to: "original")
            }
            // TIFFs written for an image editor, which saves into them, see EditedCopy.
            try db.create(table: "editedCopy") { t in
                t.column("assetId", .integer).primaryKey().references("asset", onDelete: .cascade)
            }
        }

        migrator.registerMigration("v18-collection-groups") { db in
            try CollectionGroup.createTable(db)
        }

        migrator.registerMigration("v19-search-keywords-above") { db in
            try SearchIndex.addKeywordsAbove(db)
        }

        migrator.registerMigration("v20-excluded-files") { db in
            try ExcludedFile.createTable(db)
        }

        migrator.registerMigration("v21-places-without-reception") { db in
            // 0°/0° is what a camera writes without GPS reception. The import leaves it
            // out by now, but it does not read unchanged files again.
            try db.execute(sql: """
                UPDATE exif SET gpsLatitude = NULL, gpsLongitude = NULL
                WHERE gpsLatitude = 0 AND gpsLongitude = 0
                """)
        }

        migrator.registerMigration("v22-damaged-files") { db in
            try DamagedFiles.addColumn(db)
        }

        return migrator
    }
}

// MARK: - Write helpers used by the importer

extension Volume {
    /// Returns the id of the volume with this UUID, creating the row if needed.
    public static func findOrCreate(_ db: Database, uuid: String, name: String) throws -> Int64 {
        if var existing = try Volume.filter(Column("uuid") == uuid).fetchOne(db) {
            existing.name = name
            existing.lastSeenAt = .now
            try existing.update(db)
            if let id = existing.id { return id }
        }
        var volume = Volume(uuid: uuid, name: name)
        try volume.insert(db)
        guard let id = volume.id else { throw CatalogError.missingRowID("volume") }
        return id
    }
}

extension Folder {
    /// Returns the id of the folder at this path, creating the row if needed.
    public static func findOrCreate(_ db: Database, volumeId: Int64, path: String) throws -> Int64 {
        let request = Folder.filter(Column("volumeId") == volumeId && Column("path") == path)
        if let id = try request.fetchOne(db)?.id {
            return id
        }
        var folder = Folder(volumeId: volumeId, path: path)
        try folder.insert(db)
        guard let id = folder.id else { throw CatalogError.missingRowID("folder") }
        return id
    }
}

public enum CatalogError: Error, LocalizedError {
    case missingRowID(String)
    case notAManualCollection(Int64)
    case damagedBackup(String)
    case restricted
    case missingLock
    case incompatibleSchema
    case catalogInUse
    case notACatalog(URL)
    case damagedCatalog(URL)
    case nameTaken(String)

    public var errorDescription: String? {
        switch self {
        case .notAManualCollection(let id):
            L10n.text(
                "Sammlung \(id) nimmt keine einzelnen Fotos auf.",
                en: "Collection \(id) does not take single photos."
            )
        case .restricted:
            L10n.text(
                "Eingeschränkter Katalog. Vertraue ihm in Folio oder verwende für diesen Aufruf --trust-catalog.",
                en: "Restricted catalog. Trust it in Folio or use --trust-catalog for this invocation.")
        case .missingLock:
            L10n.text(
                "Die Sperrdatei fehlt. Öffne den Katalog zuerst in Folio.",
                en: "The lock file is missing. Open the catalog in Folio first.")
        case .incompatibleSchema:
            L10n.text(
                "Das Katalog-Schema passt nicht zu dieser Version. Öffne den Katalog mit einer passenden Folio-Version.",
                en: "The catalog schema does not match this version. Open the catalog in a compatible version of Folio.")
        case .catalogInUse:
            L10n.text(
                "Der Katalog ist geöffnet. Schließe Folio und folio-cli vor der Wiederherstellung.",
                en: "The catalog is in use. Close Folio and folio-cli before restoring."
            )
        case .notACatalog(let url):
            L10n.text(
                "Hier liegt kein Folio-Katalog: \(url.path)",
                en: "There is no Folio catalog here: \(url.path)")
        case .damagedCatalog(let url):
            L10n.text(
                "„\(url.deletingPathExtension().lastPathComponent)“ ist beschädigt oder kein Folio-Katalog. Wie du ein Backup zurückholst, steht im Handbuch in Abschnitt 14.",
                en: "“\(url.deletingPathExtension().lastPathComponent)” is damaged or not a Folio catalog. Section 14 of the manual explains how to restore a backup.")
        case .nameTaken(let name):
            L10n.text(
                "„\(name)“ gibt es an diesem Ort schon. Wähle einen anderen Namen oder öffne den Katalog.",
                en: "“\(name)” already exists in this place. Choose another name or open the catalog.")
        case .damagedBackup(let problem):
            L10n.text("Das Backup ist beschädigt: \(problem)", en: "The backup is damaged: \(problem)")
        case .missingRowID(let table):
            L10n.text("Neue Zeile in \(table) hat keine ID.", en: "New row in \(table) has no ID.")
        }
    }
}
