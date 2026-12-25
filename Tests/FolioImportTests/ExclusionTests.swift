import Foundation
import FolioCore
import GRDB
import Testing

@testable import FolioCatalog
@testable import FolioImport

/// Taking rejected photos out of the catalog. Their files are never touched, and they stay
/// out until the user asks for them.
extension ImporterTests {
    private func grid() async throws -> [GridPhoto] {
        try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
    }

    private func names() async throws -> [String] { try await grid().map(\.fileName).sorted() }

    private func excluded() async throws -> [String] {
        try await catalog.dbPool.read(ExcludedFile.fetchAll).map(\.fileName)
    }

    private func reject(_ names: String...) async throws {
        let ids = try await grid().filter { names.contains($0.fileName) }.map(\.id)
        try await catalog.dbPool.write { db in try Asset.setFlag(db, assetIds: ids, flag: .rejected) }
    }

    /// Every file below the photo folder with its content and dates.
    private func files() throws -> [String: [String]] {
        var files: [String: [String]] = [:]
        for name in try FileManager.default.subpathsOfDirectory(atPath: photos.path) {
            let url = photos.appending(path: name)
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else { continue }
            files[name] = [
                try Data(contentsOf: url).base64EncodedString(), "\(attributes[.modificationDate] ?? "")",
                "\(attributes[.creationDate] ?? "")", "\(attributes[.systemFileNumber] ?? "")",
            ]
        }
        return files
    }

    @Test func rejectedPhotosLeaveTheCatalogAndTheirFilesStay() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        try makeJPEG(named: "c.jpg", date: "2016:08:14 12:00:00")
        try sidecar(["Island"]).write(to: photos.appending(path: "a.jpg.xmp"))
        try sidecar(["Island"]).write(to: photos.appending(path: "c.jpg.xmp"))
        _ = try await Importer(catalog: catalog).addFolder(photos)
        try await reject("a.jpg", "b.jpg")
        let before = try await grid()
        let onDisk = try files()

        // Every photo is handed over. The one that is not rejected must be left alone.
        #expect(try await catalog.excludeRejected(assetIds: before.map(\.id)) == 2)

        #expect(try files() == onDisk)
        #expect(onDisk.count == 5)
        #expect(try await names() == ["c.jpg"])
        #expect(try await excluded() == ["a.jpg", "b.jpg"])
        for photo in before {
            let thumbnail = catalog.previews.thumbnailURL(for: photo.uuid).path
            #expect(FileManager.default.fileExists(atPath: thumbnail) == (photo.fileName == "c.jpg"))
        }
        let (indexed, summary) = try await catalog.dbPool.read { db in
            (try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM assetSearch"), try CleanupSummary.fetch(db))
        }
        #expect(indexed == 1)
        #expect(summary.rejectedCount == 0 && summary.excludedCount == 2)
    }

    @Test func excludedPhotosStayOutUntilTheyAreChosen() async throws {
        try importFixture()
        _ = try await Importer(catalog: catalog).addFolder(photos)
        try await reject("a.jpg", "b.jpg", "c.jpg")
        try await catalog.excludeRejected(assetIds: try await grid().map(\.id))

        // Adding the folder again leaves them out and says so.
        let again = try await Importer(catalog: catalog).addFolder(photos)
        #expect(again.discovered == 4 && again.excluded == 3 && again.skipped == 1 && again.imported == 0)
        #expect(again.done == again.discovered)
        #expect(again.summary.contains("3"))
        #expect(try await names() == ["d.jpg"])

        // A photo chosen itself comes back, also when its folder is chosen as well.
        let chosen = try await Importer(catalog: catalog).addSelection([photos, photos.appending(path: "a.jpg")])
        #expect(chosen.imported == 1 && chosen.excluded == 2)
        #expect(try await names() == ["a.jpg", "d.jpg"])
        #expect(try await grid().first { $0.fileName == "a.jpg" }?.flag == .unflagged)
        #expect(try await excluded() == ["b.jpg", "c.jpg"])

        // So does one that is handed over by name, and all of a folder on request.
        #expect(try await Importer(catalog: catalog).addFiles([photos.appending(path: "b.jpg")]).imported == 1)
        var importer = Importer(catalog: catalog)
        importer.includesExcluded = true
        #expect(try await importer.addFolder(photos).imported == 1)
        #expect(try await names() == ["a.jpg", "b.jpg", "c.jpg", "d.jpg"])
        #expect(try await excluded().isEmpty)
    }

    private func importFixture() throws {
        for (hour, name) in ["a", "b", "c", "d"].enumerated() {
            try makeJPEG(named: "\(name).jpg", date: "2016:08:14 1\(hour):00:00")
        }
    }

    @Test func anotherPhotoOfTheSameNameIsNotExcluded() async throws {
        try importFixture()
        _ = try await Importer(catalog: catalog).addFolder(photos)
        try await reject("a.jpg", "b.jpg")
        try await catalog.excludeRejected(assetIds: try await grid().map(\.id))

        // The same picture with another date, as after restoring the folder from a backup.
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1_000_000_000)],
            ofItemAtPath: photos.appending(path: "a.jpg").path)
        // A new picture under an old name.
        try makeJPEG(named: "b.jpg", date: "2020:01:01 10:00:00", width: 900)

        let result = try await Importer(catalog: catalog).addFolder(photos)
        #expect(result.excluded == 1 && result.imported == 1)
        #expect(try await names() == ["b.jpg", "c.jpg", "d.jpg"])
        #expect(try await excluded() == ["a.jpg"])
    }

    @Test func excludedPhotosComeBackWhereTheirFilesAre() async throws {
        try importFixture()
        _ = try await Importer(catalog: catalog).addFolder(photos)
        try await reject("a.jpg", "b.jpg")
        // Excluding needs neither the file nor its volume.
        try FileManager.default.removeItem(at: photos.appending(path: "b.jpg"))
        #expect(try await catalog.excludeRejected(assetIds: try await grid().map(\.id)) == 2)

        var importer = Importer(catalog: catalog)
        importer.volumeRoot = { _ in nil }
        let offline = try await importer.addExcluded()
        #expect(offline.offline == 2 && offline.imported == 0)
        #expect(try await excluded() == ["a.jpg", "b.jpg"])

        // The file that is gone is forgotten: there is nothing left to bring back.
        let result = try await Importer(catalog: catalog).addExcluded()
        #expect(result.imported == 1 && result.offline == 0 && result.failed == 0)
        #expect(try await names() == ["a.jpg", "c.jpg", "d.jpg"])
        #expect(try await excluded().isEmpty)
    }

    @Test func nothingIsExcludedWithoutRejectedPhotos() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        #expect(try await catalog.excludeRejected(assetIds: try await grid().map(\.id)) == 0)
        #expect(try await names() == ["a.jpg"])
        #expect(try await excluded().isEmpty)
    }

    /// Folio has no way to remove a photo from the disk, and none may come back.
    @Test func noCodeMovesFilesToTheTrash() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Sources")
        let paths = try FileManager.default.subpathsOfDirectory(atPath: sources.path).filter { $0.hasSuffix(".swift") }
        #expect(paths.count > 50)
        for path in paths {
            let code = try String(contentsOf: sources.appending(path: path), encoding: .utf8)
            #expect(!code.contains("trashItem") && !code.contains(".recycle("), "\(path)")
        }
    }

    @Test func copiesOfAFileAreFoundAsDuplicates() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        let copies = root.appending(path: "Fotos/Kopien", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: copies, withIntermediateDirectories: true)
        try FileManager.default.copyItem(
            at: photos.appending(path: "a.jpg"), to: copies.appending(path: "a Kopie.jpg"))
        _ = try await Importer(catalog: catalog).addFolder(root.appending(path: "Fotos"))

        let (summary, duplicates) = try await catalog.dbPool.read { db in
            (
                try CleanupSummary.fetch(db),
                try GridPhoto.fetchGrid(db, filter: PhotoFilter(duplicatesOnly: true))
            )
        }
        #expect(summary.duplicateCount == 2)
        #expect(summary.duplicateGroupCount == 1)
        #expect(summary.surplusCount == 1)
        #expect(duplicates.map(\.fileName).sorted() == ["a Kopie.jpg", "a.jpg"])
    }


    @Test func duplicateRejectionNeedsWholeFileAndMatchingMetadata() async throws {
        for name in ["clean", "middle", "edit", "title", "people", "missing"] {
            let file = photos.appending(path: name + ".jpg")
            try makeJPEG(named: name + ".jpg", date: "2016:08:14 10:00:00")
            var bytes = try Data(contentsOf: file)
            bytes.append(Data(repeating: UInt8(name.utf8.first ?? 0), count: 3 << 20))
            // Disambiguate files starting with the same letter.
            bytes.append(Data(name.utf8))
            try bytes.write(to: file)
            if name == "middle" { bytes[2 << 20] ^= 1 }
            try bytes.write(to: photos.appending(path: name + "-copy.jpg"))
        }
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let rows = try await grid()
        #expect(rows.count == 12)
        let ids = Dictionary(uniqueKeysWithValues: rows.map { ($0.fileName, $0.id) })
        try FileManager.default.removeItem(at: photos.appending(path: "missing.jpg"))
        try await catalog.dbPool.write { db in
            var edits = DevelopSettings()
            edits.tone.exposure = 1
            try Edit.save(db, assetId: #require(ids["edit.jpg"]), settings: edits)
            try Asset.setTitle(db, assetIds: [#require(ids["title.jpg"])], title: "Keep")
            try People.adopt(db, assetId: #require(ids["people.jpg"]),
                             faces: [NamedFace(name: "Anna", rect: CGRect(x: 0.1, y: 0.2, width: 0.1, height: 0.2))])
        }
        let result = try await Duplicates.rejectVerified(in: catalog)
        #expect(result.rejected == 1 && result.review.count == 5)
        let rejected = try await grid().filter { $0.flag == .rejected }
        #expect(rejected.count == 1 && rejected.first?.fileName.hasPrefix("clean") == true)
    }
}
