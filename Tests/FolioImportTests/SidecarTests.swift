import Darwin
import Foundation
import GRDB
import Synchronization
import Testing

@testable import FolioCatalog
@testable import FolioImport

/// These tests write real sidecars. No decoder or mounted test volume is needed.
@Suite struct SidecarTests {
    private let root: URL
    private let catalog: Catalog

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "folio-sidecars-\(UUID().uuidString)")
        catalog = try Catalog(url: root.appending(path: "Test.folio"))
    }

    private func queue(_ count: Int) async throws -> [Int64] {
        let root = root
        return try await catalog.dbPool.write { db in
            try SidecarQueue.setEnabled(db, true)
            let volume = try Volume.findOrCreate(db, uuid: "TEST", name: "Test")
            let folder = try Folder.findOrCreate(db, volumeId: volume, path: "")
            var ids: [Int64] = []
            for n in 1...count {
                let name = "\(n).jpg"
                try Data().write(to: root.appending(path: name))
                var file = FileRecord(folderId: folder, name: name, size: 0, mtime: .now, partialHash: name)
                try file.insert(db)
                var asset = Asset(
                    uuid: UUID().uuidString, fileId: try #require(file.id), captureTime: nil, width: 20, height: 10)
                try asset.insert(db)
                ids.append(try #require(asset.id))
            }
            try Asset.setTitle(db, assetIds: ids, title: "First")
            return ids
        }
    }

    private var writer: SidecarWriter {
        SidecarWriter(catalog: catalog) { [root] _ in root }
    }

    private func pending() async throws -> [SidecarContent] {
        try await catalog.dbPool.read { db in try SidecarQueue.next(db, limit: 500) }
    }

    @Test func aFailedWriteStaysQueuedWhileOtherBatchesFinish() async throws {
        let ids = try await queue(201)
        let broken = root.appending(path: "1.jpg.xmp")
        let garbage = Data("invalid".utf8)
        try garbage.write(to: broken)
        let clock = try await catalog.dbPool.read(SidecarQueue.revision)
        let first = try await writer.run()
        #expect(first.written == 200)
        #expect(first.failed == 1)
        #expect(try Data(contentsOf: broken) == garbage)
        #expect(try await pending().map(\.file.assetId) == [ids[0]])
        #expect(try await catalog.dbPool.read(SidecarQueue.revision) == clock)
        #expect(Sidecar.content(for: root.appending(path: "201.jpg")).title == "First")

        try FileManager.default.removeItem(at: broken)
        let retry = try await writer.run()
        #expect(retry.written == 1)
        #expect(retry.failed == 0)
        #expect(try await pending().isEmpty)
        #expect(Sidecar.content(for: root.appending(path: "1.jpg")).title == "First")
    }

    @Test func editingAfterTheBatchReadKeepsTheNewRevision() async throws {
        let ids = try await queue(1)
        let before = try #require(try await pending().first)
        let changing = SidecarWriter(catalog: catalog) { [root, catalog] _ in
            do {
                try catalog.dbPool.write { db in try Asset.setTitle(db, assetIds: ids, title: "Second") }
            } catch {
                Issue.record(error)
            }
            return root
        }
        _ = try await changing.run()
        let after = try #require(try await pending().first)
        #expect(after.revision > before.revision)
        #expect(after.file.title == "Second")
        #expect(try await writer.run().written == 1)
        #expect(try await pending().isEmpty)
        #expect(Sidecar.content(for: root.appending(path: "1.jpg")).title == "Second")
    }

    /// A program that is being started holds a copy of every open descriptor until
    /// `O_CLOEXEC` closes it. `dup` makes the same copy, but for as long as the test needs.
    private func copyOfOpenDescriptor(for file: URL) throws -> Int32 {
        var wanted = stat()
        try #require(stat(file.path, &wanted) == 0)
        let open = (0..<getdtablesize()).first { descriptor in
            var found = stat()
            return fstat(descriptor, &found) == 0 && found.st_dev == wanted.st_dev && found.st_ino == wanted.st_ino
        }
        let copy = fcntl(try #require(open), F_DUPFD_CLOEXEC, 0)
        try #require(copy >= 0)
        return copy
    }

    @Test func aProgramBeingStartedDoesNotKeepTheLockOfAFinishedRun() async throws {
        let ids = try await queue(1)
        let lock = catalog.url.appending(path: ".sidecar-writer.lock")
        let copy = Mutex<Int32?>(nil)
        let first = SidecarWriter(catalog: catalog) { [root] _ in
            do {
                let descriptor = try copyOfOpenDescriptor(for: lock)
                copy.withLock { $0 = descriptor }
            } catch {
                Issue.record(error)
            }
            return root
        }
        #expect(try await first.run().written == 1)
        let descriptor = try #require(copy.withLock { $0 })
        defer { close(descriptor) }

        try await catalog.dbPool.write { db in try Asset.setTitle(db, assetIds: ids, title: "Second") }
        #expect(try await writer.run().written == 1)
    }

    @Test func disablingDuringVolumeLookupStopsTheBatch() async throws {
        _ = try await queue(2)
        let stopping = SidecarWriter(catalog: catalog) { [root, catalog] _ in
            do {
                try catalog.dbPool.write { db in try SidecarQueue.setEnabled(db, false) }
            } catch {
                Issue.record(error)
            }
            return root
        }
        #expect(try await stopping.run().written == 0)
        #expect(try await pending().count == 2)
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "1.jpg.xmp").path))
    }

    @Test func offlineAndMissingFilesWaitButAnEmptySidecarIsANoOp() async throws {
        let ids = try await queue(2)
        try await catalog.dbPool.write { db in try Asset.setTitle(db, assetIds: [ids[0]], title: nil) }
        let offline = SidecarWriter(catalog: catalog) { _ in nil }
        #expect(try await offline.run().offline == 2)
        #expect(try await pending().count == 2)
        try FileManager.default.removeItem(at: root.appending(path: "2.jpg"))
        let result = try await writer.run()
        #expect(result.written == 0)
        #expect(result.failed == 1)
        #expect(try await pending().map(\.file.assetId) == [ids[1]])
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "1.jpg.xmp").path))
    }

    @Test func aReimportThatChangesOrientationInvalidatesNamedRegions() async throws {
        let ids = try await queue(2)
        try await catalog.dbPool.write { db in
            let person = NamedFace(name: "Ada", rect: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4))
            try People.adopt(db, assetId: ids[0], faces: [person])
            let before = try SidecarQueue.next(db, limit: 2)
            try db.execute(sql: "UPDATE asset SET orientation = 6")
            try SidecarQueue.done(db, written: before)
        }
        let remaining = try await pending()
        #expect(remaining.map(\.file.assetId) == [ids[0]])
        #expect(remaining.first?.file.orientation == 6)
    }

    @Test func requeueingAndRenamingAParentInvalidateOldAcknowledgements() async throws {
        let ids = try await queue(1)
        try await catalog.dbPool.write { db in
            try Keyword.assign(db, paths: [["A", "B"]], to: ids)
            let before = try SidecarQueue.next(db, limit: 1)
            let parent = try #require(try Keyword.findOrCreate(db, name: "A"))
            try Keyword.rename(db, id: parent, name: "C")
            try SidecarQueue.done(db, written: before)
            let after = try SidecarQueue.next(db, limit: 1)
            #expect(after.first?.keywords.hierarchical == ["C|B"])
            try SidecarQueue.done(db, written: after)
            try SidecarQueue.queueAll(db)
            try SidecarQueue.done(db, written: after)
            #expect(try SidecarQueue.pendingCount(db) == 1)
        }
    }
}
