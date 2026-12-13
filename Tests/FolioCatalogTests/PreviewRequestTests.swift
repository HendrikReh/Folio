import FolioCore
import Foundation
import GRDB
import Testing

@testable import FolioCatalog

@Suite struct PreviewRequestTests {
    let catalog: Catalog
    let ids: [Int64]

    init() throws {
        catalog = try Catalog(url: SearchTests.temporaryCatalogURL())
        ids = try catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "VOL-P", name: "Extern")
            let folderId = try Folder.findOrCreate(db, volumeId: volumeId, path: "Fotos/Island")
            return try ["a.cr2", "b.cr2", "c.cr2", "d.cr2"].map { name in
                try SearchTests.add(db, name, folder: folderId, make: nil, camera: nil, lens: nil)
            }
        }
    }

    private func levels() throws -> [Int64: PreviewLevel] {
        try catalog.dbPool.read { db in
            let requests = try PreviewRequest.next(db, after: 0, limit: 100)
            return Dictionary(uniqueKeysWithValues: requests.map { ($0.assetId, $0.level) })
        }
    }

    @Test func aNewCatalogHasAnEmptyList() throws {
        #expect(try catalog.dbPool.read { db in try PreviewRequest.count(db) } == 0)
        #expect(try levels().isEmpty)
    }

    @Test func requestsSayWhereTheOriginalLives() throws {
        try catalog.dbPool.write { db in try PreviewRequest.add(db, assetIds: [ids[1]], level: .standard) }

        let request = try #require(
            try catalog.dbPool.read { db in try PreviewRequest.next(db, after: 0, limit: 10) }.first)
        #expect(request.assetId == ids[1])
        #expect(request.level == .standard)
        #expect(request.volumeUUID == "VOL-P")
        #expect(request.relativePath == "Fotos/Island/b.cr2")
        #expect(!request.uuid.isEmpty)
    }

    @Test func aPhotoIsOnTheListOnceWithTheLargerLevel() throws {
        try catalog.dbPool.write { db in
            try PreviewRequest.add(db, assetIds: [ids[0], ids[1]], level: .standard)
            try PreviewRequest.add(db, assetIds: [ids[1], ids[2]], level: .full)
            // Asking for less does not take the larger preview back.
            try PreviewRequest.add(db, assetIds: [ids[2]], level: .standard)
            // The thumbnail is the import's business, and unknown photos are ignored.
            try PreviewRequest.add(db, assetIds: [ids[3]], level: .thumbnail)
            try PreviewRequest.add(db, assetIds: [999_999], level: .full)
        }
        #expect(try levels() == [ids[0]: .standard, ids[1]: .full, ids[2]: .full])
    }

    @Test func theWholeCatalogCanBeAsked() throws {
        try catalog.dbPool.write { db in
            try PreviewRequest.add(db, assetIds: [ids[0]], level: .full)
            try PreviewRequest.addAll(db, level: .standard)
        }
        #expect(try levels() == [ids[0]: .full, ids[1]: .standard, ids[2]: .standard, ids[3]: .standard])
    }

    @Test func theListIsReadInPagesInPhotoOrder() throws {
        try catalog.dbPool.write { db in try PreviewRequest.addAll(db, level: .standard) }
        let (first, second, third) = try catalog.dbPool.read { db in
            let first = try PreviewRequest.next(db, after: 0, limit: 3)
            let second = try PreviewRequest.next(db, after: first.last?.assetId ?? 0, limit: 3)
            let third = try PreviewRequest.next(db, after: second.last?.assetId ?? 0, limit: 3)
            return (first, second, third)
        }
        #expect(first.map(\.assetId) == Array(ids.prefix(3)))
        #expect(second.map(\.assetId) == [ids[3]])
        #expect(third.isEmpty)
    }

    @Test func requestsLeaveWithTheirPhotoOrWhenDealtWith() throws {
        try catalog.dbPool.write { db in try PreviewRequest.addAll(db, level: .standard) }

        try catalog.dbPool.write { db in
            try PreviewRequest.remove(db, assetIds: [ids[0]])
            try Asset.remove(db, assetIds: [ids[1]])
        }
        #expect(try levels().keys.sorted() == [ids[2], ids[3]])

        let removed = try catalog.dbPool.write { db in try PreviewRequest.removeAll(db) }
        #expect(removed == 2)
        #expect(try catalog.dbPool.read { db in try PreviewRequest.count(db) } == 0)
    }

    @Test func photosCanBeLocatedWithoutTheList() throws {
        let requests = try catalog.dbPool.read { db in
            try PreviewRequest.locate(db, assetIds: [ids[2], ids[0]], level: .standard)
        }
        #expect(Set(requests.map(\.fileName)) == ["a.cr2", "c.cr2"])
        #expect(requests.allSatisfy { $0.level == .standard })
        #expect(try catalog.dbPool.read { db in try PreviewRequest.count(db) } == 0)
    }
}
