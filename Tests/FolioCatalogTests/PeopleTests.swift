import Foundation
import GRDB
import Testing

@testable import FolioCatalog

/// Faces the analysis kept, named as people.
@Suite struct PeopleTests {
    let catalog: Catalog

    init() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "folio-tests-\(UUID().uuidString).folio", directoryHint: .isDirectory)
        catalog = try Catalog(url: url)
        try catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "VOL-P", name: "Extern")
            let folder = try Folder.findOrCreate(db, volumeId: volumeId, path: "Familie")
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

    private func id(_ name: String) throws -> Int64 {
        let all = try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        return try #require(all.first { $0.fileName == name }).id
    }

    private func names(_ filter: PhotoFilter) throws -> [String] {
        try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db, filter: filter) }.map(\.fileName)
    }

    private func faces(of name: String) throws -> [FaceInfo] {
        let assetId = try id(name)
        return try catalog.dbPool.read { db in try FaceInfo.fetch(db, assetId: assetId) }
    }

    /// A feature print that points mostly along `axis`, a little along `lean`.
    private func print(_ axis: Int, lean: Int = 7, by amount: Float = 0) -> Data {
        var vector = [Float](repeating: 0, count: 8)
        vector[axis] = 1
        vector[lean] += amount
        return PhotoAnalysis.pack(vector)
    }

    private func keep(_ name: String, _ faces: [(CGRect, Data?)]) throws {
        let assetId = try id(name)
        try catalog.dbPool.write { db in
            try PhotoAnalysis.save(db, assetId: assetId, featurePrint: nil, faceCount: faces.count)
            try People.keep(db, assetId: assetId, faces: faces.map { People.FoundFace(rect: $0.0, featurePrint: $0.1) })
        }
    }

    @Test func countsTellFacesPeopleAndPlacesApart() throws {
        func counts() throws -> [Int] {
            try catalog.dbPool.read { db in
                [
                    try PhotoAnalysis.withFacesCount(db), try People.faceCount(db), try People.unnamedFaceCount(db),
                    try People.count(db), try ExifRecord.withPlaceCount(db),
                ]
            }
        }
        #expect(try counts() == [0, 0, 0, 0, 0])
        let place = CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.3)
        try keep("a.jpg", [(place, nil), (place.offsetBy(dx: 0.4, dy: 0), nil)])
        try keep("b.jpg", [(place, nil)])
        try keep("c.jpg", [])
        let (face, photo) = (try faces(of: "a.jpg")[0], try id("d.jpg"))
        try catalog.dbPool.write { db in
            _ = try People.name(db, faceId: face.id, as: "Anna")
            try db.execute(
                sql: "UPDATE exif SET gpsLatitude = 0, gpsLongitude = 0 WHERE assetId = ?", arguments: [photo])
        }
        #expect(try counts() == [2, 3, 2, 1, 1])
    }

    @Test func namedFacesMakePeopleThatFilterAndSearchFind() throws {
        try keep("a.jpg", [(CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.3), print(0))])
        try keep("b.jpg", [(CGRect(x: 0.5, y: 0.2, width: 0.2, height: 0.3), print(0))])
        try keep("c.jpg", [(CGRect(x: 0.5, y: 0.2, width: 0.2, height: 0.3), print(1))])
        let (a, b) = (try faces(of: "a.jpg")[0], try faces(of: "b.jpg")[0])
        let anna = try catalog.dbPool.write { db in
            let first = try People.name(db, faceId: a.id, as: " Anna ")
            let second = try People.name(db, faceId: b.id, as: "anna")
            #expect(first == second)
            #expect(try People.name(db, faceId: a.id, as: "  ") == nil)
            return try #require(first)
        }
        let people = try catalog.dbPool.read(PersonSummary.fetchAll)
        #expect(people.map(\.name) == ["Anna"])
        #expect(people.map(\.photoCount) == [2])
        #expect(try faces(of: "a.jpg").map(\.personName) == ["Anna"])

        #expect(try names(PhotoFilter(personId: anna)) == ["a.jpg", "b.jpg"])
        #expect(try names(PhotoFilter(text: "anna")) == ["a.jpg", "b.jpg"])
        // A rule that names a person reads back.
        let rule = try JSONDecoder().decode(PhotoFilter.self, from: JSONEncoder().encode(PhotoFilter(personId: anna)))
        #expect(rule.personId == anna)

        // The search follows a new name and a name taken off.
        try catalog.dbPool.write { db in
            try People.rename(db, personId: anna, to: "Anna Maria")
            try People.unname(db, faceId: b.id)
        }
        #expect(try names(PhotoFilter(text: "maria")) == ["a.jpg"])
        try catalog.dbPool.write { db in try People.delete(db, personId: anna) }
        #expect(try names(PhotoFilter(text: "maria")).isEmpty)
        #expect(try faces(of: "a.jpg").map(\.personName) == [nil])
    }

    @Test func lookingAgainKeepsNamedFacesAndReplacesTheOthers() throws {
        let left = CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.3)
        let right = CGRect(x: 0.6, y: 0.1, width: 0.2, height: 0.3)
        try keep("a.jpg", [(left, print(0)), (right, print(1))])
        let named = try faces(of: "a.jpg")[0]
        try catalog.dbPool.write { db in _ = try People.name(db, faceId: named.id, as: "Ben") }

        // The same two faces, found a little differently.
        try keep("a.jpg", [(left.offsetBy(dx: 0.01, dy: 0), print(0)), (right.offsetBy(dx: 0, dy: 0.01), print(1))])
        let after = try faces(of: "a.jpg")
        #expect(after.count == 2)
        #expect(after[0].id == named.id && after[0].personName == "Ben")
        #expect(after[1].personName == nil)
        #expect(abs(after[1].y - 0.11) < 1e-9)
        let assetId = try id("a.jpg")
        #expect(try catalog.dbPool.read { db in try PhotoAnalysis.faceCount(db, assetId: assetId) } == 2)
    }

    @Test func suggestionsRankByLikenessAndLeaveOutWhatWasRejected() throws {
        try keep("a.jpg", [(CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.3), print(0))])
        try keep("b.jpg", [(CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.3), print(0, by: 0.2))])
        try keep("c.jpg", [(CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.3), print(0, by: 0.6))])
        try keep("d.jpg", [(CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.3), print(2))])
        let clara = try faces(of: "a.jpg")[0].id
        let person = try catalog.dbPool.write { db in try #require(try People.name(db, faceId: clara, as: "Clara")) }
        let (b, c, d) = (try faces(of: "b.jpg")[0], try faces(of: "c.jpg")[0], try faces(of: "d.jpg")[0])

        let ranked = try catalog.dbPool.read { db in try People.suggestions(db, for: person) }
        #expect(ranked.map(\.face.id) == [b.id, c.id, d.id])
        #expect(ranked[0].similarity > ranked[1].similarity)
        #expect(ranked.allSatisfy { $0.personName == "Clara" })
        let close = try catalog.dbPool.read { db in try People.suggestions(db, for: person, minimumSimilarity: 0.5) }
        #expect(close.map(\.face.id) == [b.id, c.id])

        // The loupe's guess: only a face that is alike enough.
        #expect(try catalog.dbPool.read { db in try People.guess(db, faceId: b.id) }?.personId == person)
        #expect(try catalog.dbPool.read { db in try People.guess(db, faceId: d.id) } == nil)

        // "Not Clara" for b: never suggested as her again, and naming it undoes that.
        try catalog.dbPool.write { db in try People.reject(db, faceIds: [b.id], personId: person) }
        #expect(try catalog.dbPool.read { db in try People.suggestions(db, for: person) }.map(\.face.id) == [c.id, d.id])
        #expect(try catalog.dbPool.read { db in try People.guess(db, faceId: b.id) } == nil)
        try catalog.dbPool.write { db in try People.name(db, faceIds: [b.id], personId: person) }
        try catalog.dbPool.write { db in try People.unname(db, faceId: b.id) }
        #expect(try catalog.dbPool.read { db in try People.suggestions(db, for: person) }.first?.face.id == b.id)
    }

    /// The People view names and rejects many faces at once. Only those change, and a
    /// face named as someone else keeps its name when it is rejected.
    @Test func namingAndRejectingReachEveryFaceOfASelectionAndNoOther() throws {
        let box = CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.3)
        for name in ["a.jpg", "b.jpg", "c.jpg", "d.jpg"] { try keep(name, [(box, print(0))]) }
        let all = try ["a.jpg", "b.jpg", "c.jpg", "d.jpg"].map { try faces(of: $0)[0].id }
        func people() throws -> [String?] {
            try ["a.jpg", "b.jpg", "c.jpg", "d.jpg"].map { try faces(of: $0)[0].personName }
        }
        func rejected() throws -> [Int64] {
            try catalog.dbPool.read { db in try Int64.fetchAll(db, sql: "SELECT faceId FROM faceRejection ORDER BY faceId") }
        }

        let (anna, ben) = try catalog.dbPool.write { db in
            (try #require(try People.person(db, named: "Anna")), try #require(try People.person(db, named: "Ben")))
        }
        try catalog.dbPool.write { db in
            try People.name(db, faceIds: Array(all[0...1]), personId: anna)
            try People.name(db, faceIds: [all[2]], personId: ben)
        }
        #expect(try people() == ["Anna", "Anna", "Ben", nil])

        try catalog.dbPool.write { db in try People.reject(db, faceIds: Array(all[1...3]), personId: anna) }
        #expect(try people() == ["Anna", nil, "Ben", nil])
        #expect(try rejected() == Array(all[1...3]))

        try catalog.dbPool.write { db in try People.name(db, faceIds: Array(all[1...2]), personId: anna) }
        #expect(try people() == ["Anna", "Anna", "Anna", nil])
        #expect(try rejected() == [all[3]])
    }

    @Test func nobodyIsSuggestedTwiceInOnePhoto() throws {
        // Two people side by side often look more alike to the feature print than one
        // person on two days.
        let left = CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.3)
        let right = CGRect(x: 0.6, y: 0.1, width: 0.2, height: 0.3)
        try keep("a.jpg", [(left, print(0)), (right, print(0, by: 0.1))])
        try keep("b.jpg", [(left, print(0, by: 0.5))])
        let (named, beside) = (try faces(of: "a.jpg")[0].id, try faces(of: "a.jpg")[1].id)
        let other = try faces(of: "b.jpg")[0].id
        let person = try catalog.dbPool.write { db in try #require(try People.name(db, faceId: named, as: "Frieda")) }

        #expect(try catalog.dbPool.read { db in try People.suggestions(db, for: person) }.map(\.face.id) == [other])
        #expect(try catalog.dbPool.read { db in try People.guess(db, faceId: beside) } == nil)
        #expect(try catalog.dbPool.read { db in try People.guess(db, faceId: other, minimumSimilarity: 0) }?.personId == person)
    }

    @Test func renamingToAnotherPersonsNameMakesThemOne() throws {
        try keep("a.jpg", [(CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.3), print(0))])
        try keep("b.jpg", [(CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.3), print(1))])
        let (a, b) = (try faces(of: "a.jpg")[0].id, try faces(of: "b.jpg")[0].id)
        let (first, second) = try catalog.dbPool.write { db in
            (try #require(try People.name(db, faceId: a, as: "Dora")), try #require(try People.name(db, faceId: b, as: "Doro")))
        }
        let remaining = try catalog.dbPool.write { db in try People.rename(db, personId: second, to: "DORA") }
        #expect(remaining == first)
        let people = try catalog.dbPool.read(PersonSummary.fetchAll)
        #expect(people.map(\.name) == ["Dora"])
        #expect(people.map(\.photoCount) == [2])
    }

    @Test func photosAnalysedBeforeFacesWereKeptAreLookedAtAgain() throws {
        let (a, b) = (try id("a.jpg"), try id("b.jpg"))
        try catalog.dbPool.write { db in
            try PhotoAnalysis.save(db, assetId: a, featurePrint: nil, faceCount: 2)
            try PhotoAnalysis.save(db, assetId: b, featurePrint: nil, faceCount: 0)
        }
        let pending = { try self.catalog.dbPool.read { db in try People.pendingFaces(db, limit: 10).map(\.assetId) } }
        #expect(try pending() == [a])
        #expect(try catalog.dbPool.read(People.pendingFacesCount) == 1)
        try catalog.dbPool.write { db in try People.markFacesKept(db, assetId: a) }
        #expect(try pending().isEmpty)
        // The count stays as it was.
        #expect(try catalog.dbPool.read { db in try PhotoAnalysis.faceCount(db, assetId: a) } == 2)
    }

    @Test func aPhotoThatLeavesTakesItsFacesAlong() throws {
        try keep("a.jpg", [(CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.3), print(0))])
        let face = try faces(of: "a.jpg")[0].id
        try catalog.dbPool.write { db in _ = try People.name(db, faceId: face, as: "Emil") }
        let assetId = try id("a.jpg")
        try catalog.dbPool.write { db in try db.execute(sql: "DELETE FROM asset WHERE id = ?", arguments: [assetId]) }
        #expect(try catalog.dbPool.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM face") } == 0)
        #expect(try catalog.dbPool.read(PersonSummary.fetchAll).map(\.photoCount) == [0])
    }
}
