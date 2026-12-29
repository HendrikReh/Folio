import Foundation
import GRDB
import Testing

@testable import FolioCatalog

@Suite struct CleanupTests: CatalogSuite {
    let catalog: Catalog
    let archive: Int64
    let copies: Int64

    init() throws {
        catalog = try Catalog(url: SearchTests.temporaryCatalogURL())
        (archive, copies) = try catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "VOL-C", name: "Extern")
            return (
                try Folder.findOrCreate(db, volumeId: volumeId, path: "Archiv/Island"),
                try Folder.findOrCreate(db, volumeId: volumeId, path: "Kopien")
            )
        }
    }

    /// Adds a photo. Photos with the same `content` are exact duplicates.
    @discardableResult
    private func add(_ name: String, folder: Int64, content: String, rating: Int = 0, flag: PhotoFlag = .unflagged)
        throws -> Int64
    {
        try catalog.dbPool.write { db in
            var file = FileRecord(folderId: folder, name: name, size: 1, mtime: .now, partialHash: content)
            try file.insert(db)
            var asset = Asset(
                uuid: UUID().uuidString.lowercased(),
                fileId: try #require(file.id),
                captureTime: try PhotoFilterTests.day(2016, 8, 1),
                width: nil,
                height: nil,
                rating: rating,
                flag: flag.rawValue
            )
            try asset.insert(db)
            let id = try #require(asset.id)
            try ExifRecord(assetId: id).insert(db)
            return id
        }
    }

    /// Synthetic rows use the fixture content itself as their verified identity.
    @discardableResult
    private static func rejectFixtureCopies(_ db: Database) throws -> Int {
        let hashes = try String.fetchAll(db, sql: "SELECT partialHash FROM file")
        return try Duplicates.rejectSurplus(db, verified: Set(hashes))
    }

    private func photo(_ id: Int64) throws -> GridPhoto {
        try #require(try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }.first { $0.id == id })
    }

    private func summary() throws -> CleanupSummary {
        try catalog.dbPool.read(CleanupSummary.fetch)
    }

    @Test func emptyCatalogHasNothingToCleanUp() throws {
        #expect(try summary() == CleanupSummary())
        #expect(try catalog.dbPool.write { db in try Self.rejectFixtureCopies(db) } == 0)
    }

    @Test func findsPhotosWithTheSameContent() throws {
        try add("a.CR2", folder: archive, content: "A")
        try add("a Kopie.CR2", folder: copies, content: "A")
        try add("a (2).CR2", folder: copies, content: "A")
        try add("b.CR2", folder: archive, content: "B")
        try add("b.CR2", folder: copies, content: "B")
        try add("c.CR2", folder: archive, content: "C")
        try add("x.CR2", folder: archive, content: "X", flag: .rejected)

        let duplicates = PhotoFilter(duplicatesOnly: true)
        #expect(try sortedNames(duplicates) == ["a (2).CR2", "a Kopie.CR2", "a.CR2", "b.CR2", "b.CR2"])
        #expect(duplicates.narrowsWithinScope)
        // As a scope, the way the sidebar sets it, narrowed by the filter bar.
        let scope = PhotoFilter(within: [duplicates])
        #expect(!scope.narrowsWithinScope)
        #expect(try sortedNames(PhotoFilter(folderId: copies, within: [duplicates])) == ["a (2).CR2", "a Kopie.CR2", "b.CR2"])
        #expect(try sortedNames(PhotoFilter(within: [duplicates], text: "kopie")) == ["a (2).CR2", "a Kopie.CR2", "b.CR2"])

        #expect(
            try summary()
                == CleanupSummary(rejectedCount: 1, duplicateCount: 5, duplicateGroupCount: 2, surplusCount: 3))
    }

    @Test func rejectsEveryCopyButTheBest() throws {
        let plain = try add("a.CR2", folder: archive, content: "A")
        let rated = try add("a Kopie.CR2", folder: copies, content: "A", rating: 3)
        let picked = try add("b.CR2", folder: copies, content: "B", flag: .picked)
        let first = try add("b.CR2", folder: archive, content: "B", rating: 5)
        let single = try add("c.CR2", folder: archive, content: "C")

        let rejected = try catalog.dbPool.write { db in try Self.rejectFixtureCopies(db) }
        #expect(rejected == 2)
        // The better rated copy stays; a picked copy stays and takes the best rating.
        #expect(try photo(rated).flag == .unflagged)
        #expect(try photo(plain).flag == .rejected)
        #expect(try photo(picked).flag == .picked)
        #expect(try photo(picked).rating == 5)
        #expect(try photo(first).flag == .rejected)
        #expect(try photo(single).flag == .unflagged)

        #expect(
            try summary()
                == CleanupSummary(rejectedCount: 2, duplicateCount: 4, duplicateGroupCount: 2, surplusCount: 0))
        // Doing it again changes nothing.
        #expect(try catalog.dbPool.write { db in try Self.rejectFixtureCopies(db) } == 0)
        #expect(try photo(rated).flag == .unflagged)
    }

    @Test func theCopyThatStaysWasImportedFirstIfNothingElseDecides() throws {
        let first = try add("a.CR2", folder: archive, content: "A")
        let second = try add("a.CR2", folder: copies, content: "A")
        let tagged = try add("b.CR2", folder: copies, content: "B")
        let untagged = try add("b.CR2", folder: archive, content: "B")
        try catalog.dbPool.write { db in
            try Keyword.assign(db, names: ["Island"], to: [tagged])
            try Self.rejectFixtureCopies(db)
        }
        #expect(try photo(first).flag == .unflagged)
        #expect(try photo(second).flag == .rejected)
        // Before the order of import, the number of keywords decides.
        #expect(try photo(tagged).flag == .unflagged)
        #expect(try photo(untagged).flag == .rejected)
    }

    @Test func theCopyThatStaysInheritsKeywordsAndCollections() throws {
        let keeper = try add("a.CR2", folder: archive, content: "A", rating: 4)
        let copy = try add("a.CR2", folder: copies, content: "A")
        let collection = try catalog.dbPool.write { db in
            try Keyword.assign(db, names: ["Island"], to: [keeper, copy])
            try Keyword.assign(db, names: ["Gletscher"], to: [copy])
            let collection = try PhotoCollection.create(db, name: "Beste")
            try PhotoCollection.add(db, assetIds: [copy], to: collection)
            try Self.rejectFixtureCopies(db)
            return collection
        }

        let detail = try #require(try catalog.dbPool.read { db in try PhotoDetail.fetch(db, assetId: keeper) })
        #expect(detail.keywords == ["Gletscher", "Island"])
        #expect(try sortedNames(PhotoFilter(collectionId: collection)) == ["a.CR2", "a.CR2"])
        #expect(try sortedNames(PhotoFilter(collectionId: collection, flag: .unflagged)) == ["a.CR2"])
        // The search knows the inherited keyword at once.
        #expect(try sortedNames(PhotoFilter(text: "gletscher", flag: .unflagged)) == ["a.CR2"])
    }

    @Test func aGroupThatIsRejectedAsAWholeStaysThatWay() throws {
        let one = try add("a.CR2", folder: archive, content: "A", flag: .rejected)
        let two = try add("a.CR2", folder: copies, content: "A", flag: .rejected)
        #expect(try summary().surplusCount == 0)
        #expect(try catalog.dbPool.write { db in try Self.rejectFixtureCopies(db) } == 0)
        #expect(try photo(one).flag == .rejected)
        #expect(try photo(two).flag == .rejected)
    }

    @Test func onlyRejectedPhotosAreExcluded() throws {
        let rejected = try add("a.CR2", folder: archive, content: "A", flag: .rejected)
        let kept = try add("b.CR2", folder: archive, content: "B")
        let (uuids, files, inFolder) = try catalog.dbPool.write { db in
            (
                try Asset.excludeRejected(db, assetIds: [rejected, kept, 9_999]), try ExcludedFile.fetchAll(db),
                try ExcludedFile.fetch(db, volumeUUID: "VOL-C", folderPath: "Archiv/Island")
            )
        }
        #expect(uuids.count == 1)
        #expect(files.map(\.relativePath) == ["Archiv/Island/a.CR2"])
        #expect(files.first?.volumeUUID == "VOL-C" && files.first?.partialHash == "A")
        #expect(inFolder["a.CR2"] == files.first)
        #expect(try sortedNames(PhotoFilter()) == ["b.CR2"])
        #expect(try summary() == CleanupSummary(excludedCount: 1))
    }

    @Test func removedPhotosLeaveNothingBehind() throws {
        let gone = try add("a.CR2", folder: archive, content: "A")
        let stays = try add("b.CR2", folder: archive, content: "B")
        try catalog.dbPool.write { db in
            try Keyword.assign(db, names: ["Island"], to: [gone, stays])
            let collection = try PhotoCollection.create(db, name: "Beste")
            try PhotoCollection.add(db, assetIds: [gone, stays], to: collection)
            try Asset.remove(db, assetIds: [gone])
        }

        #expect(try sortedNames(PhotoFilter()) == ["b.CR2"])
        #expect(try sortedNames(PhotoFilter(text: "island")) == ["b.CR2"])
        let counts = try catalog.dbPool.read { db in
            try ["file", "asset", "exif", "assetKeyword", "collectionAsset", "assetSearch"].map {
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \($0)") ?? -1
            }
        }
        #expect(counts == [1, 1, 1, 1, 1, 1])
        // The keyword itself stays, as it does when it is taken off its last photo.
        #expect(try catalog.dbPool.read(KeywordSummary.fetchSummaries).map(\.photoCount) == [1])
    }

    @Test func damagedFilesAreFound() throws {
        let cut = try add("a.CR2", folder: archive, content: "A")
        let foreign = try add("b.CR2", folder: copies, content: "B")
        try add("c.CR2", folder: archive, content: "C")
        let damaged = PhotoFilter(within: [PhotoFilter(damagedOnly: true)])
        #expect(try sortedNames(damaged) == [])

        try catalog.dbPool.write { db in
            try Asset.setDamage(db, assetId: cut, damage: .truncated)
            try Asset.setDamage(db, assetId: foreign, damage: .corrupt)
        }
        #expect(try sortedNames(damaged) == ["a.CR2", "b.CR2"])
        #expect(try sortedNames(PhotoFilter(folderId: copies, damagedOnly: true)) == ["b.CR2"])
        #expect(try sortedNames(PhotoFilter(within: [PhotoFilter(damagedOnly: true)], match: .noneOf)) == ["c.CR2"])
        #expect(PhotoFilter(damagedOnly: true).narrowsWithinScope)
        #expect(try summary().damagedCount == 2)
        let details = try catalog.dbPool.read { db in
            try [cut, foreign].map { try PhotoDetail.fetch(db, assetId: $0)?.damage }
        }
        #expect(details == [.truncated, .corrupt])

        try catalog.dbPool.write { db in try Asset.setDamage(db, assetId: cut, damage: nil) }
        #expect(try sortedNames(damaged) == ["b.CR2"])
    }

    @Test func storedRulesKeepWorking() throws {
        let rule = PhotoFilter(within: [PhotoFilter(duplicatesOnly: true)], minimumRating: 2)
        let decoded = try JSONDecoder().decode(PhotoFilter.self, from: JSONEncoder().encode(rule))
        #expect(decoded == rule)
        // A rule stored before the filter knew duplicates.
        let old = try JSONDecoder().decode(PhotoFilter.self, from: Data(#"{"text":"island","within":[]}"#.utf8))
        #expect(!old.duplicatesOnly && !old.damagedOnly)
        #expect(old.text == "island")
    }
}
