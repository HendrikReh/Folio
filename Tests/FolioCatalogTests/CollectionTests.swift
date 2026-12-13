import Foundation
import GRDB
import Testing

@testable import FolioCatalog

@Suite struct CollectionTests {
    let catalog: Catalog
    let islandFolderId: Int64

    init() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "folio-tests-\(UUID().uuidString).folio", directoryHint: .isDirectory)
        catalog = try Catalog(url: url)

        islandFolderId = try catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "VOL-C", name: "Extern")
            let island = try Folder.findOrCreate(db, volumeId: volumeId, path: "Reisen/Island")
            let sport = try Folder.findOrCreate(db, volumeId: volumeId, path: "Sport")

            func add(_ name: String, folder: Int64, day: Int, camera: String) throws {
                var file = FileRecord(folderId: folder, name: name, size: 1, mtime: .now, partialHash: name)
                try file.insert(db)
                var asset = Asset(
                    uuid: UUID().uuidString.lowercased(),
                    fileId: try #require(file.id),
                    captureTime: try PhotoFilterTests.day(2016, 8, day),
                    width: nil,
                    height: nil
                )
                try asset.insert(db)
                try ExifRecord(
                    assetId: try #require(asset.id), cameraMake: nil, cameraModel: camera, lens: nil
                ).insert(db)
            }

            try add("a.ARW", folder: island, day: 1, camera: "ILCE-7M2")
            try add("b.ARW", folder: island, day: 2, camera: "ILCE-7M2")
            try add("c.CR2", folder: island, day: 3, camera: "Canon EOS-1D X Mark II")
            try add("d.CR2", folder: sport, day: 4, camera: "Canon EOS-1D X Mark II")
            return island
        }
    }

    private func names(_ filter: PhotoFilter) throws -> [String] {
        try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db, filter: filter) }.map(\.fileName)
    }

    private func ids(_ names: String...) throws -> [Int64] {
        let all = try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        return names.map { name in all.first { $0.fileName == name }!.id }
    }

    private func summaries() throws -> [CollectionSummary] {
        try catalog.dbPool.read(CollectionSummary.fetchSummaries)
    }

    @Test func manualCollectionHoldsThePhotosPutIntoIt() throws {
        let photos = try ids("a.ARW", "d.CR2")
        let id = try catalog.dbPool.write { db in
            let id = try PhotoCollection.create(db, name: "Auswahl")
            try PhotoCollection.add(db, assetIds: photos, to: id)
            // Adding a photo twice changes nothing.
            try PhotoCollection.add(db, assetIds: [photos[0]], to: id)
            return id
        }

        #expect(try names(PhotoFilter(collectionId: id)) == ["a.ARW", "d.CR2"])
        // The filter bar narrows a collection like it narrows a folder.
        #expect(try names(PhotoFilter(collectionId: id, cameraModel: "ILCE-7M2")) == ["a.ARW"])
        #expect(try names(PhotoFilter(folderId: islandFolderId, collectionId: id)) == ["a.ARW"])

        let summary = try #require(try summaries().first)
        #expect(summary.kind == .manual)
        #expect(summary.photoCount == 2)
        #expect(summary.scope == PhotoFilter(collectionId: id))

        try catalog.dbPool.write { db in
            try PhotoCollection.remove(db, assetIds: [photos[0]], from: id)
        }
        #expect(try names(PhotoFilter(collectionId: id)) == ["d.CR2"])
        // The photo itself is still in the catalog.
        #expect(try names(PhotoFilter()).count == 4)
    }

    @Test func aPhotoCanBeInSeveralCollections() throws {
        let photo = try ids("b.ARW")
        let (first, second) = try catalog.dbPool.write { db in
            let first = try PhotoCollection.create(db, name: "Eins")
            let second = try PhotoCollection.create(db, name: "Zwei")
            try PhotoCollection.add(db, assetIds: photo, to: first)
            try PhotoCollection.add(db, assetIds: photo, to: second)
            return (first, second)
        }
        #expect(try names(PhotoFilter(collectionId: first)) == ["b.ARW"])
        #expect(try names(PhotoFilter(collectionId: second)) == ["b.ARW"])
    }

    @Test func renameAndDeleteLeaveThePhotosAlone() throws {
        let photos = try ids("a.ARW", "b.ARW")
        let id = try catalog.dbPool.write { db in
            let id = try PhotoCollection.create(db, name: "Alt")
            try PhotoCollection.add(db, assetIds: photos, to: id)
            try PhotoCollection.rename(db, id: id, name: "Neu")
            return id
        }
        #expect(try summaries().map(\.name) == ["Neu"])

        try catalog.dbPool.write { db in try PhotoCollection.delete(db, id: id) }
        #expect(try summaries().isEmpty)
        #expect(try names(PhotoFilter()).count == 4)
        let memberships = try catalog.dbPool.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM collectionAsset")
        }
        #expect(memberships == 0)
    }

    @Test func deletingAPhotoTakesItOutOfItsCollections() throws {
        let photo = try ids("c.CR2")
        let id = try catalog.dbPool.write { db in
            let id = try PhotoCollection.create(db, name: "Auswahl")
            try PhotoCollection.add(db, assetIds: photo, to: id)
            try Asset.deleteOne(db, key: photo[0])
            return id
        }
        #expect(try summaries().first { $0.id == id }?.photoCount == 0)
    }

    @Test func smartCollectionFollowsItsRule() throws {
        let rule = PhotoFilter(folderId: islandFolderId, minimumRating: 3)
        let id = try catalog.dbPool.write { db in
            try PhotoCollection.create(db, name: "Island, gut", rule: rule)
        }

        var summary = try #require(try summaries().first { $0.id == id })
        #expect(summary.kind == .smart)
        #expect(summary.rule == rule)
        #expect(summary.photoCount == 0)
        #expect(summary.scope == PhotoFilter(within: [rule]))

        let rated = try ids("a.ARW", "c.CR2", "d.CR2")
        try catalog.dbPool.write { db in try Asset.setRating(db, assetIds: rated, rating: 4) }

        // d.CR2 is rated as well, but it is not in the rule's folder.
        summary = try #require(try summaries().first { $0.id == id })
        #expect(summary.photoCount == 2)
        #expect(try names(summary.scope) == ["a.ARW", "c.CR2"])

        // The filter bar narrows the smart collection without touching its rule.
        var narrowed = summary.scope
        narrowed.cameraModel = "ILCE-7M2"
        #expect(narrowed.narrowsWithinScope)
        #expect(!summary.scope.narrowsWithinScope)
        #expect(try names(narrowed) == ["a.ARW"])
        #expect(narrowed.scope == summary.scope)
    }

    @Test func smartCollectionsDoNotTakePhotos() throws {
        let photo = try ids("a.ARW")
        let id = try catalog.dbPool.write { db in
            try PhotoCollection.create(db, name: "Sony", rule: PhotoFilter(cameraModel: "ILCE-7M2"))
        }
        #expect(throws: CatalogError.self) {
            try catalog.dbPool.write { db in try PhotoCollection.add(db, assetIds: photo, to: id) }
        }
    }

    @Test func rulesSurviveStorage() throws {
        let range = try PhotoFilterTests.day(2016, 8, 1)..<PhotoFilterTests.day(2016, 9, 1)
        let rule = PhotoFilter(
            folderId: 7, collectionId: 3, within: [PhotoFilter(text: "island")],
            text: "sony 100%", cameraModel: "ILCE-7M2", lens: "FE 16-35mm F4 ZA OSS",
            captureRange: range, minimumRating: 2, flag: .rejected
        )
        let json = try PhotoCollection.encode(rule)
        #expect(PhotoCollection.decodeRule(json) == rule)
    }

    @Test func rulesFromBeforeAFilterPartExistedStillLoad() {
        #expect(PhotoCollection.decodeRule(#"{"minimumRating":4}"#) == PhotoFilter(minimumRating: 4))
        #expect(PhotoCollection.decodeRule("{}") == PhotoFilter())
        #expect(PhotoCollection.decodeRule("not json") == nil)
    }

    @Test func unreadableRuleShowsNothingInsteadOfEverything() throws {
        try catalog.dbPool.write { db in
            try db.execute(
                sql: """
                    INSERT INTO collection (kind, name, ruleJSON, createdAt)
                    VALUES ('smart', 'Kaputt', 'not json', CURRENT_TIMESTAMP)
                    """
            )
        }
        let summary = try #require(try summaries().first)
        #expect(summary.rule == nil)
        #expect(summary.photoCount == 0)
        #expect(try names(summary.scope).isEmpty)
    }

    @Test func collectionsAreSortedByNameLikeInFinder() throws {
        try catalog.dbPool.write { db in
            for name in ["Reise 10", "reise 2", "Äpfel", "Zoo"] {
                try PhotoCollection.create(db, name: name)
            }
        }
        #expect(try summaries().map(\.name) == ["Äpfel", "reise 2", "Reise 10", "Zoo"])
    }

    @Test func facetsAndTimelineFollowTheCollection() throws {
        let photos = try ids("a.ARW", "b.ARW", "d.CR2")
        let id = try catalog.dbPool.write { db in
            let id = try PhotoCollection.create(db, name: "Auswahl")
            try PhotoCollection.add(db, assetIds: photos, to: id)
            return id
        }
        // The filter bar's own choice must not shrink the list it is chosen from.
        let filter = PhotoFilter(collectionId: id, cameraModel: "ILCE-7M2")
        let (facets, timeline) = try catalog.dbPool.read { db in
            (try FilterFacets.fetch(db, scope: filter), try TimelineBucket.fetchTimeline(db, filter: filter))
        }
        #expect(facets.cameras.map(\.value) == ["Canon EOS-1D X Mark II", "ILCE-7M2"])
        #expect(facets.cameras.map(\.count) == [1, 2])
        #expect(timeline.map(\.count) == [2])
    }

    @Test func existingCatalogsGetTheCollectionTables() throws {
        // A catalog as milestone 1 left it: only the first migration has run.
        let url = FileManager.default.temporaryDirectory
            .appending(path: "folio-tests-\(UUID().uuidString).folio", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let path = url.appending(path: "catalog.sqlite").path
        do {
            let old = try DatabaseQueue(path: path)
            try Catalog.migrator.migrate(old, upTo: "v1-core")
            try old.write { db in _ = try Volume.findOrCreate(db, uuid: "VOL-OLD", name: "Alt") }
        }

        let reopened = try Catalog(url: url)
        let (volumes, collections) = try reopened.dbPool.read { db in
            (try Volume.fetchCount(db), try CollectionSummary.fetchSummaries(db))
        }
        #expect(volumes == 1)
        #expect(collections.isEmpty)
    }
}
