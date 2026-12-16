import CoreGraphics
import Foundation
import GRDB
import ImageIO
import Testing

@testable import FolioCatalog
@testable import FolioCore
@testable import FolioImport

/// Developed photos in the catalog: storing settings, and previews that show them.
extension ImporterTests {
    /// The mean colour of an image file, 0 … 255 per channel.
    private func meanColor(of url: URL) throws -> (r: Double, g: Double, b: Double, width: Int, height: Int) {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let (w, h) = (image.width, image.height)
        var buffer = [UInt8](repeating: 0, count: w * h * 4)
        buffer.withUnsafeMutableBytes { raw in
            let context = CGContext(
                data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var sums = (0.0, 0.0, 0.0)
        for pixel in stride(from: 0, to: buffer.count, by: 4) {
            sums.0 += Double(buffer[pixel])
            sums.1 += Double(buffer[pixel + 1])
            sums.2 += Double(buffer[pixel + 2])
        }
        let count = Double(w * h)
        return (sums.0 / count, sums.1 / count, sums.2 / count, w, h)
    }

    /// Imports IMG_0000.jpg, IMG_0001.jpg and so on.
    private func importPhotos(_ count: Int) async throws {
        for index in 0..<count {
            try makeJPEG(named: String(format: "IMG_%04d.jpg", index), date: "2016:08:14 10:00:0\(index)")
        }
        _ = try await Importer(catalog: catalog).addFolder(photos)
    }

    private var renderer: EditRenderer { EditRenderer(catalog: catalog) }

    private func settings(_ change: (inout DevelopSettings) -> Void) -> DevelopSettings {
        var settings = DevelopSettings()
        change(&settings)
        return settings
    }

    private func save(_ settings: DevelopSettings, for assetId: Int64) async throws {
        try await catalog.dbPool.write { db in try Edit.save(db, assetId: assetId, settings: settings) }
    }

    private func expectPending(_ count: Int, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let pending = try await catalog.dbPool.read { db in try Edit.pendingCount(db) }
        #expect(pending == count, sourceLocation: sourceLocation)
    }

    private func assetId(_ catalog: Catalog, named name: String) async throws -> Int64 {
        try #require(
            try await catalog.dbPool.read { db in
                try Int64.fetchOne(
                    db, sql: "SELECT asset.id FROM asset JOIN file ON file.id = asset.fileId WHERE file.name = ?",
                    arguments: [name])
            })
    }

    /// The loupe passes over the cached previews of a pending photo and does not store
    /// what it decodes, so a photo without develop settings must not count as pending.
    @Test func aPhotoThatWasNeverDevelopedIsNotPending() async throws {
        try await importPhotos(1)
        let id = try await assetId(catalog, named: "IMG_0000.jpg")
        let detail = try #require(try await catalog.dbPool.read { db in try PhotoDetail.fetch(db, assetId: id) })
        #expect(detail.editJSON == nil)
        #expect(!detail.editPending)
        try await expectPending(0)
    }

    @Test func settingsAreStoredPerPhotoAndPastingKeepsEachCrop() async throws {
        try await importPhotos(3)
        let first = try await assetId(catalog, named: "IMG_0000.jpg")
        let second = try await assetId(catalog, named: "IMG_0001.jpg")
        let third = try await assetId(catalog, named: "IMG_0002.jpg")

        let developed = settings {
            $0.tone.exposure = 1
            $0.crop = .init(x: 0, y: 0, w: 0.5, h: 0.5)
        }
        let ownCrop = settings { $0.crop = .init(x: 0.2, y: 0.2, w: 0.6, h: 0.6) }

        try await save(developed, for: first)
        try await save(ownCrop, for: second)
        // Neutral settings for a photo that has none leave no trace.
        try await save(DevelopSettings(), for: third)
        let untouched = try await catalog.dbPool.read { db in try Edit.settings(db, assetId: third) }
        #expect(untouched == nil)

        let pasted = try await catalog.dbPool.write { db in
            (
                try Edit.paste(db, assetIds: [second, third], settings: developed),
                // Pasting the same again changes nothing.
                try Edit.paste(db, assetIds: [second, third], settings: developed)
            )
        }
        #expect(pasted == (2, 0))

        let (stored, grid, detail, edited) = try await catalog.dbPool.read { db in
            (
                try [first, second, third].map { try Edit.settings(db, assetId: $0) },
                try GridPhoto.fetchGrid(db),
                try PhotoDetail.fetch(db, assetId: first),
                try Edit.editedCount(db)
            )
        }
        #expect(stored[0] == developed)
        #expect(stored[1]?.tone.exposure == 1)
        #expect(stored[1]?.crop == ownCrop.crop)
        #expect(stored[2]?.tone.exposure == 1)
        #expect(stored[2]?.crop == nil)
        #expect(edited == 3)
        try await expectPending(3)
        #expect(grid.filter(\.isEdited).count == 3)

        let loupe = try #require(detail)
        #expect(loupe.settings == developed)
        #expect(loupe.editPending)
        // The loupe lays out the cropped picture.
        let original = try #require(loupe.originalSize)
        let shown = try #require(loupe.displaySize)
        #expect(shown.width == original.width / 2 && shown.height == original.height / 2)
    }

    @Test func developedPhotosGetTheirThumbnailAndPreviewMadeAgain() async throws {
        try await importPhotos(2)
        let id = try await assetId(catalog, named: "IMG_0000.jpg")
        let uuid = try #require(try await catalog.dbPool.read { db in try Asset.fetchOne(db, key: id)?.uuid })
        let thumbnail = catalog.previews.thumbnailURL(for: uuid)
        let before = try meanColor(of: thumbnail)
        // A full-size preview of the picture as it came is there.
        let full = try #require(PreviewRenderer.render(photos.appending(path: "IMG_0000.jpg"), level: .full))
        try PreviewRenderer.store(full, as: .full, for: uuid, in: catalog.previews)

        try await save(
            settings {
                $0.tone.exposure = -2
                $0.crop = .init(x: 0, y: 0, w: 0.5, h: 1)
            }, for: id)
        let result = try await renderer.run()
        #expect(result.rendered == 1 && result.failed == 0 && result.offline == 0)

        let after = try meanColor(of: thumbnail)
        // Two stops darker, and half as wide.
        #expect(after.g < before.g * 0.7)
        #expect(after.height == 320 || after.width == 320)
        #expect(Double(after.width) / Double(after.height) < Double(before.width) / Double(before.height) * 0.6)
        #expect(catalog.previews.has(.standard, for: uuid))
        #expect(!catalog.previews.has(.full, for: uuid))
        try await expectPending(0)
        let (photo, detail) = try await catalog.dbPool.read { db in
            (try GridPhoto.fetchGrid(db).first { $0.id == id }, try PhotoDetail.fetch(db, assetId: id))
        }
        #expect(photo?.isEdited == true)
        #expect(photo?.renderStamp != nil)
        #expect(detail?.editPending == false)
        // Nothing left to do.
        #expect(try await renderer.run().total == 0)

        // Back to how it came: the thumbnail is the plain one again and the row goes.
        let reset = try await catalog.dbPool.write { db in try Edit.reset(db, assetIds: [id]) }
        #expect(reset == 1)
        try await expectPending(1)
        #expect(try await renderer.run().rendered == 1)
        let restored = try meanColor(of: thumbnail)
        #expect(abs(restored.g - before.g) < 6)
        #expect(restored.width == before.width)
        #expect(!catalog.previews.has(.standard, for: uuid))
        let (left, grid, plain) = try await catalog.dbPool.read { db in
            (try Edit.settings(db, assetId: id), try GridPhoto.fetchGrid(db), try PhotoDetail.fetch(db, assetId: id))
        }
        #expect(left == nil)
        #expect(grid.allSatisfy { !$0.isEdited && $0.renderStamp == nil })
        #expect(plain?.editJSON == nil)
        #expect(plain?.editPending == false)
    }

    @Test func aPhotoOnAVolumeThatIsNotConnectedWaits() async throws {
        try await importPhotos(1)
        let id = try await assetId(catalog, named: "IMG_0000.jpg")
        try await save(settings { $0.tone.contrast = 40 }, for: id)

        let offline = try await EditRenderer(catalog: catalog, volumeRoot: { _ in nil }).run()
        #expect(offline.offline == 1 && offline.rendered == 0)
        try await expectPending(1)

        // Changed again while it waited: one render shows the latest settings.
        try await save(settings { $0.tone.contrast = 60 }, for: id)
        #expect(try await renderer.run().rendered == 1)
        try await expectPending(0)
    }

    @Test func previewsOfDevelopedPhotosShowTheSettings() async throws {
        try await importPhotos(1)
        let id = try await assetId(catalog, named: "IMG_0000.jpg")
        let uuid = try #require(try await catalog.dbPool.read { db in try Asset.fetchOne(db, key: id)?.uuid })
        try await save(settings { $0.crop = .init(x: 0, y: 0, w: 1, h: 1, turns: 1) }, for: id)
        try await catalog.dbPool.write { db in try PreviewRequest.add(db, assetIds: [id], level: .full) }
        let result = try await PreviewGenerator(catalog: catalog).run()
        #expect(result.created == 1)

        let original = try meanColor(of: photos.appending(path: "IMG_0000.jpg"))
        let standard = try meanColor(of: catalog.previews.url(for: uuid, level: .standard))
        let full = try meanColor(of: catalog.previews.url(for: uuid, level: .full))
        // Turned by a quarter: the sides are swapped.
        #expect(full.width == original.height && full.height == original.width)
        #expect(standard.width < standard.height)
    }

    @Test func aFileReadAgainHasItsDevelopedThumbnailMadeAgain() async throws {
        try await importPhotos(1)
        let id = try await assetId(catalog, named: "IMG_0000.jpg")
        let grey = settings { $0.tone.saturation = -100 }
        try await save(grey, for: id)
        #expect(try await renderer.run().rendered == 1)

        // The file changes on disk and is imported again.
        let url = photos.appending(path: "IMG_0000.jpg")
        try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(120)], ofItemAtPath: url.path)
        _ = try await Importer(catalog: catalog).addFolder(photos)

        let kept = try await catalog.dbPool.read { db in try Edit.settings(db, assetId: id) }
        #expect(kept == grey)
        try await expectPending(1)
        #expect(try await renderer.run().rendered == 1)
    }

    @Test func presetsHaveNamesAndNoCrop() async throws {
        let first = settings {
            $0.tone.contrast = 25
            $0.crop = .init(x: 0, y: 0, w: 0.5, h: 0.5)
        }
        let second = settings { $0.tone.contrast = 50 }

        let (preset, empty, all) = try await catalog.dbPool.write { db in
            let preset = try DevelopPreset.save(db, name: " Kontrastreich ", settings: first)
            let empty = try DevelopPreset.save(db, name: "  ", settings: first)
            // The same name in other case replaces the preset.
            try DevelopPreset.save(db, name: "kontrastreich", settings: second)
            try DevelopPreset.save(db, name: "Abendlicht", settings: second)
            return (preset, empty, try DevelopPreset.fetchAll(db))
        }
        #expect(preset?.name == "Kontrastreich")
        #expect(preset?.settings.tone.contrast == 25)
        #expect(preset?.settings.crop == nil)
        #expect(empty == nil)
        #expect(all.map(\.name) == ["Abendlicht", "kontrastreich"])
        #expect(all[1].settings.tone.contrast == 50)

        let left = try await catalog.dbPool.write { db in
            try DevelopPreset.remove(db, id: all[0].id ?? 0)
            return try DevelopPreset.fetchAll(db).count
        }
        #expect(left == 1)
    }
}
