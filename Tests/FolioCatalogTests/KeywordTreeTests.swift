import Foundation
import GRDB
import Testing

@testable import FolioCatalog

/// Keywords under keywords: "Animals › Birds › Eagle".
@Suite struct KeywordTreeTests {
    let catalog: Catalog

    init() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "folio-tests-\(UUID().uuidString).folio", directoryHint: .isDirectory)
        catalog = try Catalog(url: url)
        try catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "VOL-T", name: "Extern")
            let folder = try Folder.findOrCreate(db, volumeId: volumeId, path: "Tiere")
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

    private func ids(_ names: String...) throws -> [Int64] {
        let all = try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        return names.map { name in all.first { $0.fileName == name }!.id }
    }

    private func names(_ filter: PhotoFilter) throws -> [String] {
        try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db, filter: filter) }.map(\.fileName)
    }

    private func keyword(_ name: String) throws -> KeywordSummary {
        try #require(try catalog.dbPool.read(KeywordSummary.fetchSummaries).first { $0.name == name })
    }

    private func tree() throws -> KeywordTree {
        KeywordTree(try catalog.dbPool.read(KeywordSummary.fetchSummaries))
    }

    @Test func typedPathsPutKeywordsUnderOthers() throws {
        #expect(Keyword.splitPaths("Tiere > Vögel >  Adler, Island") == [["Tiere", "Vögel", "Adler"], ["Island"]])
        #expect(Keyword.splitPaths(" > , Orte >") == [["Orte"]])

        let photos = try ids("a.jpg")
        try catalog.dbPool.write { db in
            try Keyword.assign(db, paths: [["Tiere", "Vögel", "Adler"], ["tiere", "Säugetiere"]], to: photos)
        }
        let tree = try tree()
        let eagle = try keyword("Adler")
        #expect(tree.path(of: eagle.id) == ["Tiere", "Vögel", "Adler"])
        #expect(tree.pathText(of: eagle.id) == "Tiere › Vögel › Adler")
        #expect(try tree.children(of: keyword("Tiere").id).map(\.name) == ["Säugetiere", "Vögel"])
        #expect(try catalog.dbPool.read { db in try Keyword.path(db, id: eagle.id) } == ["Tiere", "Vögel", "Adler"])
        // Only the last keyword of a path goes onto the photo.
        #expect(try catalog.dbPool.read { db in try Keyword.names(db, assetId: photos[0]) } == ["Adler", "Säugetiere"])
    }

    @Test func aKeywordKeepsTheFirstPlaceItGot() throws {
        let photos = try ids("a.jpg")
        try catalog.dbPool.write { db in
            try Keyword.assign(db, names: ["Berlin"], to: photos)
            // Without a place yet, Berlin takes the one a path gives it.
            try Keyword.assign(db, paths: [["Orte", "Berlin"]], to: photos)
            // Once it has one, another path does not move it.
            try Keyword.assign(db, paths: [["Städte", "Berlin"]], to: photos)
        }
        #expect(try tree().path(of: keyword("Berlin").id) == ["Orte", "Berlin"])
    }

    @Test func choosingAKeywordShowsThePhotosBelowItToo() throws {
        let (a, b, c) = try (ids("a.jpg")[0], ids("b.jpg")[0], ids("c.jpg")[0])
        try catalog.dbPool.write { db in
            try Keyword.assign(db, paths: [["Tiere", "Vögel", "Adler"]], to: [a])
            try Keyword.assign(db, paths: [["Tiere", "Vögel"]], to: [b, a])
            try Keyword.assign(db, paths: [["Tiere"]], to: [c])
            try Keyword.assign(db, names: ["Island"], to: [c])
        }
        #expect(try names(PhotoFilter(keywordId: keyword("Tiere").id)) == ["a.jpg", "b.jpg", "c.jpg"])
        #expect(try names(PhotoFilter(keywordId: keyword("Vögel").id)) == ["a.jpg", "b.jpg"])
        #expect(try names(PhotoFilter(keywordId: keyword("Adler").id)) == ["a.jpg"])

        // The sidebar counts what choosing a keyword shows, each photo once.
        #expect(try keyword("Tiere").shownCount == 3)
        #expect(try keyword("Tiere").photoCount == 1)
        #expect(try keyword("Vögel").shownCount == 2)
        #expect(try keyword("Vögel").photoCount == 2)
        #expect(try keyword("Island").shownCount == 1)
    }

    @Test func aKeywordCannotGoBelowItself() throws {
        try catalog.dbPool.write { db in
            try Keyword.assign(db, paths: [["Tiere", "Vögel", "Adler"]], to: try ids("a.jpg"))
        }
        let (animals, birds, eagle) = try (keyword("Tiere").id, keyword("Vögel").id, keyword("Adler").id)
        let moved = try catalog.dbPool.write { db in
            [
                try Keyword.setParent(db, id: animals, parentId: eagle),
                try Keyword.setParent(db, id: animals, parentId: animals),
                try Keyword.setParent(db, id: eagle, parentId: animals),
                try Keyword.setParent(db, id: birds, parentId: nil),
            ]
        }
        #expect(moved == [false, false, true, true])
        let tree = try tree()
        #expect(tree.path(of: eagle) == ["Tiere", "Adler"])
        #expect(tree.path(of: birds) == ["Vögel"])
        #expect(tree.subtree(of: animals) == [animals, eagle])
        #expect(tree.flattened().map { "\($0.depth) \($0.summary.name)" } == ["0 Tiere", "1 Adler", "0 Vögel"])
    }

    @Test func deletingAKeywordMovesTheOnesBelowUp() throws {
        let photos = try ids("a.jpg", "b.jpg")
        try catalog.dbPool.write { db in
            try Keyword.assign(db, paths: [["Tiere", "Vögel", "Adler"], ["Tiere", "Vögel", "Möwe"]], to: photos)
            try Keyword.assign(db, paths: [["Tiere", "Vögel"]], to: [photos[0]])
        }
        try catalog.dbPool.write { db in try Keyword.delete(db, id: try keyword("Vögel").id) }
        let tree = try tree()
        #expect(tree.children(of: try keyword("Tiere").id).map(\.name) == ["Adler", "Möwe"])
        #expect(try catalog.dbPool.read { db in try Keyword.names(db, assetId: photos[0]) } == ["Adler", "Möwe"])
    }

    @Test func mergingByRenameTakesTheKeywordsBelowAlong() throws {
        let photos = try ids("a.jpg")
        try catalog.dbPool.write { db in
            try Keyword.assign(db, paths: [["Vögel", "Adler"], ["Tiere", "Säugetiere"]], to: photos)
        }
        // "Vögel" becomes "Tiere": the eagle now sits under Tiere.
        let remaining = try catalog.dbPool.write { db in try Keyword.rename(db, id: try keyword("Vögel").id, name: "tiere") }
        let tree = try tree()
        #expect(remaining == (try keyword("Tiere").id))
        #expect(tree.children(of: remaining).map(\.name) == ["Adler", "Säugetiere"])

        // Merging a keyword into one below it does not close a circle.
        try catalog.dbPool.write { db in
            try Keyword.assign(db, paths: [["Orte", "Island", "Reykjavík"]], to: photos)
        }
        let city = try catalog.dbPool.write { db in try Keyword.rename(db, id: try keyword("Orte").id, name: "Island") }
        let after = try self.tree()
        #expect(city == (try keyword("Island").id))
        #expect(after.path(of: city) == ["Island"])
        #expect(after.path(of: try keyword("Reykjavík").id) == ["Island", "Reykjavík"])
    }

    @Test func filesGiveKeywordsWithTheirParents() throws {
        let photos = try ids("a.jpg")
        try catalog.dbPool.write { db in
            try Keyword.assign(db, paths: [["Tiere", "Vögel", "Adler"], ["Island"]], to: photos)
        }
        let file = try catalog.dbPool.read { db in try Keyword.forFile(db, assetId: photos[0]) }
        #expect(file.names == ["Adler", "Island", "Tiere", "Vögel"])
        #expect(file.hierarchical == ["Island", "Tiere|Vögel|Adler"])
    }

    @Test func aFilesPathsAndPlainNamesBecomeOneSet() throws {
        // As Lightroom writes them: every name in the plain list, the paths beside it.
        let paths = Keyword.paths(
            names: ["Tiere", "Vögel", "Adler", "Island", "island"],
            hierarchical: ["Tiere|Vögel|Adler", "Tiere|Vögel"])
        #expect(paths == [["Tiere", "Vögel", "Adler"], ["Tiere", "Vögel"], ["Island"]])

        // A plain list with parents and no paths, as an export writes it, gives the
        // photo the keywords it had and not their parents.
        let photos = try ids("a.jpg", "b.jpg")
        try catalog.dbPool.write { db in
            try Keyword.assign(db, paths: [["Tiere", "Vögel", "Adler"]], to: [photos[0]])
            try Keyword.assign(
                db, paths: Keyword.paths(names: ["Adler", "Tiere", "Vögel", "Island"], hierarchical: []), to: [photos[1]])
        }
        #expect(try catalog.dbPool.read { db in try Keyword.names(db, assetId: photos[1]) } == ["Adler", "Island"])
    }

    @Test func movingAKeywordQueuesTheSidecarsBelowIt() throws {
        let photos = try ids("a.jpg", "b.jpg")
        try catalog.dbPool.write { db in
            try Keyword.assign(db, paths: [["Tiere", "Vögel", "Adler"]], to: [photos[0]])
            try Keyword.assign(db, names: ["Island"], to: [photos[1]])
            try db.execute(sql: "DELETE FROM sidecarPending")
        }
        let pending = { try self.catalog.dbPool.read { db in try Int64.fetchAll(db, sql: "SELECT assetId FROM sidecarPending") } }
        let moved = try catalog.dbPool.write { db in try Keyword.setParent(db, id: try keyword("Vögel").id, parentId: nil) }
        #expect(moved)
        #expect(try pending() == [photos[0]])

        try catalog.dbPool.write { db in try db.execute(sql: "DELETE FROM sidecarPending") }
        try catalog.dbPool.write { db in _ = try Keyword.rename(db, id: try keyword("Vögel").id, name: "Greifvögel") }
        #expect(try pending() == [photos[0]])
    }
}
