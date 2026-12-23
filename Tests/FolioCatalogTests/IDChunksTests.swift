import FolioCore
import Foundation
import GRDB
import Testing

@testable import FolioCatalog

@Suite struct IDChunksTests {
    @Test(arguments: [(0, []), (1, [1]), (5_000, [5_000]), (5_001, [5_000, 1]), (12_000, [5_000, 5_000, 2_000])])
    func chunksHoldEveryIdOnceAndInOrder(count: Int, sizes: [Int]) {
        let ids = (0..<count).map(Int64.init)
        var chunks: [[Int64]] = []
        ids.forEachChunk { chunks.append($0) }
        #expect(chunks.map(\.count) == sizes)
        #expect(chunks.flatMap { $0 } == ids)
    }

    /// The first and the last id are photos, more ids than one statement takes lie in
    /// between. Whatever works on a selection has to reach both ends of it.
    @Test func aSelectionLongerThanOneChunkIsHandledToItsEnd() throws {
        let catalog = try Catalog(url: SearchTests.temporaryCatalogURL())
        try catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "VOL-C", name: "Extern")
            let folderId = try Folder.findOrCreate(db, volumeId: volumeId, path: "")
            let photos = try ["a.cr2", "b.cr2"].map { name in
                try SearchTests.add(db, name, folder: folderId, make: nil, camera: nil, lens: nil)
            }
            let ids = [photos[1]] + (1_000_000..<1_012_000) + [photos[0]]

            // In the order asked for, not in that of the catalog. Unknown ids are left out.
            #expect(try AssetFile.fetch(db, assetIds: ids).map(\.fileName) == ["b.cr2", "a.cr2"])

            try Asset.setRating(db, assetIds: ids, rating: 4)
            #expect(try Int.fetchAll(db, sql: "SELECT rating FROM asset") == [4, 4])

            for id in photos { try PhotoAnalysis.save(db, assetId: id, featurePrint: nil, faceCount: 0) }
            try PhotoAnalysis.forget(db, assetIds: ids)
            #expect(try PhotoAnalysis.analysedCount(db) == 0)

            let collection = try PhotoCollection.create(db, name: "Auswahl")
            try PhotoCollection.add(db, assetIds: photos, to: collection)
            try PhotoCollection.remove(db, assetIds: ids, from: collection)
            #expect(try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM collectionAsset") == 0)
        }
    }
}
