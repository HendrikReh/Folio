import Foundation
import GRDB
import Testing

@testable import FolioCatalog

@Suite struct AnalysisTests: CatalogSuite {
    let catalog: Catalog

    init() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "folio-analysis-\(UUID().uuidString).folio", directoryHint: .isDirectory)
        catalog = try Catalog(url: url)
    }

    /// Adds a photo, with a place if one is given, and returns its id.
    @discardableResult
    private func add(_ name: String, latitude: Double? = nil, longitude: Double? = nil) throws -> Int64 {
        try catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "VOL-A", name: "Extern")
            let folderId = try Folder.findOrCreate(db, volumeId: volumeId, path: "Reisen")
            return try Self.add(db, name, folder: folderId, latitude: latitude, longitude: longitude)
        }
    }

    @discardableResult
    private static func add(
        _ db: Database, _ name: String, folder: Int64, latitude: Double?, longitude: Double?
    ) throws -> Int64 {
        var file = FileRecord(folderId: folder, name: name, size: 1, mtime: .now, partialHash: name)
        try file.insert(db)
        var asset = Asset(
            uuid: UUID().uuidString.lowercased(), fileId: try #require(file.id), captureTime: nil, width: nil,
            height: nil)
        try asset.insert(db)
        let assetId = try #require(asset.id)
        try ExifRecord(
            assetId: assetId, cameraModel: "Canon EOS-1D X", gpsLatitude: latitude, gpsLongitude: longitude
        ).insert(db)
        return assetId
    }

    @Test func anAreaMatchesThePhotosTakenInside() throws {
        try add("reykjavik.jpg", latitude: 64.15, longitude: -21.94)
        try add("akureyri.jpg", latitude: 65.68, longitude: -18.09)
        try add("berlin.jpg", latitude: 52.52, longitude: 13.40)
        try add("ohne-ort.jpg")

        let iceland = GeoArea(minLatitude: 63, maxLatitude: 67, minLongitude: -25, maxLongitude: -13)
        #expect(try sortedNames(PhotoFilter(area: iceland)) == ["akureyri.jpg", "reykjavik.jpg"])
        #expect(PhotoFilter(area: iceland).narrowsWithinScope)

        // The map asks without the area and gets every photo that has a place.
        let points = try catalog.dbPool.read { db in try GeoPoint.fetch(db, filter: PhotoFilter(area: iceland)) }
        #expect(points.count == 3)
    }

    @Test func aClusterHoldsExactlyThePhotosItCounts() throws {
        try add("a.jpg", latitude: 64.15, longitude: -21.94)
        try add("b.jpg", latitude: 64.16, longitude: -21.93)
        try add("c.jpg", latitude: 52.52, longitude: 13.40)
        let points = try catalog.dbPool.read { db in try GeoPoint.fetch(db, filter: PhotoFilter()) }

        let coarse = GeoCluster.make(points, cellSize: 5)
        #expect(coarse.map(\.count).sorted() == [1, 2])
        let pair = try #require(coarse.first { $0.count == 2 })
        #expect(try sortedNames(PhotoFilter(area: pair.area)) == ["a.jpg", "b.jpg"])
        #expect(abs(pair.latitude - 64.155) < 0.001)

        // Zoomed in far enough, every photo stands by itself.
        #expect(GeoCluster.make(points, cellSize: 0.001).count == 3)
        #expect(GeoCluster.make([], cellSize: 1).isEmpty)
    }

    /// Up to 0.12.0 a photo taken without GPS reception counted as taken at 0°/0°.
    @Test func existingCatalogsForgetPlacesWithoutReception() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "folio-places-\(UUID().uuidString).folio", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        do {
            var configuration = Configuration()
            configuration.prepareDatabase { db in db.add(function: SearchIndex.foldFunction) }
            let old = try DatabaseQueue(
                path: url.appending(path: "catalog.sqlite").path, configuration: configuration)
            try Catalog.migrator.migrate(old, upTo: "v20-excluded-files")
            try old.write { db in
                let volumeId = try Volume.findOrCreate(db, uuid: "VOL-OLD", name: "Alt")
                let folder = try Folder.findOrCreate(db, volumeId: volumeId, path: "Fotos")
                for (name, latitude, longitude) in [
                    ("ohne-empfang.cr2", 0.0, 0.0), ("aequator.cr2", 0, 32.45), ("nullmeridian.cr2", 51.48, 0),
                ] {
                    try Self.add(db, name, folder: folder, latitude: latitude, longitude: longitude)
                }
            }
        }

        let reopened = try Catalog(url: url)

        let records = try reopened.dbPool.read { db in try ExifRecord.order(Column("assetId")).fetchAll(db) }
        #expect(records.map(\.gpsLatitude) == [nil, 0, 51.48])
        #expect(records.map(\.gpsLongitude) == [nil, 32.45, 0])
        #expect(records.allSatisfy { $0.cameraModel == "Canon EOS-1D X" })
    }

    @Test func aListOfPhotosAndTheFaceFilterNarrowTheGrid() throws {
        let portrait = try add("portrait.jpg")
        let group = try add("gruppe.jpg")
        let landscape = try add("landschaft.jpg")
        try add("neu.jpg")
        try catalog.dbPool.write { db in
            try PhotoAnalysis.save(db, assetId: portrait, featurePrint: nil, faceCount: 1)
            try PhotoAnalysis.save(db, assetId: group, featurePrint: nil, faceCount: 4)
            try PhotoAnalysis.save(db, assetId: landscape, featurePrint: nil, faceCount: 0)
        }

        #expect(try sortedNames(PhotoFilter(hasFaces: true)) == ["gruppe.jpg", "portrait.jpg"])
        // A photo nobody looked at is neither with nor without faces.
        #expect(try sortedNames(PhotoFilter(hasFaces: false)) == ["landschaft.jpg"])
        #expect(try sortedNames(PhotoFilter(assetIds: [portrait, landscape])) == ["landschaft.jpg", "portrait.jpg"])
        #expect(try sortedNames(PhotoFilter(assetIds: [])) == [])
    }

    @Test func rulesStoredBeforeTheNewPartsStillLoadAndNewOnesSurvive() throws {
        let old = try JSONDecoder().decode(PhotoFilter.self, from: Data(#"{"minimumRating":3}"#.utf8))
        #expect(old.area == nil && old.assetIds == nil && old.hasFaces == nil && old.minimumRating == 3)

        let rule = PhotoFilter(
            area: GeoArea(minLatitude: 1, maxLatitude: 2, minLongitude: 3, maxLongitude: 4), hasFaces: true)
        let again = try JSONDecoder().decode(PhotoFilter.self, from: try JSONEncoder().encode(rule))
        #expect(again == rule)
    }

    @Test func similarPhotosComeMostSimilarFirst() throws {
        let reference = try add("referenz.jpg")
        let close = try add("nah.jpg")
        let closer = try add("naeher.jpg")
        let other = try add("anders.jpg")
        let unreadable = try add("unlesbar.jpg")
        try add("neu.jpg")
        try catalog.dbPool.write { db in
            try PhotoAnalysis.save(db, assetId: reference, featurePrint: PhotoAnalysis.pack([1, 0, 0, 0]), faceCount: 0)
            try PhotoAnalysis.save(db, assetId: close, featurePrint: PhotoAnalysis.pack([0.8, 0.6, 0, 0]), faceCount: 0)
            // Only the direction counts, not the length.
            try PhotoAnalysis.save(db, assetId: closer, featurePrint: PhotoAnalysis.pack([9, 1, 0, 0]), faceCount: 0)
            try PhotoAnalysis.save(db, assetId: other, featurePrint: PhotoAnalysis.pack([0, 0, 1, 0]), faceCount: 0)
            try PhotoAnalysis.save(db, assetId: unreadable, featurePrint: nil, faceCount: 0)
        }

        let similar = try catalog.dbPool.read { db in try PhotoAnalysis.similar(db, to: reference) }
        #expect(similar.map(\.assetId) == [closer, close])
        #expect(abs(similar[1].similarity - 0.8) < 0.02)
        #expect(try catalog.dbPool.read { db in try PhotoAnalysis.similar(db, to: unreadable) }.isEmpty)
        #expect(try catalog.dbPool.read { db in try PhotoAnalysis.similar(db, to: reference, limit: 1) }.count == 1)
    }

    /// The matrix product gives what comparing two prints one at a time gives, also
    /// across the chunks it reads, and leaves out prints it cannot compare.
    @Test func comparingManyPrintsAtOnceAgreesWithOnePair() throws {
        var random = SplitMix(seed: 42)
        func makePrint() -> Data { PhotoAnalysis.pack((0..<64).map { _ in Float(random.next(200)) - 100 }) }
        let references = (0..<5).map { _ in makePrint() }
        let others = (0..<300).map { _ in makePrint() } + [Data(count: 64), Data(count: 12)]
        var matrix = PrintMatrix(length: 64)
        let added = references.map { matrix.append($0) }
        let refused = [matrix.append(Data(count: 64)), matrix.append(Data(count: 12))]
        #expect(added == [true, true, true, true, true] && refused == [false, false] && matrix.rows == 5)

        let found = try catalog.dbPool.read { db in
            let values = others.enumerated().map { "(\($0.offset), x'\($0.element.map { String(format: "%02x", $0) }.joined())')" }
            let rows = try Row.fetchCursor(db, sql: "VALUES " + values.joined(separator: ", "))
            return try matrix.bestMatches(rows, minimum: -1, chunk: 64)
        }
        #expect(found.map(\.id) == Array(0..<300))
        for (id, value) in found {
            let expected = references.map { PhotoAnalysis.similarity($0, others[Int(id)]) }.max()!
            #expect(abs(value - expected) < 1e-5)
        }
    }

    @Test func theWorkListIsWhatWasNotLookedAtAndFollowsThePhotos() throws {
        let first = try add("eins.jpg")
        let second = try add("zwei.jpg")
        #expect(try catalog.dbPool.read { db in try PhotoAnalysis.isEnabled(db) } == false)
        #expect(try catalog.dbPool.read { db in try PhotoAnalysis.pendingCount(db) } == 2)

        try catalog.dbPool.write { db in
            try PhotoAnalysis.setEnabled(db, true)
            try PhotoAnalysis.save(db, assetId: first, featurePrint: PhotoAnalysis.pack([1, 2]), faceCount: 2)
            // Saving again replaces what was found.
            try PhotoAnalysis.save(db, assetId: first, featurePrint: PhotoAnalysis.pack([1, 2]), faceCount: 3)
        }
        #expect(try catalog.dbPool.read { db in try PhotoAnalysis.isEnabled(db) })
        #expect(try catalog.dbPool.read { db in try PhotoAnalysis.pending(db, limit: 10).map(\.assetId) } == [second])
        #expect(try catalog.dbPool.read { db in try PhotoAnalysis.faceCount(db, assetId: first) } == 3)

        // A photo that changed is looked at again, and a removed one leaves nothing.
        try catalog.dbPool.write { db in try PhotoAnalysis.forget(db, assetIds: [first]) }
        #expect(try catalog.dbPool.read { db in try PhotoAnalysis.pendingCount(db) } == 2)
        try catalog.dbPool.write { db in
            try PhotoAnalysis.save(db, assetId: second, featurePrint: nil, faceCount: 0)
            try Asset.remove(db, assetIds: [second])
        }
        #expect(try catalog.dbPool.read { db in try PhotoAnalysis.analysedCount(db) } == 0)
    }
}
