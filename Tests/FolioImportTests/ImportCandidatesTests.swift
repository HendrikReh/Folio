import Foundation
import FolioCore
import GRDB
import Testing

@testable import FolioCatalog
@testable import FolioImport

/// Looking at a folder before anything of it is imported.
extension ImporterTests {
    private func find(_ urls: [URL]) async throws -> ImportCandidates {
        try await ImportCandidates.find(urls, in: catalog)
    }

    private func make(_ name: String, date: String) throws {
        let folder = photos.appending(path: name).deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try makeJPEG(named: name, date: date)
    }

    private func states(_ found: ImportCandidates) -> [String: ImportCandidates.State] {
        Dictionary(uniqueKeysWithValues: found.files.map { ($0.url.lastPathComponent, $0.state) })
    }

    @Test func candidatesTellWhatTheCatalogKnows() async throws {
        for name in ["changed.jpg", "excluded.jpg", "known.jpg"] {
            try make(name, date: "2016:08:14 10:00:00")
        }
        _ = try await Importer(catalog: catalog).addFolder(photos)
        try await catalog.dbPool.write { db in
            let id = try Int64.fetchOne(
                db, sql: "SELECT asset.id FROM asset JOIN file ON file.id = asset.fileId WHERE file.name = 'excluded.jpg'")
            try Asset.setFlag(db, assetIds: [try #require(id)], flag: .rejected)
            _ = try Asset.excludeRejected(db, assetIds: [try #require(id)])
        }
        try make("changed.jpg", date: "2017:08:14 10:00:00")
        try FileManager.default.setAttributes(
            [.modificationDate: Date.now.addingTimeInterval(60)],
            ofItemAtPath: photos.appending(path: "changed.jpg").path)
        try make("Later/new.jpg", date: "2018:08:14 10:00:00")
        let rows = try await catalog.dbPool.read { db in
            try ["file", "asset", "folder", "excludedFile"].map { try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \($0)") }
        }

        let found = try await find([photos])
        #expect(states(found) == [
            "changed.jpg": .changed, "excluded.jpg": .excluded, "known.jpg": .inCatalog, "new.jpg": .new,
        ])
        #expect(found.files.filter(\.isSuggested).map(\.url.lastPathComponent) == ["changed.jpg", "new.jpg"])

        // An excluded photo selected by itself is wanted.
        let chosen = try await find([photos.appending(path: "excluded.jpg"), photos.appending(path: "Later")])
        #expect(chosen.files.allSatisfy(\.isSuggested) && chosen.files.count == 2)

        let after = try await catalog.dbPool.read { db in
            try ["file", "asset", "folder", "excludedFile"].map { try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \($0)") }
        }
        #expect(after == rows)
    }

    @Test func candidatesStandInTheOrderOfTheFolders() async throws {
        for name in ["2/b.jpg", "10/a.jpg", "2/Deep/Down/c.jpg", "z10.jpg", "z9.jpg", "2/Own.folio/hidden.jpg"] {
            try make(name, date: "2016:08:14 10:00:00")
        }
        try Data("x".utf8).write(to: photos.appending(path: "10/notes.txt"))

        let found = try await find([photos])
        #expect(found.files.map(\.url.lastPathComponent) == ["z9.jpg", "z10.jpg", "b.jpg", "c.jpg", "a.jpg"])
        #expect(found.folders.map(\.name) == [photos.lastPathComponent, "2", "Deep", "Down", "10"])
        #expect(found.folders.map(\.depth) == [0, 1, 2, 3, 1])
        #expect(found.folders.map(\.files) == [0..<5, 2..<4, 3..<4, 3..<4, 4..<5])

        // A folder within another selected one is not a tree of its own.
        let nested = try await find([photos.appending(path: "2/Deep"), photos])
        #expect(nested.files.count == 5)
        #expect(nested.folders.map(\.depth) == [0, 1, 2, 3, 1])

        let two = try await find([photos.appending(path: "2"), photos.appending(path: "10"), photos.appending(path: "z9.jpg")])
        #expect(two.folders.filter { $0.depth == 0 }.count == 3)
        #expect(two.files.count == 4)

        #expect(try await find([photos.appending(path: "2/Own.folio")]).files.isEmpty)
        await #expect(throws: (any Error).self) { try await find([photos.appending(path: "absent")]) }
    }

    @Test func onlyTheChosenFilesAreAdded() async throws {
        for name in ["a.jpg", "b.jpg", "Sub/c.jpg", "Sub/d.jpg"] {
            try make(name, date: "2016:08:14 10:00:00")
        }
        let found = try await find([photos])
        let wanted = found.files.map(\.url).filter { ["b.jpg", "d.jpg"].contains($0.lastPathComponent) }
        // One of them disappears before the import starts.
        let gone = photos.appending(path: "gone.jpg")
        let progress = try await Importer(catalog: catalog).addFiles(wanted + [gone], stacksResults: true)
        #expect(progress.imported == 2 && progress.failed == 0)
        let names = try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }.map(\.fileName)
        #expect(names.sorted() == ["b.jpg", "d.jpg"])
        #expect(Set(try states(await find([photos])).filter { $0.value == .new }.keys) == ["a.jpg", "c.jpg"])
    }

    @Test func aCandidateHasAThumbnailUnlessItCannotBeRead() async throws {
        try make("a.jpg", date: "2016:08:14 10:00:00")
        let broken = photos.appending(path: "broken.jpg")
        try Data("not a picture".utf8).write(to: broken)
        let good = photos.appending(path: "a.jpg")
        let thumbnails = await PictureWork.run {
            [good, broken].map { ImportCandidates.File.thumbnail(of: $0)?.image.width }
        }
        #expect(thumbnails[0] != nil && thumbnails[1] == nil)
    }
}
