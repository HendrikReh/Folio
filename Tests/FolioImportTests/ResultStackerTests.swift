import Foundation
import GRDB
import ImageIO
import Testing

@testable import FolioCatalog
@testable import FolioImport
import FolioRender

/// Results of a RAW developer that Folio did not wait for. The RAWs are JPEGs under
/// another name, which ImageIO reads all the same.
extension ImporterTests {
    private static let pureRAW = "DxO PureRAW 4"
    private static let shot = "2016:08:14 10:00:00"

    private func make(_ path: String, date: String = shot, by software: String? = nil, age: TimeInterval = 600) throws {
        let url = photos.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if url.pathExtension == "dng" {
            // The catalog takes only a real DNG under this name.
            let picture = photos.appending(path: "picture.jpg")
            try makeJPEG(named: "picture.jpg", date: date, software: software)
            let source = try #require(CGImageSourceCreateWithURL(picture as CFURL, nil))
            try LinearDNG.write(
                try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)), properties: try properties(of: picture),
                to: url)
            try FileManager.default.removeItem(at: picture)
        } else {
            try makeJPEG(named: path, date: date, software: software)
        }
        try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(-age)], ofItemAtPath: url.path)
    }

    @discardableResult
    private func add(_ paths: String...) async throws -> ImportProgress {
        try await Importer(catalog: catalog).addSelection(paths.map { photos.appending(path: $0) })
    }

    /// The original of each photo that has one, by path below the photo folder.
    private func origins() async throws -> [String: String] {
        try await catalog.dbPool.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT file.name, folder.path AS folder, source.name AS sourceName, sourceFolder.path AS sourceFolder
                    FROM asset
                    JOIN file ON file.id = asset.fileId
                    JOIN folder ON folder.id = file.folderId
                    JOIN asset AS original ON original.id = asset.derivedFromId
                    JOIN file AS source ON source.id = original.fileId
                    JOIN folder AS sourceFolder ON sourceFolder.id = source.folderId
                    """)
            func path(_ folder: String, _ name: String) -> String {
                let last = (folder as NSString).lastPathComponent
                return last == "2016-08 Island" ? name : "\(last)/\(name)"
            }
            return Dictionary(uniqueKeysWithValues: rows.map {
                (path($0["folder"], $0["name"]), path($0["sourceFolder"], $0["sourceName"]))
            })
        }
    }

    private func shown() async throws -> [String] {
        try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db, collapsingStacks: true) }.map(\.fileName).sorted()
    }

    @Test func aResultFindsItsRawWhicheverCameFirst() async throws {
        try make("a.cr2")
        try make("a.jpg")
        try make("DxO/a-DxO.jpg", by: Self.pureRAW)
        try make("b.cr2", date: "2016:08:14 11:00:00")
        try make("DxO/b-DxO.jpg", date: "2016:08:14 11:00:00", by: Self.pureRAW)

        // Both at once, as when the whole shoot is imported.
        let both = try await add("a.cr2", "a.jpg", "DxO/a-DxO.jpg")
        #expect(both.stacked == 1)
        #expect(both.summary.contains("RAW"), "\(both.summary)")

        // The result alone, as PureRAW hands it over, and its RAW later on.
        #expect(try await add("DxO/b-DxO.jpg").stacked == 0)
        #expect(try await add("b.cr2").stacked == 1)

        #expect(try await origins() == ["DxO/a-DxO.jpg": "a.cr2", "DxO/b-DxO.jpg": "b.cr2"])
        #expect(try await shown() == ["a-DxO.jpg", "a.jpg", "b-DxO.jpg"])

        // Taken apart by hand it stays so, also when PureRAW writes the file again.
        let raw = try await assetId(named: "a.cr2")
        try await catalog.dbPool.write { db in try PhotoStack.ungroup(db, assetIds: [raw]) }
        try make("DxO/a-DxO.jpg", by: Self.pureRAW, age: 60)
        let again = try await add("a.cr2", "DxO/a-DxO.jpg")
        #expect(again.updated == 1 && again.stacked == 0)
    }

    @Test func onlyAFileThatNamesARawDeveloperIsAResult() async throws {
        try make("a.cr2")
        try make("a-1.jpg")
        try make("a-2.jpg", by: "Folio")
        try make("a-3.jpg", by: "Optics Lab 7.2 (Macintosh)")
        try make("a-4.jpg", date: "2017:08:14 10:00:30", by: Self.pureRAW)
        try make("ab-DxO.jpg", by: Self.pureRAW)
        #expect(try await add("a.cr2", "a-1.jpg", "a-2.jpg", "a-3.jpg", "a-4.jpg", "ab-DxO.jpg").stacked == 0)

        // Set up in the settings, another developer counts as well.
        try await catalog.dbPool.write { db in
            var lab = ExternalDeveloper(name: "Mein Labor", appPath: "/Applications/Optics Lab 8.app")
            try lab.insert(db)
        }
        let result = try await ExternalCollector(catalog: catalog).collectAll()
        #expect(result.collected == 1)
        #expect(try await origins() == ["a-3.jpg": "a.cr2"])
    }

    @Test func aSecondResultGoesOnTheRawAndNotOnTheFirst() async throws {
        try make("DxO/a-DxO.dng", by: Self.pureRAW, age: 900)
        // Without its RAW the first result is a RAW like any other to its file type.
        #expect(try await add("DxO/a-DxO.dng").stacked == 0)
        try make("DxO/a-DxO-1.dng", by: Self.pureRAW, age: 300)
        #expect(try await add("DxO/a-DxO-1.dng").stacked == 0)

        try make("a.cr2")
        #expect(try await add("a.cr2").stacked == 2)
        #expect(try await origins() == ["DxO/a-DxO.dng": "a.cr2", "DxO/a-DxO-1.dng": "a.cr2"])
        // The newer one lies on top.
        #expect(try await shown() == ["a-DxO-1.dng"])
    }

    @Test func aCopyOfTheRawElsewhereDoesNotGetInTheWay() async throws {
        for folder in ["Shoot", "Backup", "Backup 2"] { try make("\(folder)/a.cr2") }
        try make("Shoot/DxO/a-DxO.jpg", by: Self.pureRAW)
        let near = try await add("Shoot", "Backup", "Backup 2")
        #expect(near.stacked == 1 && near.ambiguous.isEmpty)
        #expect(try await origins() == ["DxO/a-DxO.jpg": "Shoot/a.cr2"])

        // From a folder for all results nothing says which copy it was.
        try make("Results/a-DxO.jpg", by: Self.pureRAW)
        let far = try await add("Results/a-DxO.jpg")
        #expect(far.stacked == 0 && far.ambiguous == ["a-DxO.jpg"])
    }

    /// Handed out by Folio, written to a place Folio does not watch, and handed back.
    @Test func aResultThatComesAnotherWayEndsTheWait() async throws {
        try make("a.cr2")
        try make("b.cr2", date: "2016:08:14 11:00:00")
        try await add("a.cr2", "b.cr2")
        let ids = [try await assetId(named: "a.cr2"), try await assetId(named: "b.cr2")]
        try await catalog.dbPool.write { db in
            var pureRAW = ExternalDeveloper(name: "PureRAW", appPath: "/Applications/DxO PureRAW 4.app")
            try pureRAW.insert(db)
            var other = ExternalDeveloper(name: "Labor", appPath: "/Applications/Optics Lab 8.app")
            try other.insert(db)
            let sent = Date.now.addingTimeInterval(-600)
            for developer in [pureRAW, other] {
                try ExternalHandoff.record(db, assetIds: ids, developerId: try #require(developer.id), at: sent)
            }
        }
        // `b` has only a result from before it was handed out.
        try make("Anderswo/a-DxO.jpg", by: Self.pureRAW, age: 60)
        try make("Anderswo/b-DxO.jpg", date: "2016:08:14 11:00:00", by: Self.pureRAW, age: 3_600)

        #expect(try await add("Anderswo").stacked == 2)

        let waiting = try await catalog.dbPool.read(ExternalHandoff.fetchAll).filter { $0.collectedAt == nil }
        #expect(waiting.map(\.fileName).sorted() == ["a.cr2", "b.cr2", "b.cr2"])
    }

    @Test func olderResultsAreFoundBesideTheirRawAndAnywhereInTheCatalog() async throws {
        try await catalog.dbPool.write { db in
            var pureRAW = ExternalDeveloper(
                name: "PureRAW", appPath: "/Applications/DxO PureRAW 4.app", outputKind: .besideOriginal, outputPath: "")
            try pureRAW.insert(db)
        }
        for (name, hour) in [("a", 10), ("b", 11), ("c", 12)] { try make("\(name).cr2", date: "2016:08:14 \(hour):00:00") }
        try make("Früher/b-DxO.jpg", date: "2016:08:14 11:00:00", by: Self.pureRAW)
        try make("Früher/c-DxO.jpg", date: "2016:08:14 12:00:00", by: Self.pureRAW)
        // As a catalog from before Folio recognised results has them.
        _ = try await Importer(catalog: catalog).addFiles(
            ["a.cr2", "b.cr2", "c.cr2", "Früher/b-DxO.jpg", "Früher/c-DxO.jpg"].map { photos.appending(path: $0) })
        // Beside the RAW lie two results the catalog does not know, and the camera's JPEG.
        try make("a.jpg")
        try make("a-DxO.dng", by: Self.pureRAW, age: 900)
        try make("a-DxO-1.dng", by: Self.pureRAW, age: 300)
        #expect(try await origins().isEmpty)

        let result = try await ExternalCollector(catalog: catalog).collectAll()

        #expect(result.collected == 4 && result.unmatched == 0 && result.failures.isEmpty, "\(result.summary)")
        #expect(try await origins() == [
            "a-DxO.dng": "a.cr2", "a-DxO-1.dng": "a.cr2", "Früher/b-DxO.jpg": "b.cr2", "Früher/c-DxO.jpg": "c.cr2",
        ])
        #expect(try await shown() == ["a-DxO-1.dng", "b-DxO.jpg", "c-DxO.jpg"])
        #expect(try await ExternalCollector(catalog: catalog).collectAll().collected == 0)
    }

    @Test func importedFilesAndFoldersAreFoundAgain() async throws {
        try make("a.cr2")
        try make("DxO/a-DxO.jpg", by: Self.pureRAW)
        try make("b.jpg", date: "2016:08:14 11:00:00")
        try await add("a.cr2", "DxO", "b.jpg")
        let (raw, result) = (try await assetId(named: "a.cr2"), try await assetId(named: "a-DxO.jpg"))
        let other = try await assetId(named: "b.jpg")

        let found = try await ImportedPhotos.find(
            ["a.cr2", "b.jpg", "fehlt.jpg"].map { photos.appending(path: $0) }, in: catalog)
        #expect(Set(found.photos) == [.init(id: raw, coverId: result), .init(id: other)])
        #expect(found.folderIds.count == 1)
        let folder = try await ImportedPhotos.find([photos.appending(path: "DxO")], in: catalog)
        #expect(folder.photos.isEmpty && folder.folderIds.count == 1 && folder.folderIds != found.folderIds)
        #expect(try await ImportedPhotos.find([root.appending(path: "nie/x.jpg")], in: catalog) == ImportedPhotos())
    }
}
