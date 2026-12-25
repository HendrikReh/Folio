import Foundation
import GRDB
import Testing

@testable import FolioCatalog

@Suite struct KeywordTests: CatalogSuite {
    let catalog: Catalog
    let islandFolderId: Int64

    init() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "folio-tests-\(UUID().uuidString).folio", directoryHint: .isDirectory)
        catalog = try Catalog(url: url)

        islandFolderId = try catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "VOL-K", name: "Extern")
            let island = try Folder.findOrCreate(db, volumeId: volumeId, path: "Reisen/Island")
            let sport = try Folder.findOrCreate(db, volumeId: volumeId, path: "Sport")

            func add(_ name: String, folder: Int64, day: Int) throws {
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
                try ExifRecord(assetId: try #require(asset.id)).insert(db)
            }

            try add("a.ARW", folder: island, day: 1)
            try add("b.ARW", folder: island, day: 2)
            try add("c.CR2", folder: island, day: 3)
            try add("d.CR2", folder: sport, day: 4)
            return island
        }
    }

    private func keywordId(_ name: String) throws -> Int64 {
        try #require(
            try catalog.dbPool.read { db in
                try KeywordSummary.fetchSummaries(db).first { $0.name == name }?.id
            }
        )
    }

    private func assign(_ keywords: [String], to photos: String...) throws {
        let all = try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        let assetIds = photos.map { name in all.first { $0.fileName == name }!.id }
        try catalog.dbPool.write { db in try Keyword.assign(db, names: keywords, to: assetIds) }
    }

    @Test func namesAreTidiedAndComparedWithoutCase() throws {
        #expect(Keyword.clean("  Wasser \t fall \n") == "Wasser fall")
        // "ö" as "o" plus a combining mark, the way macOS often stores it.
        #expect(Keyword.clean("Vo\u{308}gel") == "V\u{F6}gel")
        #expect(Keyword.split("Island, Wasserfall;  ,\nNordlicht ") == ["Island", "Wasserfall", "Nordlicht"])

        let ids = try catalog.dbPool.write { db in
            [
                try Keyword.findOrCreate(db, name: "Ägypten"),
                try Keyword.findOrCreate(db, name: " ägypten "),
                try Keyword.findOrCreate(db, name: "ÄGYPTEN"),
                try Keyword.findOrCreate(db, name: "Agypten"),
                try Keyword.findOrCreate(db, name: "   "),
            ]
        }
        #expect(ids[0] != nil)
        #expect(ids[1] == ids[0])
        #expect(ids[2] == ids[0])
        #expect(ids[3] != ids[0])
        #expect(ids[4] == nil)
        // The spelling that came first stays.
        let summaries = try catalog.dbPool.read(KeywordSummary.fetchSummaries)
        #expect(summaries.map(\.name) == ["Agypten", "Ägypten"])
        #expect(summaries.map(\.photoCount) == [0, 0])
    }

    @Test func assigningAddsAndNeverDoubles() throws {
        try assign(["Island", "Wasserfall"], to: "a.ARW", "b.ARW")
        try assign(["island", "Nordlicht"], to: "b.ARW", "c.CR2")

        let summaries = try catalog.dbPool.read(KeywordSummary.fetchSummaries)
        #expect(summaries.map(\.name) == ["Island", "Nordlicht", "Wasserfall"])
        #expect(summaries.map(\.photoCount) == [3, 2, 2])

        // For a selection: how many of the selected photos carry each keyword.
        let selection = try ids("a.ARW", "b.ARW")
        let onSelection = try catalog.dbPool.read { db in
            try KeywordSummary.fetch(db, assetIds: selection)
        }
        #expect(onSelection.map(\.name) == ["Island", "Nordlicht", "Wasserfall"])
        #expect(onSelection.map(\.photoCount) == [2, 1, 2])
        #expect(try catalog.dbPool.read { db in try KeywordSummary.fetch(db, assetIds: []) }.isEmpty)
    }

    @Test func removingTakesTheKeywordOffThosePhotosOnly() throws {
        try assign(["Island"], to: "a.ARW", "b.ARW", "c.CR2")
        let island = try keywordId("Island")
        let photo = try ids("b.ARW")
        try catalog.dbPool.write { db in try Keyword.remove(db, keywordId: island, from: photo) }

        #expect(try names(PhotoFilter(keywordId: island)) == ["a.ARW", "c.CR2"])
        #expect(try names(PhotoFilter()).count == 4)
    }

    @Test func filterByKeywordCombinesWithTheRest() throws {
        try assign(["Island"], to: "a.ARW", "b.ARW", "d.CR2")
        try assign(["Nordlicht"], to: "b.ARW")
        let island = try keywordId("Island")
        let nordlicht = try keywordId("Nordlicht")

        #expect(try names(PhotoFilter(keywordId: island)) == ["a.ARW", "b.ARW", "d.CR2"])
        #expect(try names(PhotoFilter(folderId: islandFolderId, keywordId: island)) == ["a.ARW", "b.ARW"])
        #expect(PhotoFilter(keywordId: island).narrowsWithinScope)
        // A keyword as scope, narrowed by another keyword in the filter bar.
        let both = PhotoFilter(within: [PhotoFilter(keywordId: island)], keywordId: nordlicht)
        #expect(try names(both) == ["b.ARW"])
        #expect(both.scope == PhotoFilter(within: [PhotoFilter(keywordId: island)]))
    }

    @Test func textSearchFindsKeywords() throws {
        try assign(["Ägypten", "Wasserfall 100%"], to: "a.ARW")
        try assign(["Nordlicht"], to: "d.CR2")

        #expect(try names(PhotoFilter(text: "ägypt")) == ["a.ARW"])
        #expect(try names(PhotoFilter(text: "ÄGYPTEN wasserfall")) == ["a.ARW"])
        // One term may match the folder and the other a keyword.
        #expect(try names(PhotoFilter(text: "sport nordlicht")) == ["d.CR2"])
        // LIKE wildcards in the text are taken literally.
        #expect(try names(PhotoFilter(text: "100%")) == ["a.ARW"])
        #expect(try names(PhotoFilter(text: "_")).isEmpty)
        #expect(try names(PhotoFilter(text: "gibtsnicht")).isEmpty)
    }

    @Test func renameChangesTheNameOnEveryPhoto() throws {
        try assign(["Wasserfal"], to: "a.ARW", "b.ARW")
        let id = try keywordId("Wasserfal")
        let result = try catalog.dbPool.write { db in try Keyword.rename(db, id: id, name: " Wasserfall ") }

        #expect(result == id)
        let summaries = try catalog.dbPool.read(KeywordSummary.fetchSummaries)
        #expect(summaries.map(\.name) == ["Wasserfall"])
        #expect(try names(PhotoFilter(text: "wasserfall")) == ["a.ARW", "b.ARW"])

        // Only the case changes: still the same keyword.
        try catalog.dbPool.write { db in _ = try Keyword.rename(db, id: id, name: "WASSERFALL") }
        #expect(try catalog.dbPool.read(KeywordSummary.fetchSummaries).map(\.name) == ["WASSERFALL"])
        // An empty name changes nothing.
        try catalog.dbPool.write { db in _ = try Keyword.rename(db, id: id, name: "  ") }
        #expect(try catalog.dbPool.read(KeywordSummary.fetchSummaries).map(\.name) == ["WASSERFALL"])
    }

    @Test func renameToAnExistingKeywordMergesTheTwo() throws {
        try assign(["Vogel"], to: "a.ARW", "b.ARW")
        try assign(["Vögel"], to: "b.ARW", "c.CR2")
        let vogel = try keywordId("Vogel")
        let voegel = try keywordId("Vögel")

        let result = try catalog.dbPool.write { db in try Keyword.rename(db, id: vogel, name: "vögel") }

        #expect(result == voegel)
        let summaries = try catalog.dbPool.read(KeywordSummary.fetchSummaries)
        #expect(summaries.map(\.name) == ["Vögel"])
        #expect(summaries.map(\.photoCount) == [3])
        #expect(try names(PhotoFilter(keywordId: voegel)) == ["a.ARW", "b.ARW", "c.CR2"])
    }

    @Test func deletingAKeywordOrAPhotoCleansUp() throws {
        try assign(["Island", "Nordlicht"], to: "a.ARW", "b.ARW")
        let island = try keywordId("Island")
        let photo = try ids("a.ARW")

        try catalog.dbPool.write { db in
            try Keyword.delete(db, id: island)
            try Asset.deleteOne(db, key: photo[0])
        }

        let summaries = try catalog.dbPool.read(KeywordSummary.fetchSummaries)
        #expect(summaries.map(\.name) == ["Nordlicht"])
        #expect(summaries.map(\.photoCount) == [1])
        #expect(try names(PhotoFilter()).count == 3)
        // A filter on the deleted keyword, e.g. in a smart collection's rule, matches nothing.
        #expect(try names(PhotoFilter(keywordId: island)).isEmpty)
    }

    @Test func facetsListTheKeywordsOfTheScope() throws {
        try assign(["Island"], to: "a.ARW", "b.ARW")
        try assign(["Handball"], to: "d.CR2")
        try catalog.dbPool.write { db in _ = try Keyword.findOrCreate(db, name: "Unbenutzt") }
        let island = try keywordId("Island")

        let (all, folder) = try catalog.dbPool.read { db in
            (
                try FilterFacets.fetch(db),
                // The filter bar's own choice must not shrink the list it is chosen from.
                try FilterFacets.fetch(db, scope: PhotoFilter(folderId: islandFolderId, keywordId: island))
            )
        }
        #expect(all.keywords.map(\.name) == ["Handball", "Island"])
        #expect(all.keywords.map(\.photoCount) == [1, 2])
        #expect(folder.keywords.map(\.name) == ["Island"])
    }

    @Test func detailListsKeywordsByName() throws {
        try assign(["Wasserfall", "island", "Ägypten"], to: "a.ARW")
        let photos = try ids("a.ARW", "b.ARW")
        let (with, without) = try catalog.dbPool.read { db in
            (try PhotoDetail.fetch(db, assetId: photos[0]), try PhotoDetail.fetch(db, assetId: photos[1]))
        }
        #expect(with?.keywords == ["island", "Wasserfall", "Ägypten"])
        #expect(without?.keywords == [])
    }

    @Test func smartCollectionRulesKeepTheKeyword() throws {
        try assign(["Island"], to: "a.ARW")
        let island = try keywordId("Island")
        let rule = PhotoFilter(keywordId: island, minimumRating: 0)
        #expect(PhotoCollection.decodeRule(try PhotoCollection.encode(rule)) == rule)

        let id = try catalog.dbPool.write { db in try PhotoCollection.create(db, name: "Island", rule: rule) }
        try assign(["Island"], to: "c.CR2")
        let summary = try #require(
            try catalog.dbPool.read(CollectionSummary.fetchSummaries).first { $0.id == id })
        #expect(summary.photoCount == 2)
    }

    @Test func aRuleJoinsSeveralKeywords() throws {
        try assign(["Island", "Wasserfall"], to: "a.ARW")
        try assign(["Island"], to: "b.ARW")
        try catalog.dbPool.write { [photo = try ids("c.CR2")] db in
            try Keyword.assign(db, paths: [["Wasserfall", "Skógafoss"]], to: photo)
        }
        let keywords = [PhotoFilter(keywordId: try keywordId("Island")), PhotoFilter(keywordId: try keywordId("Wasserfall"))]
        // c.CR2 carries only the keyword below “Wasserfall”.
        for (match, expected) in [
            (RuleMatch.all, ["a.ARW"]), (.any, ["a.ARW", "b.ARW", "c.CR2"]), (.noneOf, ["d.CR2"]),
        ] {
            #expect(try sortedNames(PhotoFilter(within: [PhotoFilter(within: keywords, match: match)])) == expected)
        }
        // One of the two keywords and a rating, as from a smart collection narrowed further.
        let rated = try ids("b.ARW", "d.CR2")
        try catalog.dbPool.write { db in try Asset.setRating(db, assetIds: rated, rating: 4) }
        let taken = PhotoFilter(within: [PhotoFilter(within: keywords, match: .any)], minimumRating: 4).takenApart
        #expect(try sortedNames(PhotoFilter(within: taken.conditions, match: taken.match)) == ["b.ARW"])
    }

    @Test func existingCatalogsGetTheKeywordTables() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "folio-tests-\(UUID().uuidString).folio", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        do {
            let old = try DatabaseQueue(path: url.appending(path: "catalog.sqlite").path)
            try Catalog.migrator.migrate(old, upTo: "v2-collections")
            // Written out: `PhotoCollection` knows columns that came later.
            try old.write { db in
                try db.execute(
                    sql: "INSERT INTO collection (kind, name, createdAt) VALUES ('manual', 'Alt', ?)",
                    arguments: [Date.now])
            }
        }

        let reopened = try Catalog(url: url)
        let (collections, keywords) = try reopened.dbPool.read { db in
            (try CollectionSummary.fetchSummaries(db), try KeywordSummary.fetchSummaries(db))
        }
        #expect(collections.map(\.name) == ["Alt"])
        #expect(keywords.isEmpty)
    }
}
