import CoreGraphics
import Foundation
import GRDB
import Testing

@testable import FolioCatalog
@testable import FolioCore

/// Title and description, and the people a sidecar or a file names: migration
/// `v13-captions`.
@Suite struct CaptionTests {
    let catalog: Catalog

    init() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "folio-tests-\(UUID().uuidString).folio", directoryHint: .isDirectory)
        catalog = try Catalog(url: url)
        try catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "VOL-C", name: "Extern")
            let folder = try Folder.findOrCreate(db, volumeId: volumeId, path: "Urlaub")
            for (index, name) in ["a.jpg", "b.jpg", "c.jpg"].enumerated() {
                var file = FileRecord(folderId: folder, name: name, size: 1, mtime: .now, partialHash: name)
                try file.insert(db)
                var asset = Asset(
                    uuid: UUID().uuidString.lowercased(), fileId: try #require(file.id),
                    captureTime: Date(timeIntervalSince1970: Double(index) * 86_400), width: 600, height: 400)
                try asset.insert(db)
            }
        }
    }

    private func id(_ name: String) throws -> Int64 {
        let all = try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        return try #require(all.first { $0.fileName == name }).id
    }

    private func names(_ filter: PhotoFilter) throws -> [String] {
        try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db, filter: filter) }.map(\.fileName).sorted()
    }

    private func pending() throws -> [Int64] {
        try catalog.dbPool.read { db in try Int64.fetchAll(db, sql: "SELECT assetId FROM sidecarPending ORDER BY assetId") }
    }

    private func clearPending() throws {
        try catalog.dbPool.write { db in try db.execute(sql: "DELETE FROM sidecarPending") }
    }

    @discardableResult
    private func addFace(
        _ name: String, rect: CGRect, person: String? = nil, print: Data? = nil
    ) throws -> Int64 {
        let assetId = try id(name)
        return try catalog.dbPool.write { db in
            try db.execute(
                sql: "INSERT INTO face (assetId, x, y, w, h, featurePrint) VALUES (?, ?, ?, ?, ?, ?)",
                arguments: [assetId, rect.minX, rect.minY, rect.width, rect.height, print])
            let faceId = db.lastInsertedRowID
            if let person { try People.name(db, faceId: faceId, as: person) }
            return faceId
        }
    }

    @Test func aTitleIsOneLineAndADescriptionKeepsItsLines() throws {
        let a = try id("a.jpg")
        try catalog.dbPool.write { db in
            try Asset.setTitle(db, assetIds: [a], title: "  Am\nStrand  ")
            try Asset.setCaption(db, assetIds: [a], caption: "\nZwei Kinder.\nDazu der Hund.\n ")
        }
        var detail = try #require(try catalog.dbPool.read { db in try PhotoDetail.fetch(db, assetId: a) })
        #expect(detail.title == "Am Strand")
        #expect(detail.caption == "Zwei Kinder.\nDazu der Hund.")

        // Blank removes them.
        try catalog.dbPool.write { db in
            try Asset.setTitle(db, assetIds: [a], title: "   ")
            try Asset.setCaption(db, assetIds: [a], caption: nil)
        }
        detail = try #require(try catalog.dbPool.read { db in try PhotoDetail.fetch(db, assetId: a) })
        #expect(detail.title == nil)
        #expect(detail.caption == nil)
    }

    @Test func theSearchFindsTitleAndDescription() throws {
        let (a, b) = (try id("a.jpg"), try id("b.jpg"))
        try catalog.dbPool.write { db in
            try Asset.setTitle(db, assetIds: [a], title: "Sonnenuntergang")
            try Asset.setCaption(db, assetIds: [b], caption: "Großmutter am Fjord")
        }
        #expect(try names(PhotoFilter(text: "sonnenunter")) == ["a.jpg"])
        #expect(try names(PhotoFilter(text: "grossmutter fjord")) == ["b.jpg"])

        // A changed title replaces the old one in the index.
        try catalog.dbPool.write { db in try Asset.setTitle(db, assetIds: [a], title: "Morgenrot") }
        #expect(try names(PhotoFilter(text: "sonnenunter")).isEmpty)
        #expect(try names(PhotoFilter(text: "morgenrot")) == ["a.jpg"])
    }

    @Test func theSummarySaysWhetherThePhotosShareTheirText() throws {
        let (a, b, c) = (try id("a.jpg"), try id("b.jpg"), try id("c.jpg"))
        try catalog.dbPool.write { db in
            try Asset.setTitle(db, assetIds: [a, b], title: "Strand")
            try Asset.setCaption(db, assetIds: [a], caption: "Nur eins")
        }
        let summary = try catalog.dbPool.read { db in
            (try CaptionSummary.fetch(db, assetIds: [a, b]), try CaptionSummary.fetch(db, assetIds: [a, b, c]))
        }
        #expect(summary.0 == CaptionSummary(title: "Strand", caption: nil, titleVaries: false, captionVaries: true))
        #expect(summary.1.titleVaries)
        #expect(summary.1.title == nil)
    }

    @Test func whatAFileBringsAlongFillsOnlyWhatIsEmpty() throws {
        let a = try id("a.jpg")
        try catalog.dbPool.write { db in
            try Asset.setTitle(db, assetIds: [a], title: "Meiner")
            try Asset.adoptCaptions(db, assetId: a, title: "Aus der Datei", caption: "  Auch aus der Datei ")
        }
        let detail = try #require(try catalog.dbPool.read { db in try PhotoDetail.fetch(db, assetId: a) })
        #expect(detail.title == "Meiner")
        #expect(detail.caption == "Auch aus der Datei")
    }

    @Test func textAndNamedFacesPutAPhotoOnTheSidecarList() throws {
        let (a, b, c) = (try id("a.jpg"), try id("b.jpg"), try id("c.jpg"))
        try clearPending()

        try catalog.dbPool.write { db in try Asset.setTitle(db, assetIds: [a], title: "Strand") }
        #expect(try pending() == [a])
        try clearPending()
        // The same title again changes nothing.
        try catalog.dbPool.write { db in try Asset.setTitle(db, assetIds: [a], title: "Strand") }
        #expect(try pending().isEmpty)

        // An unnamed face says nothing a sidecar holds; naming it does.
        let face = try addFace("b.jpg", rect: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2))
        #expect(try pending().isEmpty)
        _ = try catalog.dbPool.write { db in try People.name(db, faceId: face, as: "Anna") }
        #expect(try pending() == [b])
        try clearPending()

        // So do renaming the person, a named face that comes, one that goes, and unnaming.
        try addFace("c.jpg", rect: CGRect(x: 0.5, y: 0.1, width: 0.2, height: 0.2), person: "Anna")
        #expect(try pending() == [c])
        try clearPending()
        let anna = try #require(try catalog.dbPool.read { db in try PersonSummary.fetchAll(db) }.first).id
        _ = try catalog.dbPool.write { db in try People.rename(db, personId: anna, to: "Anna Maria") }
        #expect(try pending() == [b, c])
        try clearPending()
        try catalog.dbPool.write { db in try People.unname(db, faceId: face) }
        #expect(try pending() == [b])
        try clearPending()
        try catalog.dbPool.write { db in try db.execute(sql: "DELETE FROM face WHERE assetId = ?", arguments: [c]) }
        #expect(try pending() == [c])
    }

    @Test func switchingSidecarsOnQueuesPhotosWithTextOrPeople() throws {
        let (a, b) = (try id("a.jpg"), try id("b.jpg"))
        try catalog.dbPool.write { db in try Asset.setCaption(db, assetIds: [a], caption: "Text") }
        try addFace("b.jpg", rect: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2), person: "Ben")
        try addFace("c.jpg", rect: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2))
        try clearPending()

        try catalog.dbPool.write { db in try SidecarQueue.setEnabled(db, true) }

        #expect(try pending() == [a, b])
    }

    @Test func anOlderCatalogWithSidecarsOnQueuesItsNamedPeople() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "folio-tests-\(UUID().uuidString).folio", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var named: Int64 = 0
        do {
            // A catalog as 0.9.2 left it: sidecars on, one photo with a named face, one without.
            var configuration = Configuration()
            configuration.prepareDatabase { db in db.add(function: SearchIndex.foldFunction) }
            let old = try DatabaseQueue(path: url.appending(path: "catalog.sqlite").path, configuration: configuration)
            try Catalog.migrator.migrate(old, upTo: "v12-people")
            try old.write { db in
                // The switch as 0.9.2 set it; today's `setEnabled` knows columns that do not exist yet.
                try CatalogSetting.set(db, key: SidecarQueue.enabledKey, value: "1")
                let volumeId = try Volume.findOrCreate(db, uuid: "VOL-OLD", name: "Alt")
                let folder = try Folder.findOrCreate(db, volumeId: volumeId, path: "Familie")
                var ids: [Int64] = []
                for name in ["a.jpg", "b.jpg"] {
                    var file = FileRecord(folderId: folder, name: name, size: 1, mtime: .now, partialHash: name)
                    try file.insert(db)
                    var asset = Asset(
                        uuid: UUID().uuidString.lowercased(), fileId: try #require(file.id), captureTime: .now,
                        width: 600, height: 400)
                    try asset.insert(db)
                    ids.append(try #require(asset.id))
                }
                try db.execute(sql: "INSERT INTO person (name, foldedName) VALUES ('Anna', 'anna')")
                let anna = db.lastInsertedRowID
                for (assetId, personId) in [(ids[0], anna as Int64?), (ids[1], nil)] {
                    try db.execute(
                        sql: "INSERT INTO face (assetId, x, y, w, h, personId) VALUES (?, 0.1, 0.1, 0.2, 0.2, ?)",
                        arguments: [assetId, personId])
                }
                try db.execute(sql: "DELETE FROM sidecarPending")
                named = ids[0]
            }
        }

        let reopened = try Catalog(url: url)

        let pending = try reopened.dbPool.read { db in try Int64.fetchAll(db, sql: "SELECT assetId FROM sidecarPending") }
        #expect(pending == [named])
    }

    @Test func deletingAPersonPutsTheirPhotosOnTheSidecarList() throws {
        let a = try id("a.jpg")
        try addFace("a.jpg", rect: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2), person: "Anna")
        try clearPending()
        let anna = try #require(try catalog.dbPool.read { db in try PersonSummary.fetchAll(db) }.first).id

        try catalog.dbPool.write { db in try People.delete(db, personId: anna) }

        #expect(try pending() == [a])
    }

    @Test func facesFromAFileNameWhatFolioHasNotNamed() throws {
        let a = try id("a.jpg")
        // Folio found two faces; one of them is named already.
        let left = try addFace("a.jpg", rect: CGRect(x: 0.1, y: 0.2, width: 0.2, height: 0.3), person: "Anna")
        let right = try addFace("a.jpg", rect: CGRect(x: 0.6, y: 0.2, width: 0.2, height: 0.3))

        try catalog.dbPool.write { db in
            try People.adopt(
                db, assetId: a,
                faces: [
                    // Anna is on the photo already, wherever the file puts her.
                    NamedFace(name: "anna", rect: CGRect(x: 0.4, y: 0.4, width: 0.1, height: 0.1)),
                    // Ben lies on the face Folio found on the right.
                    NamedFace(name: "Ben", rect: CGRect(x: 0.62, y: 0.22, width: 0.2, height: 0.3)),
                    // Carla is a face Folio did not find; the part outside the picture goes.
                    NamedFace(name: "Carla", rect: CGRect(x: 0.9, y: -0.1, width: 0.2, height: 0.3)),
                    NamedFace(name: "  ", rect: CGRect(x: 0.3, y: 0.6, width: 0.1, height: 0.1)),
                ])
        }

        let faces = try catalog.dbPool.read { db in try FaceInfo.fetch(db, assetId: a) }
        #expect(faces.count == 3)
        #expect(faces.first { $0.id == left }?.personName == "Anna")
        #expect(faces.first { $0.id == right }?.personName == "Ben")
        let carla = try #require(faces.first { $0.personName == "Carla" })
        #expect(abs(carla.x - 0.9) < 1e-9 && abs(carla.y) < 1e-9)
        #expect(abs(carla.w - 0.1) < 1e-9 && abs(carla.h - 0.2) < 1e-9)

        // Read again, the same file adds nothing.
        try catalog.dbPool.write { db in
            try People.adopt(db, assetId: a, faces: [NamedFace(name: "Carla", rect: carla.rect)])
        }
        #expect(try catalog.dbPool.read { db in try FaceInfo.fetch(db, assetId: a) }.count == 3)
        #expect(try catalog.dbPool.read { db in try NamedFace.fetch(db, assetId: a) }.map(\.name) == ["Anna", "Ben", "Carla"])
    }

    @Test func theAnalysisGivesItsPrintToAFaceThatCameFromAFile() throws {
        let a = try id("a.jpg")
        let rect = CGRect(x: 0.3, y: 0.3, width: 0.2, height: 0.25)
        try catalog.dbPool.write { db in
            try PhotoAnalysis.save(db, assetId: a, featurePrint: nil, faceCount: 0)
            try People.adopt(db, assetId: a, faces: [NamedFace(name: "Anna", rect: rect)])
        }
        let print = PhotoAnalysis.pack([Float](repeating: 0.5, count: 16))

        try catalog.dbPool.write { db in
            try People.keep(
                db, assetId: a,
                faces: [
                    People.FoundFace(rect: rect.offsetBy(dx: 0.01, dy: 0), featurePrint: print),
                    People.FoundFace(rect: CGRect(x: 0.7, y: 0.3, width: 0.2, height: 0.25), featurePrint: print),
                ])
        }

        let rows = try catalog.dbPool.read { db in
            try Row.fetchAll(db, sql: "SELECT personId, featurePrint FROM face WHERE assetId = ? ORDER BY x", arguments: [a])
        }
        #expect(rows.count == 2)
        // The named face keeps its place and name and now has the print.
        #expect(rows[0]["personId"] as Int64? != nil)
        #expect(rows[0]["featurePrint"] as Data? == print)
        #expect(rows[1]["personId"] as Int64? == nil)
    }

    @Test func onlyAnUntouchedFrameKeepsFacesWhereARegionSays() throws {
        var file = AssetFile(
            assetId: 1, uuid: "u", volumeUUID: "v", folderPath: "", fileName: "a.jpg", captureTime: nil, rating: 0,
            flag: .unflagged, settingsJSON: nil)
        #expect(file.keepsFrame)
        var settings = DevelopSettings()
        settings.tone.exposure = 1
        file.settingsJSON = settings.json
        #expect(file.keepsFrame)
        settings.crop = DevelopSettings.Crop()
        file.settingsJSON = settings.json
        #expect(file.keepsFrame)
        settings.crop = DevelopSettings.Crop(x: 0, y: 0, w: 1, h: 1, turns: 1)
        file.settingsJSON = settings.json
        #expect(!file.keepsFrame)
        settings.crop = DevelopSettings.Crop(x: 0.1, y: 0, w: 0.8, h: 1)
        file.settingsJSON = settings.json
        #expect(!file.keepsFrame)
    }
}
