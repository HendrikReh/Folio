import Foundation
import GRDB
import Testing

@testable import FolioCatalog
@testable import FolioImport

/// Moving rejected photos to the Trash. The tests hand `PhotoTrasher` a folder of their
/// own as the Trash, so the real one stays empty.
extension ImporterTests {
    private var trash: URL { root.appending(path: "Papierkorb", directoryHint: .isDirectory) }

    private func trasher() throws -> PhotoTrasher {
        try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
        let trash = trash
        return PhotoTrasher(catalog: catalog) { url in
            try FileManager.default.moveItem(at: url, to: trash.appending(path: url.lastPathComponent))
        }
    }

    private func grid() async throws -> [GridPhoto] {
        try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
    }

    private func reject(_ names: String...) async throws {
        let ids = try await grid().filter { names.contains($0.fileName) }.map(\.id)
        try await catalog.dbPool.write { db in try Asset.setFlag(db, assetIds: ids, flag: .rejected) }
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    @Test func rejectedPhotosGoToTheTrashWithTheirSidecars() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        try makeJPEG(named: "c.jpg", date: "2016:08:14 12:00:00")
        try sidecar(["Island"]).write(to: photos.appending(path: "a.jpg.xmp"))
        try sidecar(["Island"]).write(to: photos.appending(path: "c.jpg.xmp"))
        _ = try await Importer(catalog: catalog).addFolder(photos)
        try await reject("a.jpg", "b.jpg")
        let before = try await grid()

        // Every photo is handed over. The one that is not rejected must be left alone.
        let result = try await trasher().trashRejected(assetIds: before.map(\.id))

        #expect(result.total == 2)
        #expect(result.trashed == 2)
        #expect(result.missing == 0 && result.offline == 0 && result.failed == 0)
        #expect(result.isFinished)
        #expect(!exists(photos.appending(path: "a.jpg")))
        #expect(!exists(photos.appending(path: "a.jpg.xmp")))
        #expect(!exists(photos.appending(path: "b.jpg")))
        #expect(exists(photos.appending(path: "c.jpg")))
        #expect(exists(photos.appending(path: "c.jpg.xmp")))
        let trashed = try FileManager.default.contentsOfDirectory(atPath: trash.path).sorted()
        #expect(trashed == ["a.jpg", "a.jpg.xmp", "b.jpg"])

        #expect(try await grid().map(\.fileName) == ["c.jpg"])
        for photo in before {
            #expect(exists(catalog.previews.thumbnailURL(for: photo.uuid)) == (photo.fileName == "c.jpg"))
        }
        let indexed = try await catalog.dbPool.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM assetSearch")
        }
        #expect(indexed == 1)
    }

    @Test func aRawTakesTheSidecarOfItsNameAlong() async throws {
        // No decodable RAW at hand: the catalog rows are written by hand instead.
        let raw = photos.appending(path: "IMG_0001.CR2")
        try Data("raw".utf8).write(to: raw)
        try sidecar(["Island"]).write(to: photos.appending(path: "IMG_0001.xmp"))
        try makeJPEG(named: "IMG_0001.JPG", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let rawId = try await catalog.dbPool.write { db -> Int64 in
            let folderId = try #require(try Int64.fetchOne(db, sql: "SELECT id FROM folder"))
            _ = try Int.fetchOne(db, sql: "DELETE FROM file WHERE name = 'IMG_0001.CR2' RETURNING 1")
            var file = FileRecord(folderId: folderId, name: "IMG_0001.CR2", size: 3, mtime: .now, partialHash: "raw")
            try file.insert(db)
            var asset = Asset(
                uuid: UUID().uuidString.lowercased(), fileId: try #require(file.id), captureTime: nil,
                width: nil, height: nil, flag: PhotoFlag.rejected.rawValue)
            try asset.insert(db)
            return try #require(asset.id)
        }

        let result = try await trasher().trashRejected(assetIds: [rawId])

        #expect(result.trashed == 1)
        #expect(!exists(raw))
        #expect(!exists(photos.appending(path: "IMG_0001.xmp")))
        #expect(exists(photos.appending(path: "IMG_0001.JPG")))
        #expect(try await grid().map(\.fileName) == ["IMG_0001.JPG"])
    }

    @Test func missingOriginalsLeaveTheCatalogAndFailuresStay() async throws {
        try makeJPEG(named: "fehlt.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "gesperrt.jpg", date: "2016:08:14 11:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        try await reject("fehlt.jpg", "gesperrt.jpg")
        try FileManager.default.removeItem(at: photos.appending(path: "fehlt.jpg"))
        let ids = try await grid().map(\.id)

        let trasher = PhotoTrasher(catalog: catalog) { _ in throw CocoaError(.fileWriteNoPermission) }
        let result = try await trasher.trashRejected(assetIds: ids)

        #expect(result.total == 2)
        #expect(result.trashed == 0)
        #expect(result.missing == 1)
        #expect(result.failed == 1)
        #expect(result.failures.count == 1)
        #expect(result.failures.first?.hasPrefix("gesperrt.jpg: ") == true)
        #expect(exists(photos.appending(path: "gesperrt.jpg")))
        // What could not be moved stays in the catalog, still rejected, for another try.
        let left = try await grid()
        #expect(left.map(\.fileName) == ["gesperrt.jpg"])
        #expect(left.first?.flag == .rejected)
    }

    @Test func photosOnAVolumeThatIsNotConnectedAreSkipped() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        try await reject("a.jpg")
        let ids = try await grid().map(\.id)

        let trasher = PhotoTrasher(
            catalog: catalog,
            moveToTrash: { _ in Issue.record("Nothing may be moved.") },
            volumeRoot: { _ in nil }
        )
        let result = try await trasher.trashRejected(assetIds: ids)

        #expect(result.total == 1)
        #expect(result.offline == 1)
        #expect(exists(photos.appending(path: "a.jpg")))
        #expect(try await grid().map(\.fileName) == ["a.jpg"])
    }

    @Test func nothingHappensWithoutRejectedPhotos() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let ids = try await grid().map(\.id)

        let result = try await trasher().trashRejected(assetIds: ids)

        #expect(result.total == 0)
        #expect(result.isFinished)
        #expect(exists(photos.appending(path: "a.jpg")))
        #expect(try await grid().count == 1)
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
}
