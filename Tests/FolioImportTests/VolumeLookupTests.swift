import Foundation
import FolioCore
import GRDB
import Testing

@testable import FolioCatalog
@testable import FolioImport

/// Every pass over the catalog asks once per volume where it is, also when the volume
/// is not connected.
extension ImporterTests {
    /// Knows no volume and counts how often it was asked.
    private final class MissingVolumes: @unchecked Sendable {
        private let lock = NSLock()
        private var asked = 0

        func root(_ uuid: String) -> URL? {
            lock.withLock { asked += 1 }
            return nil
        }

        /// The number of questions since the last call.
        func takeCount() -> Int {
            lock.withLock {
                defer { asked = 0 }
                return asked
            }
        }
    }

    @Test func aMissingVolumeIsLookedUpOncePerRun() async throws {
        // Two folders, because the collector asks per folder.
        for (folder, name) in [("x", "a.jpg"), ("y", "b.jpg")] {
            try FileManager.default.createDirectory(at: photos.appending(path: folder), withIntermediateDirectories: true)
            try makeJPEG(named: "\(folder)/\(name)", date: "2016:08:14 10:00:00")
        }
        var importer = Importer(catalog: catalog)
        importer.previewLevel = .standard
        _ = try await importer.addFolder(photos)
        let ids = try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }.map(\.id)
        #expect(ids.count == 2)
        let developerId = try await catalog.dbPool.write { db in
            try SidecarQueue.setEnabled(db, true)
            var edits = DevelopSettings()
            edits.tone.exposure = 1
            for id in ids { try Edit.save(db, assetId: id, settings: edits) }
            try Asset.setFlag(db, assetIds: ids, flag: .rejected)
            var developer = ExternalDeveloper(
                name: "Entwickler", appPath: "/Applications/Entwickler.app", outputKind: .subfolder, outputPath: "DxO",
                types: Set(ExternalDeveloper.ResultType.allCases))
            try developer.insert(db)
            let id = try #require(developer.id)
            try ExternalHandoff.record(db, assetIds: ids, developerId: id, at: .now)
            return id
        }

        let volumes = MissingVolumes()
        let missing: @Sendable (String) -> URL? = { volumes.root($0) }

        #expect(try await PreviewGenerator(catalog: catalog, volumeRoot: missing, freeBytes: { _ in .max }).run().offline == 2)
        #expect(volumes.takeCount() == 1, "previews")
        await PreviewGenerator(catalog: catalog, volumeRoot: missing).ensure(.standard, assetIds: ids)
        #expect(volumes.takeCount() == 1, "neighbours")
        #expect(try await ThumbnailRebuilder(catalog: catalog, volumeRoot: missing).run(assetIds: ids).offline == 2)
        #expect(volumes.takeCount() == 1, "thumbnails")
        #expect(try await SmartPreviewGenerator(catalog: catalog, volumeRoot: missing).run(assetIds: ids).offline == 2)
        #expect(volumes.takeCount() == 1, "smart previews")
        #expect(try await EditRenderer(catalog: catalog, volumeRoot: missing).run().offline == 2)
        #expect(volumes.takeCount() == 1, "edits")
        #expect(try await SidecarWriter(catalog: catalog, volumeRoot: missing).run().offline == 2)
        #expect(volumes.takeCount() == 1, "sidecars")
        let exported = try await Exporter(catalog: catalog, volumeRoot: missing)
            .run(assetIds: ids, options: ExportOptions(), to: root.appending(path: "Export"))
        #expect(exported.offline == 2)
        #expect(volumes.takeCount() == 1, "export")
        let trash = PhotoTrasher(
            catalog: catalog, moveToTrash: { _ in Issue.record("Nothing may be moved.") }, volumeRoot: missing)
        #expect(try await trash.trashRejected(assetIds: ids).offline == 2)
        #expect(volumes.takeCount() == 1, "Trash")
        let sender = ExternalSender(
            catalog: catalog, launch: { _, _ in Issue.record("Nothing may be sent.") }, volumeRoot: missing)
        #expect(try await sender.send(assetIds: ids, developerId: developerId).unreachable.count == 2)
        #expect(volumes.takeCount() == 1, "hand-over")
        let collector = ExternalCollector(catalog: catalog, volumeRoot: missing)
        #expect(try await collector.collect().offline == 2)
        #expect(volumes.takeCount() == 1, "results")
        #expect(try await collector.watchFolders().isEmpty)
        #expect(volumes.takeCount() == 1, "watched folders")
        #expect(try await collector.collectAll().collected == 0)
        #expect(volumes.takeCount() == 1, "all results")
    }

    @Test func duplicatesOnAMissingVolumeAreLookedUpOnceAndKept() async throws {
        // Two groups of equal files.
        for (name, date) in [("a", "2016:08:14 10:00:00"), ("b", "2016:08:14 11:00:00")] {
            try makeJPEG(named: "\(name).jpg", date: date)
            try FileManager.default.copyItem(
                at: photos.appending(path: "\(name).jpg"), to: photos.appending(path: "\(name)-copy.jpg"))
        }
        _ = try await Importer(catalog: catalog).addFolder(photos)

        let volumes = MissingVolumes()
        let result = try await Duplicates.rejectVerified(in: catalog, volumeRoot: { volumes.root($0) })

        #expect(result.rejected == 0 && result.review.count == 2)
        #expect(volumes.takeCount() == 1)
    }
}
