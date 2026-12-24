import CryptoKit
import FolioCore
import Foundation
import GRDB

/// What belongs to this Mac rather than to one catalog: the develop presets and the
/// external developers, see `SharedDevelopers.swift`.
///
/// Every catalog keeps a copy of the list in its own tables. The copy goes into the
/// catalog's backups, travels with the catalog to another Mac, serves Folio 0.10.1 and
/// earlier, and brings the list back if this file is lost.
public final class SharedSettings: Sendable {
    public let database: DatabaseQueue
    /// Tells this list from the one of another Mac, or from one that was lost.
    let id: String

    /// The setting in which a catalog notes which list its copy came from, and what it held.
    static let copyKey = "presets.copy"

    /// `~/Library/Application Support/Folio/Shared.sqlite`
    public static var defaultURL: URL {
        URL.applicationSupportDirectory
            .appending(path: "Folio", directoryHint: .isDirectory)
            .appending(path: "Shared.sqlite", directoryHint: .notDirectory)
    }

    /// Opens the list, or makes an empty one. A damaged file is set aside: the catalogs
    /// bring their copies into the new list as they are opened.
    public init(url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        do {
            database = try Self.open(url)
        } catch let error as DatabaseError
            where error.resultCode == .SQLITE_CORRUPT || error.resultCode == .SQLITE_NOTADB
        {
            try Self.setAside(url)
            database = try Self.open(url)
        }
        id = try database.read { db in try CatalogSetting.value(db, key: "id") ?? "" }
    }

    private static func open(_ url: URL) throws -> DatabaseQueue {
        var configuration = Configuration()
        // Another Folio with another catalog may be writing.
        configuration.busyMode = .timeout(5)
        let database = try DatabaseQueue(path: url.path, configuration: configuration)

        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1-presets") { db in
            // Both tables are as in the catalog, so `CatalogSetting` and `DevelopPreset`
            // work on either.
            try db.create(table: "setting") { t in
                t.primaryKey("key", .text)
                t.column("value", .text).notNull()
            }
            try db.create(table: "developPreset") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull()
                t.column("foldedName", .text).notNull().unique()
                t.column("settingsJSON", .text).notNull()
            }
            try CatalogSetting.set(db, key: "id", value: UUID().uuidString)
        }
        migrator.registerMigration("v2-developers") { db in
            // As `externalDeveloper` in the catalog, but with an id that is the same everywhere.
            try db.create(table: "developer") { t in
                t.primaryKey("uuid", .text)
                t.column("name", .text).notNull()
                t.column("appPath", .text).notNull()
                t.column("outputKind", .text).notNull()
                t.column("outputPath", .text).notNull()
                t.column("resultTypes", .text).notNull()
            }
        }
        migrator.registerMigration("v3-image-editors") { db in
            try db.alter(table: "developer") { t in
                t.add(column: "input", .text).notNull().defaults(to: "original")
            }
        }
        try migrator.migrate(database)
        return database
    }

    /// Its journal goes along, so SQLite never applies it to the new file.
    private static func setAside(_ url: URL) throws {
        let suffix = ".damaged-\(UUID().uuidString)"
        let journal = URL(filePath: url.path + "-journal")
        if FileManager.default.fileExists(atPath: journal.path) {
            try FileManager.default.moveItem(at: journal, to: URL(filePath: journal.path + suffix))
        }
        try FileManager.default.moveItem(at: url, to: URL(filePath: url.path + suffix))
    }

    /// Brings the list and a catalog together when the catalog is opened. If the catalog's
    /// presets are just what this list put there, the list counts and replaces the copy.
    /// Otherwise its presets came from elsewhere (an earlier Folio, another Mac, a
    /// backup), and those the list lacks are added to it.
    public func join(_ catalog: Catalog) throws {
        let (presets, mark) = try catalog.dbPool.read { db in
            (try DevelopPreset.fetchAll(db), try CatalogSetting.value(db, key: Self.copyKey))
        }
        if !presets.isEmpty, mark != self.mark(for: presets) {
            try database.write { db in
                for preset in presets { try Self.add(preset, to: db) }
            }
        }
        try copy(to: catalog)
        try syncDevelopers(with: catalog)
    }

    /// Makes the catalog's presets the same as the list.
    public func copy(to catalog: Catalog) throws {
        let presets = try database.read(DevelopPreset.fetchAll)
        let mark = mark(for: presets)
        let isCurrent = try catalog.dbPool.read { db in
            try CatalogSetting.value(db, key: Self.copyKey) == mark
                && self.mark(for: DevelopPreset.fetchAll(db)) == mark
        }
        guard !isCurrent else { return }
        try catalog.dbPool.write { db in
            try DevelopPreset.deleteAll(db)
            for var preset in presets {
                preset.id = nil
                try preset.insert(db)
            }
            try CatalogSetting.set(db, key: Self.copyKey, value: mark)
        }
    }

    /// Has the next `join` add the catalog's presets instead of replacing them: those of
    /// a restored backup are wanted back.
    static func forgetCopy(_ db: Database) throws {
        try db.execute(sql: "DELETE FROM setting WHERE key = ?", arguments: [copyKey])
    }

    /// Adds a preset unless the list has it. If another one goes by its name, both stay,
    /// and the new one gets a number. Adding the same preset again changes nothing.
    private static func add(_ preset: DevelopPreset, to db: Database) throws {
        var number = 1
        while true {
            let name = number == 1 ? preset.name : "\(preset.name) \(number)"
            let folded = Keyword.fold(name)
            guard let existing = try DevelopPreset.filter(Column("foldedName") == folded).fetchOne(db) else {
                var new = DevelopPreset(id: nil, name: name, foldedName: folded, settingsJSON: preset.settingsJSON)
                try new.insert(db)
                return
            }
            if existing.settingsJSON == preset.settingsJSON { return }
            number += 1
        }
    }

    private func mark(for presets: [DevelopPreset]) -> String {
        var hash = SHA256()
        for text in presets.flatMap({ [$0.name, $0.settingsJSON] }) {
            // The length first, so no two lists read the same.
            hash.update(data: Data("\(text.utf8.count):\(text)".utf8))
        }
        return id + " " + hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
