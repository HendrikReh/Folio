import Darwin
import Foundation
import GRDB
import Testing

@testable import FolioCatalog

@Suite struct BackupTests {
    let url: URL

    init() {
        url = FileManager.default.temporaryDirectory
            .appending(path: "folio-backup-\(UUID().uuidString).folio", directoryHint: .isDirectory)
    }

    private func volumeNames(_ catalog: Catalog) throws -> [String] {
        try catalog.dbPool.read { db in try String.fetchAll(db, sql: "SELECT name FROM volume ORDER BY name") }
    }

    @Test func aBackupIsASoundCopyOfTheCatalog() throws {
        let catalog = try Catalog(url: url)
        _ = try catalog.dbPool.write { db in try Volume.findOrCreate(db, uuid: "VOL-1", name: "Fotos") }

        let backup = try CatalogBackup.create(catalog)

        #expect(backup.deletingLastPathComponent().deletingLastPathComponent() == CatalogBackup.directory(of: url))
        #expect(try CatalogBackup.problems(inDatabaseAt: backup).isEmpty)
        let names = try DatabaseQueue(path: backup.path).read { db in
            try String.fetchAll(db, sql: "SELECT name FROM volume")
        }
        #expect(names == ["Fotos"])
        #expect(CatalogBackup.list(in: CatalogBackup.directory(of: url)).map(\.url.lastPathComponent)
            == [backup.lastPathComponent])
    }

    @Test func theCatalogItselfPassesTheCheck() throws {
        let catalog = try Catalog(url: url)
        #expect(try CatalogBackup.problems(of: catalog).isEmpty)
    }

    /// A connection that has read the search index keeps part of it in memory. Once
    /// another connection writes to the index, SQLite's check on the first one reports
    /// `fts5: checksum mismatch` for a sound catalog: a pool reader that served a
    /// search, then an import through the writer, or folio-cli importing while the app
    /// is open. The check therefore opens a connection of its own.
    @Test func theCheckFindsNothingAfterAnotherConnectionWroteToTheSearchIndex() throws {
        let catalog = try Catalog(url: url)
        try catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "VOL-1", name: "Fotos")
            let folderId = try Folder.findOrCreate(db, volumeId: volumeId, path: "Reisen")
            try SearchTests.add(db, "IMG_0001.CR2", folder: folderId, make: "Canon", camera: "Canon EOS-1D X", lens: nil)
        }
        var filter = PhotoFilter()
        filter.text = "canon"
        #expect(try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db, filter: filter) }.count == 1)

        // Another catalog object has connections of its own, as folio-cli has.
        let other = try Catalog(url: url)
        try other.dbPool.write { db in
            let folderId = try #require(try Int64.fetchOne(db, sql: "SELECT id FROM folder"))
            try SearchTests.add(db, "IMG_0002.CR2", folder: folderId, make: "Canon", camera: "Canon EOS-1D X", lens: nil)
        }
        try catalog.dbPool.write { db in
            let folderId = try #require(try Int64.fetchOne(db, sql: "SELECT id FROM folder"))
            try SearchTests.add(db, "IMG_0003.CR2", folder: folderId, make: "Canon", camera: "Canon EOS-1D X", lens: nil)
        }

        #expect(try CatalogBackup.problems(of: catalog).isEmpty)
        #expect(try CatalogBackup.problems(of: other).isEmpty)
        #expect(try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db, filter: filter) }.count == 3)
    }

    @Test func aFileThatIsNoDatabaseFailsTheCheckAndCannotBeRestored() throws {
        _ = try Catalog(url: url)
        let broken = url.appending(path: "kaputt.sqlite")
        try Data(repeating: 0x41, count: 4096).write(to: broken)

        #expect(throws: (any Error).self) { try CatalogBackup.stageRestore(of: broken, catalogURL: url) }
        #expect(!FileManager.default.fileExists(atPath: CatalogBackup.stagedURL(of: url).path))
    }

    @Test func pruningKeepsTheNewestBackups() throws {
        let catalog = try Catalog(url: url)
        let directory = CatalogBackup.directory(of: url)
        var written: [URL] = []
        for offset in 0..<4 {
            let backup = try CatalogBackup.write(
                catalog.dbPool, to: directory, now: Date(timeIntervalSince1970: 1_700_000_000 + Double(offset) * 60))
            written.append(backup)
        }

        let removed = CatalogBackup.prune(in: directory, keep: 2)

        #expect(removed == 2)
        #expect(CatalogBackup.list(in: directory).map(\.url.lastPathComponent)
            == [written[3].lastPathComponent, written[2].lastPathComponent])
    }

    @Test func aStagedBackupTakesTheCatalogsPlaceOnTheNextOpen() throws {
        let backup: URL
        do {
            let catalog = try Catalog(url: url)
            _ = try catalog.dbPool.write { db in try Volume.findOrCreate(db, uuid: "VOL-1", name: "Alt") }
            backup = try CatalogBackup.create(catalog)
            _ = try catalog.dbPool.write { db in try Volume.findOrCreate(db, uuid: "VOL-2", name: "Neu") }
            #expect(try volumeNames(catalog) == ["Alt", "Neu"])
            try CatalogBackup.stageRestore(of: backup, catalogURL: url)
            // Nothing changes while the catalog is open.
            #expect(try volumeNames(catalog) == ["Alt", "Neu"])
        }

        let reopened = try Catalog(url: url)

        #expect(try volumeNames(reopened) == ["Alt"])
        #expect(!FileManager.default.fileExists(atPath: CatalogBackup.stagedURL(of: url).path))
        // The database that was replaced is kept next to the backups.
        let kept = CatalogBackup.list(in: CatalogBackup.directory(of: url)).map(\.url.lastPathComponent)
        #expect(kept.contains { $0.hasPrefix("catalog-replaced-") })
        #expect(kept.contains(backup.lastPathComponent))
    }

    @Test("BAK-7 · Backup precedes migration")
    func aCatalogWithAnOlderSchemaIsBackedUpBeforeItMigrates() throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        let queue = try DatabaseQueue(path: CatalogBackup.databaseURL(of: url).path)
        try Catalog.migrator.migrate(queue, upTo: "v1-core")
        _ = try queue.write { db in try Volume.findOrCreate(db, uuid: "VOL-1", name: "Fotos") }
        try queue.close()
        #expect(CatalogBackup.list(in: CatalogBackup.directory(of: url)).isEmpty)

        let reopened = try Catalog(url: url)

        let backups = CatalogBackup.list(in: CatalogBackup.directory(of: url))
        #expect(backups.count == 1)
        let old = try #require(backups.first?.url)
        #expect(old.lastPathComponent.hasSuffix("-pre-migration.sqlite"))
        let snapshot = try CatalogBackup.reader(path: old.path)
        #expect(try snapshot.read(Catalog.migrator.appliedMigrations) == ["v1-core"])
        #expect(try snapshot.read { db in try String.fetchAll(db, sql: "SELECT name FROM volume") } == ["Fotos"])
        #expect(try volumeNames(reopened) == ["Fotos"])
        #expect(try CatalogBackup.problems(inDatabaseAt: old).isEmpty)
        #expect(try reopened.dbPool.read { db in try SidecarQueue.pendingCount(db) } == 0)
    }

    @Test func sharedDestinationsOnlyPruneRecordedFilesOfOneCatalog() throws {
        let first = try Catalog(url: url)
        let other = try Catalog(url: url.appending(path: "other.folio"))
        let shared = url.appending(path: "shared", directoryHint: .isDirectory)
        let original = try CatalogBackup.create(first, in: shared)
        let folder = original.deletingLastPathComponent()
        let otherFile = try CatalogBackup.create(other, in: shared)
        #expect(folder != otherFile.deletingLastPathComponent())

        let manager = FileManager.default
        let unrelated = shared.appending(path: "catalog-other.sqlite")
        let unrecorded = folder.appending(path: "catalog-20000101-000000.sqlite")
        let matchingFolder = folder.appending(path: "catalog-dir.sqlite")
        let contents = matchingFolder.appending(path: "other")
        let partial = folder.appending(path: ".unfinished.partial")
        try manager.createDirectory(at: matchingFolder, withIntermediateDirectories: false)
        for file in [unrelated, unrecorded, contents, partial] {
            try Data("unrelated".utf8).write(to: file)
        }

        // Even a previously owned path is no longer ours after replacement.
        try Data("changed".utf8).write(to: original, options: .atomic)
        let symlink = try CatalogBackup.create(first, in: shared)
        try manager.removeItem(at: symlink)
        try manager.createSymbolicLink(at: symlink, withDestinationURL: otherFile)
        let old = try CatalogBackup.write(first.dbPool, to: shared, now: Date(timeIntervalSince1970: 1))
        let new = try CatalogBackup.create(first, in: shared)
        #expect(CatalogBackup.list(in: shared, for: first.url).map(\.url.lastPathComponent) == [new.lastPathComponent, old.lastPathComponent])
        #expect(CatalogBackup.prune(in: shared, for: first.url, keep: 1) == 1)
        #expect(CatalogBackup.list(in: shared, for: first.url).map(\.url.lastPathComponent) == [new.lastPathComponent])
        #expect(CatalogBackup.list(in: shared, for: other.url).map(\.url.lastPathComponent) == [otherFile.lastPathComponent])
        for file in [unrelated, unrecorded, contents, partial, original, symlink, otherFile] {
            #expect(manager.fileExists(atPath: file.path))
        }
    }

    @Test func interruptedBackupIsNeverPublished() throws {
        let catalog = try Catalog(url: url)
        let root = CatalogBackup.directory(of: url)
        let first = try CatalogBackup.create(catalog)
        let folder = first.deletingLastPathComponent()
        #expect(throws: CancellationError.self) {
            _ = try CatalogBackup.publish(in: folder, stem: "catalog-incomplete") { file in
                try Data("unfinished".utf8).write(to: file)
                throw CancellationError()
            }
        }
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "catalog-incomplete.sqlite").path))
        #expect(CatalogBackup.list(in: root).map(\.url.lastPathComponent) == [first.lastPathComponent])
    }

    @Test func foreignUnknownAndIncompleteCatalogsCannotBeStaged() throws {
        let catalog = try Catalog(url: url)
        let foreign = url.appending(path: "foreign.sqlite")
        try DatabaseQueue(path: foreign.path).write { db in try db.execute(sql: "CREATE TABLE unrelated(a)") }
        let future = try CatalogBackup.create(catalog)
        try DatabaseQueue(path: future.path).write { db in
            try db.execute(sql: "INSERT INTO grdb_migrations (identifier) VALUES ('future')")
        }
        let gap = try CatalogBackup.create(catalog)
        try DatabaseQueue(path: gap.path).write { db in
            try db.execute(sql: "DELETE FROM grdb_migrations WHERE identifier = 'v9-sidecars'")
        }
        let missingTable = try CatalogBackup.create(catalog)
        try DatabaseQueue(path: missingTable.path).write { db in try db.execute(sql: "DROP TABLE sidecarPending") }
        for file in [foreign, future, gap, missingTable] {
            #expect(try !CatalogBackup.problems(inDatabaseAt: file).isEmpty)
            #expect(throws: (any Error).self) { try CatalogBackup.stageRestore(of: file, catalogURL: url) }
            #expect(try !CatalogBackup.exists(CatalogBackup.stagedURL(of: url)))
        }
    }

    @Test func activePoolPreventsInstallationAndCLILeavesNoPendingRequest() throws {
        let catalog = try Catalog(url: url)
        let backup = try CatalogBackup.create(catalog)
        let staged = CatalogBackup.stagedURL(of: url)
        #expect(throws: CatalogError.self) { _ = try CatalogBackup.restore(of: backup, catalogURL: url) }
        #expect(try !CatalogBackup.exists(staged))
        try CatalogBackup.stageRestore(of: backup, catalogURL: url)
        #expect(throws: CatalogError.self) { _ = try Catalog(url: url) }
        #expect(try CatalogBackup.exists(staged))
        #expect(try volumeNames(catalog).isEmpty)
    }

    @Test func restoreRequiresTheLastSQLiteConnectionToClose() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let backup: URL
        let pool: DatabasePool
        do {
            let catalog = try Catalog(url: url)
            backup = try CatalogBackup.create(catalog)
            pool = catalog.dbPool
        }

        func expectRestoreBlocked() throws {
            do {
                _ = try CatalogBackup.restore(of: backup, catalogURL: url)
                Issue.record("Restore replaced a catalog with a live connection")
            } catch CatalogError.catalogInUse {}
            #expect(try !CatalogBackup.exists(CatalogBackup.stagedURL(of: url)))
        }

        try expectRestoreBlocked()
        // A snapshot has its own reader and can outlive the pool's writer.
        let snapshot = try pool.makeSnapshot()
        try pool.close()
        try expectRestoreBlocked()
        try snapshot.close()

        // GRDB objects may still be waiting for dispatch queue cleanup.
        let restored = try withExtendedLifetime((pool, snapshot)) {
            try CatalogBackup.restore(of: backup, catalogURL: url)
        }
        #expect(try volumeNames(restored).isEmpty)
    }

    /// A program that is being started holds a copy of every open descriptor until
    /// `O_CLOEXEC` closes it. `dup` makes the same copy, but for as long as the test needs.
    private func copyOfOpenDescriptor(for file: URL) throws -> Int32 {
        var wanted = stat()
        try #require(stat(file.path, &wanted) == 0)
        let open = (0..<getdtablesize()).first { descriptor in
            var found = stat()
            return fstat(descriptor, &found) == 0 && found.st_dev == wanted.st_dev && found.st_ino == wanted.st_ino
        }
        let copy = fcntl(try #require(open), F_DUPFD_CLOEXEC, 0)
        try #require(copy >= 0)
        return copy
    }

    @Test func aProgramBeingStartedDoesNotKeepTheLockOfAClosedCatalog() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let backup: URL
        let copy: Int32
        do {
            let catalog = try Catalog(url: url)
            backup = try CatalogBackup.create(catalog)
            copy = try copyOfOpenDescriptor(for: url.appending(path: ".catalog.lock"))
            try catalog.dbPool.close()
        }
        defer { close(copy) }
        #expect(try volumeNames(CatalogBackup.restore(of: backup, catalogURL: url)).isEmpty)
    }

    @Test func openSQLiteReaderBlocksReplacementEvenWithoutThePackageLock() throws {
        do {
            let catalog = try Catalog(url: url)
            let backup = try CatalogBackup.create(catalog)
            _ = try catalog.dbPool.write { db in try Volume.findOrCreate(db, uuid: "A", name: "Active") }
            try CatalogBackup.stageRestore(of: backup, catalogURL: url)
        }
        let other = try DatabaseQueue(path: CatalogBackup.databaseURL(of: url).path)
        try other.read { db throws -> Void in
            #expect(try String.fetchOne(db, sql: "SELECT name FROM volume") == "Active")
            #expect(throws: (any Error).self) { _ = try Catalog(url: url) }
            #expect(try String.fetchOne(db, sql: "SELECT name FROM volume") == "Active")
        }
        try other.close()
        #expect(try volumeNames(Catalog(url: url)).isEmpty)
    }

    @Test("BAK-6 · Restore archives the latest committed change")
    func archivedCopyIncludesUncheckpointedCommitAndInstallCanRetry() throws {
        let manager = FileManager.default
        let crashed = url.appending(path: "crash.folio", directoryHint: .isDirectory)
        try manager.createDirectory(at: crashed, withIntermediateDirectories: true)
        let backup: URL
        do {
            let catalog = try Catalog(url: url)
            _ = try catalog.dbPool.write { db in try Volume.findOrCreate(db, uuid: "A", name: "Before") }
            backup = try CatalogBackup.create(catalog)
            try catalog.dbPool.writeWithoutTransaction { db in
                try db.execute(sql: "PRAGMA wal_checkpoint(TRUNCATE)")
                try db.execute(sql: "PRAGMA wal_autocheckpoint=0")
            }
            _ = try catalog.dbPool.write { db in try Volume.findOrCreate(db, uuid: "A", name: "Committed") }
            // Freeze the file set with no concurrent writer, before a clean close
            // can checkpoint the new name. The copied WAL simulates a crash.
            for name in ["catalog.sqlite", "catalog.sqlite-wal"] {
                try manager.copyItem(at: url.appending(path: name), to: crashed.appending(path: name))
            }
            #expect(try volumeNames(catalog) == ["Committed"])
        }
        try CatalogBackup.stageRestore(of: backup, catalogURL: crashed)
        #expect(throws: CancellationError.self) {
            try CatalogBackup.applyStagedRestore(catalogURL: crashed) { throw CancellationError() }
        }
        let db = CatalogBackup.databaseURL(of: crashed)
        let staged = CatalogBackup.stagedURL(of: crashed)
        #expect(try CatalogBackup.exists(db))
        #expect(try CatalogBackup.exists(staged))
        let archived = try #require(CatalogBackup.list(in: CatalogBackup.directory(of: crashed)).first?.url)
        #expect(archived.lastPathComponent.hasPrefix("catalog-replaced-"))
        for file in [archived, db] {
            let names = try DatabaseQueue(path: file.path).read { db in try String.fetchAll(db, sql: "SELECT name FROM volume") }
            #expect(names == ["Committed"])
        }
        let reopened = try Catalog(url: crashed)
        #expect(try volumeNames(reopened) == ["Before"])
        #expect(try !CatalogBackup.exists(staged))
    }

    @Test func changedStagedFileIsRejectedOnOpen() throws {
        do {
            let catalog = try Catalog(url: url)
            let backup = try CatalogBackup.create(catalog)
            try CatalogBackup.stageRestore(of: backup, catalogURL: url)
            _ = try catalog.dbPool.write { db in try Volume.findOrCreate(db, uuid: "A", name: "Active") }
        }
        try Data("broken".utf8).write(to: CatalogBackup.stagedURL(of: url))
        #expect(throws: (any Error).self) { _ = try Catalog(url: url) }
        let names = try DatabaseQueue(path: CatalogBackup.databaseURL(of: url).path).read { db in
            try String.fetchAll(db, sql: "SELECT name FROM volume")
        }
        #expect(names == ["Active"])
    }

    @Test func damagedCatalogKeepsItsEntireFileSetForManualRecovery() throws {
        let backup: URL
        do {
            let catalog = try Catalog(url: url)
            backup = try CatalogBackup.create(catalog)
        }
        let names = ["catalog.sqlite", "catalog.sqlite-wal", "catalog.sqlite-shm"]
        for name in names { try Data(name.utf8).write(to: url.appending(path: name)) }
        let restored = try CatalogBackup.restore(of: backup, catalogURL: url)
        #expect(try volumeNames(restored).isEmpty)
        let files = try FileManager.default.contentsOfDirectory(
            at: backup.deletingLastPathComponent(), includingPropertiesForKeys: nil)
        let recovery = try #require(files.first { $0.lastPathComponent.hasPrefix("recovery-") })
        for name in names {
            #expect(try Data(contentsOf: recovery.appending(path: name)) == Data(name.utf8))
        }
    }

    @Test func copiedCatalogDoesNotShareRetentionWithOriginal() throws {
        let copy = url.deletingLastPathComponent().appending(path: UUID().uuidString + ".folio")
        let destination = url.deletingLastPathComponent().appending(path: UUID().uuidString)
        defer {
            for folder in [url, copy, destination] { try? FileManager.default.removeItem(at: folder) }
        }
        let original = try CatalogBackup.create(Catalog(url: url), in: destination)
        try FileManager.default.copyItem(at: url, to: copy)
        let clone = try Catalog(url: copy)
        _ = try CatalogBackup.create(clone, in: destination)
        _ = try CatalogBackup.create(clone, in: destination)
        #expect(CatalogBackup.prune(in: destination, for: copy, keep: 1) == 1)
        #expect(CatalogBackup.list(in: destination, for: url).map { $0.url.resolvingSymlinksInPath() } == [original.resolvingSymlinksInPath()])
    }

    @Test func existingPhotosStartUnlabeledAndKeepTheirColorAfterReopening() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var configuration = Configuration()
        configuration.prepareDatabase { db in db.add(function: SearchIndex.foldFunction) }
        let queue = try DatabaseQueue(path: url.appending(path: "catalog.sqlite").path, configuration: configuration)
        try Catalog.migrator.migrate(queue, upTo: "v15-sidecar-regions")
        let id = try queue.write { db in
            let volume = try Volume.findOrCreate(db, uuid: "TEST", name: "Test")
            let folder = try Folder.findOrCreate(db, volumeId: volume, path: "Photos")
            var file = FileRecord(folderId: folder, name: "a.jpg", size: 12, mtime: .now, partialHash: "a")
            try file.insert(db)
            var asset = Asset(uuid: UUID().uuidString, fileId: try #require(file.id),
                              captureTime: nil, width: nil, height: nil, rating: 3)
            try asset.insert(db)
            return try #require(asset.id)
        }
        try queue.close()
        do {
            let upgraded = try Catalog(url: url)
            try upgraded.dbPool.write { db in
                let photo = try #require(GridPhoto.fetchGrid(db).first)
                #expect(photo.colorLabel == .unlabeled)
                #expect(photo.rating == 3)
                _ = try LibraryChange.colorLabel([id: .green]).apply(db)
            }
        }
        let reopened = try Catalog(url: url)
        let photos = try reopened.dbPool.read { db in
            try GridPhoto.fetchGrid(db, filter: PhotoFilter(minimumRating: 3, colorLabel: .green))
        }
        #expect(photos.map(\.id) == [id])
        #expect(try CatalogBackup.problems(of: reopened).isEmpty)
    }

    @Test func originalRevisionQueueSchemaRestoresAndUpgrades() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let old = url.appending(path: "v14.sqlite")
        var configuration = Configuration()
        configuration.prepareDatabase { db in db.add(function: SearchIndex.foldFunction) }
        let queue = try DatabaseQueue(path: old.path, configuration: configuration)
        try Catalog.migrator.migrate(queue, upTo: "v14-sidecar-revisions")
        try queue.close()
        #expect(try CatalogBackup.problems(inDatabaseAt: old).isEmpty)
        let restored = try CatalogBackup.restore(of: old, catalogURL: url)
        let triggers = try restored.dbPool.read { db in
            try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'trigger'")
        }
        #expect(triggers.contains("sidecar_asset_frame_au"))
        #expect(try CatalogBackup.problems(of: restored).isEmpty)
    }
}
