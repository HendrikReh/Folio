import Darwin
import FolioCore
import Foundation
import GRDB
import SQLite3

/// Normal app and CLI sessions share this lock while their SQLite connections are open.
/// Installation needs the only handle, including in the same process.
final class CatalogLock: Sendable {
    private let descriptor: Int32

    init(_ url: URL, exclusive: Bool, readOnly: Bool = false) throws {
        let mode = readOnly ? O_RDONLY : O_RDWR | O_CREAT
        let fd = open(url.appending(path: ".catalog.lock").path, mode | O_CLOEXEC | O_NOFOLLOW, 0o600)
        if fd < 0 && readOnly && errno == ENOENT { throw CatalogError.missingLock }
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        descriptor = fd
        try lock(exclusive: exclusive)
    }

    func lock(exclusive: Bool) throws {
        while flock(descriptor, (exclusive ? LOCK_EX : LOCK_SH) | LOCK_NB) != 0 {
            let code = errno
            if code == EINTR { continue }
            if code == EWOULDBLOCK { throw CatalogError.catalogInUse }
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
    }

    /// After another SQLite client checkpoints and removes the WAL, macOS
    /// SQLite can refuse a read-only open. Only retry as immutable while this
    /// process excludes all other Folio connections and there is no journal
    /// to replay. A returned pool retains the lock on each connection.
    func openReader<T>(at url: URL, _ open: (String) throws -> T) throws -> T {
        do {
            return try open(url.path)
        } catch let error as DatabaseError where error.resultCode == .SQLITE_CANTOPEN {
            try lock(exclusive: true)
            for suffix in ["-wal", "-shm", "-journal"] {
                if try CatalogBackup.exists(URL(filePath: url.path + suffix)) { throw error }
            }
            guard try CatalogBackup.isRegularFile(url) else { throw error }
            let uri = url.appending(queryItems: [URLQueryItem(name: "immutable", value: "1")])
            return try open(uri.absoluteString)
        }
    }

    /// Keep a reference on each SQLite handle, including readers that outlive
    /// the writer. GRDB's configuration can survive connection close on a queue.
    func holdUntilClose(of db: Database) throws {
        // sqlite3_set_clientdata requires macOS 26. On macOS 15 a private
        // function gives us the same connection-owned destructor. SQLite
        // calls it even if registration fails.
        let result = sqlite3_create_function_v2(
            db.sqliteConnection, "_folio_catalog_lock", 0, SQLITE_UTF8 | SQLITE_DIRECTONLY,
            Unmanaged.passRetained(self).toOpaque(),
            { context, _, _ in sqlite3_result_null(context) }, nil, nil,
            { pointer in Unmanaged<CatalogLock>.fromOpaque(pointer!).release() })
        guard result == SQLITE_OK else {
            throw DatabaseError(resultCode: ResultCode(rawValue: result), message: db.lastErrorMessage)
        }
    }

    /// Closing alone is not enough: a program being started holds a copy of the
    /// descriptor until `O_CLOEXEC` closes it, and with it the lock.
    deinit {
        flock(descriptor, LOCK_UN)
        close(descriptor)
    }
}

extension CatalogBackup {
    static func stagedURL(of catalogURL: URL) -> URL {
        catalogURL.appending(path: "catalog.restore.sqlite", directoryHint: .notDirectory)
    }

    static func reader(path: String) throws -> DatabaseQueue {
        var configuration = Configuration()
        configuration.readonly = true
        configuration.prepareDatabase { db in db.add(function: SearchIndex.foldFunction) }
        return try DatabaseQueue(path: path, configuration: configuration)
    }

    /// Check the backup on a fresh connection. A pool reader can have stale
    /// FTS5 state if another connection has written to the index since its search.
    public static func problems(inDatabaseAt url: URL) throws -> [String] {
        try reader(path: url.path).read { db in try problems(db) }
    }

    public static func problems(of catalog: Catalog) throws -> [String] {
        try withExtendedLifetime(catalog) {
            try reader(path: catalog.dbPool.path).read { db in try problems(db) }
        }
    }

    public static func problems(_ db: Database) throws -> [String] {
        let rows = try String.fetchAll(db, sql: "PRAGMA integrity_check")
        guard rows == ["ok"] else { return rows }
        let migrator = Catalog.migrator
        let applied = try migrator.appliedIdentifiers(db)
        // GRDB compares the actual schema against a temporary catalog migrated
        // to the same version. Require a nonempty, uninterrupted history too.
        guard !applied.isEmpty, try migrator.completedMigrations(db).count == applied.count,
            try !migrator.hasSchemaChanges(db)
        else {
            return [L10n.text("Kein unterstützter Folio-Katalog.", en: "Not a supported Folio catalog.")]
        }
        guard try Row.fetchOne(db, sql: "PRAGMA foreign_key_check") == nil else {
            return [L10n.text("Ungültige Verweise im Katalog.", en: "Broken references in the catalog.")]
        }
        return []
    }

    private static func verify(_ url: URL) throws {
        guard try isRegularFile(url) else { throw CocoaError(.fileReadUnknown) }
        if let first = try problems(inDatabaseAt: url).first { throw CatalogError.damagedBackup(first) }
    }

    /// SQLite's backup API includes committed WAL frames. Finish in rollback
    /// mode so the snapshot stands alone, then verify the exact file to publish.
    private static func snapshot(of source: URL, at destination: URL) throws {
        let output = try DatabaseQueue(path: destination.path)
        try reader(path: source.path).backup(to: output)
        try finishJournal(output)
        try verify(destination)
    }

    private static func finishJournal(_ queue: DatabaseQueue) throws {
        let mode = try queue.writeWithoutTransaction { db in
            try String.fetchOne(db, sql: "PRAGMA journal_mode=DELETE")
        }
        guard mode == "delete" else { throw CatalogError.catalogInUse }
        try queue.close()
    }

    /// The app stages while its pool is still open. Only a complete, verified
    /// copy gets the restore name. Do not silently replace another pending choice.
    public static func stageRestore(of backup: URL, catalogURL: URL) throws {
        let temporary = catalogURL.appending(path: ".restore-\(UUID().uuidString).partial")
        defer { unlink(temporary.path) }
        try snapshot(of: backup, at: temporary)
        if renamex_np(temporary.path, stagedURL(of: catalogURL).path, UInt32(RENAME_EXCL)) != 0 {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    /// The CLI takes the exclusive lock before staging so a refused request
    /// cannot unexpectedly run when another session eventually closes.
    public static func restore(of backup: URL, catalogURL: URL) throws -> Catalog {
        try Catalog(url: catalogURL, restoring: backup)
    }

    /// Under the exclusive package lock. The staged file is the pending
    /// operation. An interruption before the single atomic rename leaves both
    /// the old database and the request in place, so the next open can retry.
    static func applyStagedRestore(catalogURL: URL, beforeInstall: () throws -> Void = {}) throws {
        let staged = stagedURL(of: catalogURL)
        try verify(staged)
        var previous: URL?
        let database = databaseURL(of: catalogURL)
        if try exists(database) {
            guard try isRegularFile(database) else { throw CocoaError(.fileReadUnknown) }
            let folder = try managedDirectory(in: directory(of: catalogURL), for: catalogURL, create: true)
            // Even a read-only SQLite connection may rebuild the shared-memory
            // index. Capture the old file set before opening it. APFS can clone
            // the files here because the recovery folder is in the package.
            let recovery = try preserveFileSet(database, in: folder)
            defer {
                for file in [database] + journals(of: database) {
                    unlink(recovery.appending(path: file.lastPathComponent).path)
                }
                rmdir(recovery.path)
            }
            do {
                previous = try publish(in: folder, stem: "catalog-replaced-\(Int(Date.now.timeIntervalSince1970))") { file in
                    try snapshot(of: database, at: file)
                }
                // Refuse to replace a busy database. Let SQLite checkpoint the
                // WAL and close the file set, never discard a healthy journal.
                try finishJournal(DatabaseQueue(path: database.path))
            } catch let error as DatabaseError where error.resultCode == .SQLITE_CORRUPT || error.resultCode == .SQLITE_NOTADB {
                try keepRecovery(recovery, for: database)
            } catch CatalogError.damagedBackup {
                try keepRecovery(recovery, for: database)
            }
        }
        // A leftover journal must never be replayed against the new database.
        for file in journals(of: database) where try exists(file) {
            // macOS may retain the shared-memory index after switching to
            // rollback mode. It is disposable once the WAL itself is gone.
            guard file.path.hasSuffix("-shm"), try isRegularFile(file), unlink(file.path) == 0 else {
                throw CatalogError.catalogInUse
            }
        }
        try beforeInstall()
        try reconcilePreviews(in: catalogURL, previous: previous, staged: staged)
        guard rename(staged.path, database.path) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    private static func journals(of database: URL) -> [URL] {
        ["-wal", "-shm", "-journal"].map { URL(filePath: database.path + $0) }
    }

    private static func preserveFileSet(_ database: URL, in folder: URL) throws -> URL {
        let recovery = folder.appending(path: ".recovery-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: recovery, withIntermediateDirectories: false)
        for file in [database] + journals(of: database) where try exists(file) {
            guard try isRegularFile(file) else { throw CocoaError(.fileReadUnknown) }
            try FileManager.default.copyItem(at: file, to: recovery.appending(path: file.lastPathComponent))
        }
        return recovery
    }

    /// Keep a corrupt catalog's complete file set outside retention for manual
    /// recovery before detaching even one journal. I/O errors and lock conflicts
    /// are never treated as corruption.
    private static func keepRecovery(_ recovery: URL, for database: URL) throws {
        let destination = recovery.deletingLastPathComponent().appending(path: String(recovery.lastPathComponent.dropFirst()))
        try FileManager.default.moveItem(at: recovery, to: destination)
        for file in journals(of: database) where try exists(file) {
            guard unlink(file.path) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        }
    }
}
