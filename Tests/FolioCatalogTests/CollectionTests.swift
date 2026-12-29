import Foundation
import GRDB
import Testing

@testable import FolioCatalog

@Suite struct CollectionTests: CatalogSuite {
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

    @Test func conditionsAreJoinedAsTheRuleSays() throws {
        try rate(["a.ARW": 5, "b.ARW": 3, "c.CR2": 3])
        let sony = PhotoFilter(cameraModel: "ILCE-7M2")
        let threeStars = PhotoFilter(minimumRating: 3, maximumRating: 3)
        func shown(_ match: RuleMatch, _ conditions: [PhotoFilter]) throws -> [String] {
            try sortedNames(PhotoFilter(within: [PhotoFilter(within: conditions, match: match)]))
        }
        #expect(try shown(.all, [sony, threeStars]) == ["b.ARW"])
        #expect(try shown(.any, [sony, threeStars]) == ["a.ARW", "b.ARW", "c.CR2"])
        #expect(try shown(.noneOf, [sony, threeStars]) == ["d.CR2"])
        // Without a lens in the file a photo is not from that lens either.
        #expect(try shown(.noneOf, [PhotoFilter(lens: "FE 35mm F2.8 ZA"), sony]) == ["c.CR2", "d.CR2"])

        // A condition with several parts, and one that is not filled in.
        let goodSony = PhotoFilter(cameraModel: "ILCE-7M2", minimumRating: 4)
        #expect(try shown(.any, [goodSony, PhotoFilter(text: "d.cr2"), PhotoFilter()]) == ["a.ARW", "d.CR2"])
        #expect(try shown(.noneOf, [goodSony, PhotoFilter()]) == ["b.ARW", "c.CR2", "d.CR2"])
        #expect(try shown(.any, [PhotoFilter()]).count == 4)

        // The filter bar narrows such a collection like any other.
        let rule = PhotoFilter(within: [sony, threeStars], match: .any)
        #expect(try sortedNames(PhotoFilter(folderId: islandFolderId, within: [rule], minimumRating: 4)) == ["a.ARW"])
    }

    @Test func starsAndColorsCanBeLimited() throws {
        try rate(["a.ARW": 5, "b.ARW": 3, "c.CR2": 1])
        let (red, blue) = (try ids("a.ARW"), try ids("d.CR2"))
        try catalog.dbPool.write { db in
            try Asset.filter(keys: red).updateAll(db, Column("colorLabel").set(to: PhotoColor.red.rawValue))
            try Asset.filter(keys: blue).updateAll(db, Column("colorLabel").set(to: PhotoColor.blue.rawValue))
        }
        #expect(try sortedNames(PhotoFilter(maximumRating: 0)) == ["d.CR2"])
        #expect(try sortedNames(PhotoFilter(maximumRating: 3)) == ["b.ARW", "c.CR2", "d.CR2"])
        #expect(try sortedNames(PhotoFilter(minimumRating: 1, maximumRating: 3)) == ["b.ARW", "c.CR2"])
        #expect(try sortedNames(PhotoFilter(colors: [.red, .blue])) == ["a.ARW", "d.CR2"])
        #expect(try sortedNames(PhotoFilter(colors: [.unlabeled, .blue])) == ["b.ARW", "c.CR2", "d.CR2"])
        for filter in [PhotoFilter(maximumRating: 0), PhotoFilter(colors: [.red, .blue])] {
            #expect(filter.narrowsWithinScope && !filter.matchesEverything)
        }
    }

    @Test func aRuleTakenApartFindsTheSamePhotos() throws {
        try rate(["a.ARW": 5, "b.ARW": 3, "c.CR2": 1])
        let sony = PhotoFilter(cameraModel: "ILCE-7M2")
        let all = PhotoFilter(
            folderId: 1, collectionId: 2, within: [PhotoFilter(folderId: 3, text: "x")], text: "a", cameraModel: "b",
            lens: "c", keywordId: 4, captureRange: .distantPast..<Date.now, minimumRating: 1, maximumRating: 2,
            flag: .picked, colorLabel: .red, colors: [.red, .blue], duplicatesOnly: true,
            damagedOnly: true, area: GeoArea(minLatitude: 1, maxLatitude: 2, minLongitude: 3, maxLongitude: 4), assetIds: [5],
            hasFaces: true, personId: 6)
        // Every part of a filter, the stars counting once, and the two of the inner one.
        #expect(all.takenApart.conditions.count == 17 + 2)
        #expect(all.takenApart.conditions.allSatisfy { $0.takenApart.conditions == [$0] })

        let rules = [
            PhotoFilter(folderId: islandFolderId, within: [PhotoFilter(within: [sony])], minimumRating: 4),
            PhotoFilter(within: [sony, PhotoFilter(maximumRating: 1)], match: .any),
            PhotoFilter(folderId: islandFolderId, within: [sony, PhotoFilter(minimumRating: 5)], match: .noneOf),
        ]
        for (rule, expected) in zip(rules, [["a.ARW"], ["a.ARW", "b.ARW", "c.CR2", "d.CR2"], ["c.CR2"]]) {
            let taken = rule.takenApart
            #expect(try sortedNames(rule) == expected)
            #expect(try sortedNames(PhotoFilter(within: taken.conditions, match: taken.match)) == expected)
        }
    }

    @Test func aRuleAnOlderFolioWouldMisreadLooksUnreadableToIt() throws {
        func stored(_ rule: PhotoFilter) throws -> [String: Any] {
            let json = try PhotoCollection.encode(rule)
            #expect(PhotoCollection.decodeRule(json) == rule)
            return try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        }
        // What the old version knows stays as it was.
        let old = PhotoFilter(within: [PhotoFilter(colorLabel: .red), PhotoFilter(minimumRating: 3)])
        #expect(try stored(old)["within"] is [Any])
        // It reads `within` as a list and gives up on anything else.
        for newer in [
            PhotoFilter(within: old.within, match: .any), PhotoFilter(maximumRating: 3),
            PhotoFilter(within: [PhotoFilter(colors: [.red, .blue])]),
        ] {
            let envelope = try stored(newer)
            #expect(envelope["within"] is String)
            #expect((envelope["rule"] as? [String: Any])?["within"] is [Any])
        }
        // Folio 0.12 opens that envelope. What it does not know stands in a second one, or
        // it would show every photo as damaged.
        for newest in [PhotoFilter(damagedOnly: true), PhotoFilter(within: [PhotoFilter(damagedOnly: true)], match: .noneOf)] {
            let envelope = try stored(newest)
            #expect(envelope["within"] is String)
            #expect((envelope["rule"] as? [String: Any])?["within"] is String)
        }
        #expect(PhotoCollection.decodeRule(#"{"match":"most"}"#) == nil)
    }

    @Test func aSmartCollectionGetsAnotherRule() throws {
        let (smart, manual) = try catalog.dbPool.write { db in
            (try PhotoCollection.create(db, name: "Alt", rule: PhotoFilter(cameraModel: "ILCE-7M2")),
             try PhotoCollection.create(db, name: "Auswahl"))
        }
        let rule = PhotoFilter(within: [PhotoFilter(text: "c.cr2"), PhotoFilter(text: "d.cr2")], match: .any)
        try catalog.dbPool.write { db in
            for id in [smart, manual] { try PhotoCollection.update(db, id: id, name: "Neu", rule: rule) }
        }
        let after = try summaries()
        #expect(after.first { $0.id == smart }?.name == "Neu")
        #expect(after.first { $0.id == smart }?.rule == rule)
        #expect(after.first { $0.id == smart }?.photoCount == 2)
        // One the user fills by hand has no rule to change.
        #expect(after.first { $0.id == manual }?.kind == .manual)
        #expect(after.first { $0.id == manual }?.name == "Auswahl")
    }

    private func rate(_ stars: [String: Int]) throws {
        for (name, rating) in stars {
            let photo = try ids(name)
            try catalog.dbPool.write { db in try Asset.setRating(db, assetIds: photo, rating: rating) }
        }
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
