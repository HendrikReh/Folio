import Foundation
import GRDB
import Testing

@testable import FolioCatalog

/// Making and opening catalogs by hand must neither replace a file nor make one up.
@Suite struct CatalogFileTests {
    let folder = FileManager.default.temporaryDirectory
        .appending(path: "folio-catalog-file-\(UUID().uuidString)", directoryHint: .isDirectory)

    init() throws { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }

    private func clean() { try? FileManager.default.removeItem(at: folder) }

    @Test func openingAMissingCatalogMakesNone() throws {
        defer { clean() }
        let url = folder.appending(path: "Missing.folio", directoryHint: .isDirectory)
        #expect(!Catalog.exists(at: url))
        #expect(throws: CatalogError.self) { try Catalog.inspect(at: url) }
        #expect(throws: CatalogError.self) { try Catalog.open(existing: url) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
        // Neither does a folder that only looks like one.
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        #expect(throws: CatalogError.self) { try Catalog.open(existing: url) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: url.path).isEmpty)
    }

    @Test func aNewCatalogReplacesNothing() throws {
        defer { clean() }
        let url = folder.appending(path: "Family.folio", directoryHint: .isDirectory)
        try Catalog.create(at: url)
        try Catalog.open(existing: url).dbPool.write { db in _ = try Volume.findOrCreate(db, uuid: "V", name: "Photos") }
        #expect(throws: CatalogError.self) { try Catalog.create(at: url) }
        let inspection = try Catalog.inspect(at: url)
        #expect(try inspection.dbPool.read(Volume.fetchCount) == 1)
        #expect(throws: DatabaseError.self) {
            try inspection.dbPool.write { db in try db.execute(sql: "DELETE FROM volume") }
        }
        #expect(try Catalog.open(existing: url).dbPool.read(Volume.fetchCount) == 1)

        let file = folder.appending(path: "Notes.folio")
        try Data("mine".utf8).write(to: file)
        #expect(throws: CatalogError.self) { try Catalog.create(at: file) }
        #expect(try String(contentsOf: file, encoding: .utf8) == "mine")
    }

    /// `init` would make an empty catalog of the last two.
    @Test(arguments: ["damaged", "empty", "foreign"])
    func anythingButACatalogIsRefused(_ kind: String) throws {
        defer { clean() }
        let url = folder.appending(path: "Family.folio", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        let database = url.appending(path: "catalog.sqlite")
        switch kind {
        case "damaged": try Data(repeating: 7, count: 8192).write(to: database)
        case "empty": try Data().write(to: database)
        default:
            let queue = try DatabaseQueue(path: database.path)
            try queue.write { db in try db.execute(sql: "CREATE TABLE note (text TEXT)") }
            try queue.close()
        }
        let content = try Data(contentsOf: database)
        for open in [{ try Catalog.check(url) }, { _ = try Catalog.open(existing: url) }] {
            #expect {
                try open()
            } throws: { error in
                guard case CatalogError.damagedCatalog = error else { return false }
                return error.localizedDescription.contains("Family")
            }
        }
        #expect(try Data(contentsOf: database) == content)
        #expect(!FileManager.default.fileExists(atPath: url.appending(path: "previews").path))
    }

    @Test func checkingAnOldCatalogDoesNotMigrateIt() throws {
        defer { clean() }
        let url = folder.appending(path: "Old.folio", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        let queue = try DatabaseQueue(path: url.appending(path: "catalog.sqlite").path)
        try Catalog.migrator.migrate(queue, upTo: "v1-core")
        try Catalog.check(url)
        #expect(try queue.read(Catalog.migrator.appliedMigrations) == ["v1-core"])
        try queue.close()
        #expect(try Catalog.open(existing: url).dbPool.read(Catalog.migrator.hasCompletedMigrations))
    }

    @Test func aCatalogThatWaitsForItsBackupCanBeOpened() throws {
        defer { clean() }
        let url = folder.appending(path: "Family.folio", directoryHint: .isDirectory)
        try Catalog.create(at: url)
        let backup = try CatalogBackup.create(Catalog.open(existing: url))
        try CatalogBackup.stageRestore(of: backup, catalogURL: url)
        for file in ["catalog.sqlite", "catalog.sqlite-wal", "catalog.sqlite-shm"] {
            try? FileManager.default.removeItem(at: url.appending(path: file))
        }
        #expect(Catalog.exists(at: url))
        #expect(try CatalogBackup.problems(of: Catalog.open(existing: url)).isEmpty)
    }
}
