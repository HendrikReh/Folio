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
        #expect(try Catalog.open(existing: url).dbPool.read(Volume.fetchCount) == 1)

        let file = folder.appending(path: "Notes.folio")
        try Data("mine".utf8).write(to: file)
        #expect(throws: CatalogError.self) { try Catalog.create(at: file) }
        #expect(try String(contentsOf: file, encoding: .utf8) == "mine")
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
