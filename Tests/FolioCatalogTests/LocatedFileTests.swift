import FolioCore
import Foundation
import GRDB
import Testing

@testable import FolioCatalog

@Suite struct LocatedFileTests {
    /// Every read model that names an original finds it on the right volume, in a folder
    /// as well as in the root of the volume, where the folder's path is empty.
    @Test func everyRecordSaysWhereItsOriginalLives() throws {
        let catalog = try Catalog(url: SearchTests.temporaryCatalogURL())
        let ids = try catalog.dbPool.write { db in
            let ids = try [("VOL-A", "Reisen/Island", "a.cr2"), ("VOL-B", "", "b.cr2")].map { uuid, path, name in
                let volumeId = try Volume.findOrCreate(db, uuid: uuid, name: uuid)
                let folderId = try Folder.findOrCreate(db, volumeId: volumeId, path: path)
                return try SearchTests.add(db, name, folder: folderId, make: nil, camera: nil, lens: nil)
            }
            var settings = DevelopSettings()
            settings.tone.exposure = 1
            for id in ids { try Edit.save(db, assetId: id, settings: settings) }
            try Asset.setFlag(db, assetIds: ids, flag: .rejected)
            var developer = ExternalDeveloper(name: "Test", appPath: "/Applications/Test.app")
            try developer.insert(db)
            try ExternalHandoff.record(db, assetIds: ids, developerId: try #require(developer.id))
            return ids
        }

        try catalog.dbPool.read { db in
            let records: [(String, [any LocatedFile])] = [
                ("PhotoDetail", try ids.compactMap { try PhotoDetail.fetch(db, assetId: $0) }),
                ("AssetFile", try AssetFile.fetch(db, assetIds: ids)),
                ("PreviewRequest", try PreviewRequest.locate(db, assetIds: ids, level: .full)),
                ("Edit.Pending", try Edit.pending(db, limit: 10)),
                ("ExternalHandoff", try ExternalHandoff.fetchAll(db)),
                ("HandoffOriginal", try HandoffOriginal.fetch(db, assetIds: ids)),
                ("ResultOriginal", try ResultOriginal.fetchAll(db)),
            ]
            for (name, files) in records {
                let places = Set(files.map { $0.volumeUUID + ":" + $0.relativePath })
                #expect(places == ["VOL-A:Reisen/Island/a.cr2", "VOL-B:b.cr2"], "\(name)")
                #expect(files.count == 2, "\(name)")
            }
            #expect(
                try CatalogFile.fetch(db, volumeUUID: "VOL-A", folderPath: "Reisen/Island").mapValues(\.assetId)
                    == ["a.cr2": ids[0]])
            #expect(
                try CatalogFile.fetch(db, volumeUUID: "VOL-B", folderPath: "").mapValues(\.assetId)
                    == ["b.cr2": ids[1]])
        }

        let excluded = try catalog.dbPool.write { db in
            _ = try Asset.excludeRejected(db, assetIds: ids)
            return try ExcludedFile.fetchAll(db)
        }
        #expect(excluded.map { $0.volumeUUID + ":" + $0.relativePath } == ["VOL-A:Reisen/Island/a.cr2", "VOL-B:b.cr2"])
    }
}
