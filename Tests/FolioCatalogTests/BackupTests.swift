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

        #expect(backup.deletingLastPathComponent() == CatalogBackup.directory(of: url))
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
            // The list goes by the file's date.
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: 1_700_000_000 + Double(offset) * 60)],
                ofItemAtPath: backup.path)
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

    @Test func aCatalogWithAnOlderSchemaIsBackedUpBeforeItMigrates() throws {
        do {
            let catalog = try Catalog(url: url)
            _ = try catalog.dbPool.write { db in
                try Volume.findOrCreate(db, uuid: "VOL-1", name: "Fotos")
                // As if the last migration had not run yet.
                try db.execute(sql: "DELETE FROM grdb_migrations WHERE identifier = 'v9-sidecars'")
                try db.execute(sql: "DROP TABLE sidecarPending")
                for trigger in try String.fetchAll(
                    db, sql: "SELECT name FROM sqlite_master WHERE type = 'trigger' AND name LIKE 'sidecar_%'")
                {
                    try db.execute(sql: "DROP TRIGGER \(trigger)")
                }
            }
        }
        #expect(CatalogBackup.list(in: CatalogBackup.directory(of: url)).isEmpty)

        let reopened = try Catalog(url: url)

        let backups = CatalogBackup.list(in: CatalogBackup.directory(of: url))
        #expect(backups.count == 1)
        #expect(backups.first?.url.lastPathComponent.hasSuffix("-pre-migration.sqlite") == true)
        let pending = try reopened.dbPool.read { db in try SidecarQueue.pendingCount(db) }
        #expect(pending == 0)
    }
}
