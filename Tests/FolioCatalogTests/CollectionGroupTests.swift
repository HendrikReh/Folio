import Foundation
import GRDB
import Testing

@testable import FolioCatalog

/// Groups of collections: "Travel › Iceland › Best".
@Suite struct CollectionGroupTests: CatalogSuite {
    let catalog: Catalog

    init() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "folio-tests-\(UUID().uuidString).folio", directoryHint: .isDirectory)
        catalog = try Catalog(url: url)
        try catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "VOL-G", name: "Extern")
            let folder = try Folder.findOrCreate(db, volumeId: volumeId, path: "Reisen")
            for (index, name) in ["a.jpg", "b.jpg", "c.jpg", "d.jpg"].enumerated() {
                var file = FileRecord(folderId: folder, name: name, size: 1, mtime: .now, partialHash: name)
                try file.insert(db)
                var asset = Asset(
                    uuid: UUID().uuidString.lowercased(), fileId: try #require(file.id),
                    captureTime: Date(timeIntervalSince1970: Double(index) * 86_400), width: nil, height: nil)
                try asset.insert(db)
                try ExifRecord(assetId: try #require(asset.id)).insert(db)
            }
        }
    }

    private func list() throws -> CollectionList { try catalog.dbPool.read(CollectionList.fetch) }

    private func group(_ name: String) throws -> CollectionGroupSummary {
        try #require(try list().groups.first { $0.name == name })
    }

    private func collection(_ name: String) throws -> CollectionSummary {
        try #require(try list().collections.first { $0.name == name })
    }

    /// Travel holds Iceland, and "All trips"; Iceland holds "Best"; "Loose" is in no group.
    private func fill() throws -> (travel: Int64, iceland: Int64) {
        let (ab, bc) = (try ids("a.jpg", "b.jpg"), try ids("b.jpg", "c.jpg"))
        return try catalog.dbPool.write { db in
            let travel = try CollectionGroup.create(db, name: "Travel")
            let iceland = try CollectionGroup.create(db, name: "Iceland", parentId: travel)
            let trips = try PhotoCollection.create(db, name: "All trips", groupId: travel)
            try PhotoCollection.add(db, assetIds: ab, to: trips)
            let best = try PhotoCollection.create(db, name: "Best", groupId: iceland)
            try PhotoCollection.add(db, assetIds: bc, to: best)
            try PhotoCollection.create(db, name: "Loose", rule: PhotoFilter(text: "d.jpg"))
            return (travel, iceland)
        }
    }

    @Test func aGroupShowsThePhotosOfEverythingInIt() throws {
        let (travel, iceland) = try fill()
        #expect(try sortedNames(group("Iceland").scope) == ["b.jpg", "c.jpg"])
        // Photo b is in both collections and counts once.
        #expect(try sortedNames(group("Travel").scope) == ["a.jpg", "b.jpg", "c.jpg"])
        #expect(try list().groups.map(\.photoCount) == [2, 3])
        #expect(try list().groups.map(\.parentId) == [travel, nil])

        // A smart collection in a group counts with what it shows right now.
        try catalog.dbPool.write { db in
            _ = try PhotoCollection.create(db, name: "Four stars", rule: PhotoFilter(minimumRating: 4), groupId: iceland)
        }
        #expect(try group("Travel").photoCount == 3)
        let last = try ids("d.jpg")
        try catalog.dbPool.write { db in try Asset.setRating(db, assetIds: last, rating: 5) }
        #expect(try sortedNames(group("Travel").scope).count == 4)
        #expect(try group("Iceland").photoCount == 3)

        // The filter bar narrows a group like any other scope.
        var narrowed = try group("Travel").scope
        #expect(!narrowed.narrowsWithinScope && narrowed.scope == narrowed)
        narrowed.text = "a.jpg"
        #expect(try sortedNames(narrowed) == ["a.jpg"])
    }

    /// Every move answers with the change that takes it back.
    @Test func movesCanBeTakenBack() throws {
        try catalog.dbPool.write { db in
            func place(_ table: String, _ column: String, _ id: Int64) throws -> Int64? {
                try Int64.fetchOne(db, sql: "SELECT \(column) FROM \(table) WHERE id = ?", arguments: [id])
            }
            let trips = try CollectionGroup.create(db, name: "Trips")
            let work = try CollectionGroup.create(db, name: "Work")
            let inner = try CollectionGroup.create(db, name: "Iceland", parentId: trips)
            let best = try PhotoCollection.create(db, name: "Best", groupId: trips)

            let back = try LibraryChange.collectionPlace(best, group: work).apply(db)
            #expect(try place("collection", "groupId", best) == work)
            let again = try back.apply(db)
            #expect(try place("collection", "groupId", best) == trips)
            _ = try again.apply(db)
            #expect(try place("collection", "groupId", best) == work)

            let up = try LibraryChange.groupPlace(inner, parent: nil).apply(db)
            #expect(try place("collectionGroup", "parentId", inner) == nil)
            // A group that has gone since then cannot take anything back: the top does.
            try CollectionGroup.delete(db, id: trips)
            _ = try up.apply(db)
            _ = try back.apply(db)
            #expect(try place("collectionGroup", "parentId", inner) == nil)
            #expect(try place("collection", "groupId", best) == nil)
            // Neither can one that sits inside the moved group by now.
            try CollectionGroup.setParent(db, id: work, parentId: inner)
            _ = try LibraryChange.groupPlace(inner, parent: work).apply(db)
            #expect(try place("collectionGroup", "parentId", inner) == nil)
        }
    }

    @Test func aGroupWithoutCollectionsShowsNothing() throws {
        try catalog.dbPool.write { db in
            let empty = try CollectionGroup.create(db, name: "Empty")
            try CollectionGroup.create(db, name: "Inside", parentId: empty)
        }
        for name in ["Empty", "Inside"] {
            #expect(try group(name).photoCount == 0)
            #expect(try sortedNames(group(name).scope).isEmpty)
        }
        // A rule without conditions lets every photo through, next to others as well.
        let inside = try group("Inside").id
        try catalog.dbPool.write { db in
            try PhotoCollection.create(db, name: "None", groupId: inside)
            try PhotoCollection.create(db, name: "Everything", rule: PhotoFilter(), groupId: inside)
        }
        #expect(try group("Empty").photoCount == 4)
        #expect(try sortedNames(group("Empty").scope).count == 4)
    }

    @Test func movingNeverClosesACircle() throws {
        let (travel, iceland) = try fill()
        func put(_ id: Int64, under parent: Int64?) throws -> Bool {
            try catalog.dbPool.write { db in try CollectionGroup.setParent(db, id: id, parentId: parent) }
        }
        #expect(try !put(travel, under: iceland))
        #expect(try !put(travel, under: travel))
        #expect(try group("Travel").parentId == nil)

        #expect(try put(iceland, under: nil))
        #expect(try put(travel, under: iceland))
        #expect(try group("Travel").parentId == iceland)
        #expect(try group("Iceland").photoCount == 3)

        let loose = try collection("Loose").id
        try catalog.dbPool.write { db in try PhotoCollection.move(db, id: loose, toGroup: travel) }
        #expect(try collection("Loose").groupId == travel && group("Travel").photoCount == 3)
        try catalog.dbPool.write { db in try PhotoCollection.move(db, id: loose, toGroup: nil) }
        #expect(try collection("Loose").groupId == nil && group("Travel").photoCount == 2)
    }

    @Test func deletingAGroupKeepsWhatIsInIt() throws {
        let (travel, iceland) = try fill()
        try catalog.dbPool.write { db in
            try CollectionGroup.create(db, name: "2026", parentId: iceland)
            try CollectionGroup.rename(db, id: travel, name: "Trips")
            try CollectionGroup.delete(db, id: iceland)
        }
        #expect(try list().groups.map(\.name) == ["2026", "Trips"])
        #expect(try group("2026").parentId == travel)
        #expect(try collection("Best").groupId == travel)

        try catalog.dbPool.write { db in try CollectionGroup.delete(db, id: travel) }
        #expect(try group("2026").parentId == nil)
        #expect(try list().collections.map(\.groupId) == [nil, nil, nil])
        #expect(try collection("Best").photoCount == 2)
    }

    @Test func collectionsFromBeforeGroupsStandAtTheTop() throws {
        let queue = try DatabaseQueue()
        // The search index's view and triggers call it.
        try queue.write { db in db.add(function: SearchIndex.foldFunction) }
        try Catalog.migrator.migrate(queue, upTo: "v17-image-editors")
        // As Folio 0.11 writes it, before and after a newer one has opened the catalog.
        func insert(_ name: String) throws {
            try queue.write { db in
                try db.execute(
                    sql: "INSERT INTO collection (kind, name, createdAt) VALUES ('manual', ?, ?)",
                    arguments: [name, Date.now])
            }
        }
        try insert("Before")
        try Catalog.migrator.migrate(queue)
        try insert("Later")
        let list = try queue.read(CollectionList.fetch)
        #expect(list.collections.map(\.name) == ["Before", "Later"])
        #expect(list.collections.allSatisfy { $0.groupId == nil } && list.groups.isEmpty)
    }
}
