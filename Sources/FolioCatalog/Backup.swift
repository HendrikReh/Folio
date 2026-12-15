import FolioCore
import Foundation
import GRDB

/// Copies of the catalog database: written on request, before a migration and, if
/// the user wants it, when the app quits. Previews are not part of a backup, they
/// can be made again.
public enum CatalogBackup {
    public struct Entry: Sendable, Hashable, Identifiable {
        public var url: URL
        public var date: Date
        public var bytes: Int64
        public var id: URL { url }
    }

    /// `<catalog>.folio/backups`
    public static func directory(of catalogURL: URL) -> URL {
        catalogURL.appending(path: "backups", directoryHint: .isDirectory)
    }

    static func databaseURL(of catalogURL: URL) -> URL {
        catalogURL.appending(path: "catalog.sqlite", directoryHint: .notDirectory)
    }

    static func stagedURL(of catalogURL: URL) -> URL {
        catalogURL.appending(path: "catalog.restore.sqlite", directoryHint: .notDirectory)
    }

    /// Writes a consistent copy of the database into `directory` and returns its place.
    @discardableResult
    public static func write(_ dbPool: DatabasePool, to directory: URL, label: String? = nil, now: Date = .now) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stem = "catalog-" + formatter.string(from: now) + (label.map { "-" + $0 } ?? "")
        var url = directory.appending(path: stem + ".sqlite", directoryHint: .notDirectory)
        var counter = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appending(path: "\(stem)-\(counter).sqlite", directoryHint: .notDirectory)
            counter += 1
        }
        let path = url.path
        try dbPool.writeWithoutTransaction { db in
            try db.execute(sql: "VACUUM INTO ?", arguments: [path])
        }
        return url
    }

    @discardableResult
    public static func create(_ catalog: Catalog, in directory: URL? = nil) throws -> URL {
        try write(catalog.dbPool, to: directory ?? self.directory(of: catalog.url))
    }

    /// The backups in a folder, newest first.
    public static func list(in directory: URL) -> [Entry] {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys)) ?? []
        return files
            .filter { $0.pathExtension == "sqlite" && $0.lastPathComponent.hasPrefix("catalog-") }
            .compactMap { url in
                let values = try? url.resourceValues(forKeys: Set(keys))
                return Entry(
                    url: url, date: values?.contentModificationDate ?? .distantPast, bytes: Int64(values?.fileSize ?? 0))
            }
            .sorted { $0.date > $1.date }
    }

    /// Deletes all but the newest `keep` backups. Returns how many went.
    @discardableResult
    public static func prune(in directory: URL, keep: Int) -> Int {
        let surplus = list(in: directory).dropFirst(max(keep, 1))
        return surplus.reduce(0) { $0 + ((try? FileManager.default.removeItem(at: $1.url)) != nil ? 1 : 0) }
    }

    /// SQLite's own check of a database file. Empty means it is sound.
    public static func problems(inDatabaseAt url: URL) throws -> [String] {
        var configuration = Configuration()
        configuration.readonly = true
        let queue = try DatabaseQueue(path: url.path, configuration: configuration)
        return try queue.read { db in try problems(db) }
    }

    /// SQLite's own check of the catalog, on a connection of its own. A connection
    /// that has read the search index keeps part of it in memory, and once another
    /// connection has written to the index, the check on the first one reports
    /// `fts5: checksum mismatch` for a sound catalog. The pool's readers serve the
    /// searches and its writer imports, so the check must not run on one of them.
    public static func problems(of catalog: Catalog) throws -> [String] {
        try problems(inDatabaseAt: databaseURL(of: catalog.url))
    }

    public static func problems(_ db: Database) throws -> [String] {
        let rows = try String.fetchAll(db, sql: "PRAGMA integrity_check")
        return rows == ["ok"] ? [] : rows
    }

    /// Notes a backup to go back to. It takes the catalog's place when the catalog
    /// is opened the next time; the database that was there moves to the backups.
    public static func stageRestore(of backup: URL, catalogURL: URL) throws {
        let problems = try problems(inDatabaseAt: backup)
        guard problems.isEmpty else { throw CatalogError.damagedBackup(problems.first ?? "") }
        let staged = stagedURL(of: catalogURL)
        try? FileManager.default.removeItem(at: staged)
        try FileManager.default.copyItem(at: backup, to: staged)
    }

    static func applyStagedRestore(catalogURL: URL) throws {
        let fileManager = FileManager.default
        let staged = stagedURL(of: catalogURL)
        guard fileManager.fileExists(atPath: staged.path) else { return }
        let database = databaseURL(of: catalogURL)
        if fileManager.fileExists(atPath: database.path) {
            let directory = directory(of: catalogURL)
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let stamp = Int(Date.now.timeIntervalSince1970)
            try fileManager.moveItem(
                at: database, to: directory.appending(path: "catalog-replaced-\(stamp).sqlite", directoryHint: .notDirectory))
        }
        // The write-ahead log belongs to the database that just moved away.
        for suffix in ["-wal", "-shm"] {
            try? fileManager.removeItem(atPath: database.path + suffix)
        }
        try fileManager.moveItem(at: staged, to: database)
    }
}
