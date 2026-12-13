import Foundation
import GRDB
import Testing

@testable import FolioCatalog

@Suite struct CatalogTests {
    let catalog: Catalog

    init() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "folio-tests-\(UUID().uuidString).folio", directoryHint: .isDirectory)
        catalog = try Catalog(url: url)
    }

    @Test func createsPackageAndSchema() throws {
        #expect(FileManager.default.fileExists(atPath: catalog.url.appending(path: "catalog.sqlite").path))
        let tables = try catalog.dbPool.read { db in
            try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'table'")
        }
        for table in ["volume", "folder", "file", "asset", "exif"] {
            #expect(tables.contains(table))
        }
    }

    @Test func findOrCreateIsIdempotent() throws {
        let ids = try catalog.dbPool.write { db in
            let v1 = try Volume.findOrCreate(db, uuid: "VOL-1", name: "Fotos")
            let v2 = try Volume.findOrCreate(db, uuid: "VOL-1", name: "Fotos umbenannt")
            let f1 = try Folder.findOrCreate(db, volumeId: v1, path: "2016/08")
            let f2 = try Folder.findOrCreate(db, volumeId: v1, path: "2016/08")
            return (v1, v2, f1, f2)
        }
        #expect(ids.0 == ids.1)
        #expect(ids.2 == ids.3)
        let name = try catalog.dbPool.read { db in try Volume.fetchOne(db)?.name }
        #expect(name == "Fotos umbenannt")
    }

    @Test func gridAndSummariesReflectAssets() throws {
        let folderId = try catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "VOL-2", name: "Extern")
            let folderId = try Folder.findOrCreate(db, volumeId: volumeId, path: "Reisen/Island")
            for index in 0..<3 {
                var file = FileRecord(
                    folderId: folderId,
                    name: "IMG_000\(index).CR2",
                    size: 25_000_000,
                    mtime: .now,
                    partialHash: "hash\(index)"
                )
                try file.insert(db)
                var asset = Asset(
                    uuid: UUID().uuidString.lowercased(),
                    fileId: try #require(file.id),
                    captureTime: Date(timeIntervalSince1970: Double(1_000 - index)),
                    width: 5472,
                    height: 3648
                )
                try asset.insert(db)
            }
            return folderId
        }

        let (summaries, grid) = try catalog.dbPool.read { db in
            (try FolderSummary.fetchSummaries(db), try GridPhoto.fetchGrid(db, filter: PhotoFilter(folderId: folderId)))
        }
        #expect(summaries.count == 1)
        #expect(summaries.first?.assetCount == 3)
        #expect(summaries.first?.displayName == "Island")
        #expect(grid.map(\.fileName) == ["IMG_0002.CR2", "IMG_0001.CR2", "IMG_0000.CR2"])
    }

    @Test func deletingFolderCascades() throws {
        try catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "VOL-3", name: "X")
            let folderId = try Folder.findOrCreate(db, volumeId: volumeId, path: "a")
            var file = FileRecord(folderId: folderId, name: "a.jpg", size: 1, mtime: .now, partialHash: "h")
            try file.insert(db)
            var asset = Asset(uuid: "u", fileId: try #require(file.id), captureTime: nil, width: nil, height: nil)
            try asset.insert(db)
            _ = try Folder.deleteOne(db, key: folderId)
        }
        let count = try catalog.dbPool.read { db in try Asset.fetchCount(db) }
        #expect(count == 0)
    }
}
