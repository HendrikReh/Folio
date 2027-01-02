import CoreGraphics
import FolioCore
import Foundation
import GRDB
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FolioCatalog
@testable import FolioImport

/// Making thumbnails again although the files did not change.
extension ImporterTests {
    /// Width, height and mean brightness (0 … 255) of an image file.
    private func look(of url: URL) throws -> (width: Int, height: Int, brightness: Double) {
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
        var sum = 0.0
        for pixel in stride(from: 0, to: buffer.count, by: 4) {
            sum += Double(buffer[pixel]) + Double(buffer[pixel + 1]) + Double(buffer[pixel + 2])
        }
        return (w, h, sum / Double(w * h * 3))
    }

    /// Puts a thumbnail in place that does not show the photo: white, and squeezed to
    /// 320 × 100 as 0.6.0 squeezed those of Sony RAWs.
    private func spoilThumbnail(of uuid: String) throws {
        let context = try #require(
            CGContext(
                data: nil, width: 320, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 320, height: 100))
        let image = try #require(context.makeImage())
        let url = catalog.previews.thumbnailURL(for: uuid)
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.heic.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        let spoiled = try look(of: url)
        #expect(spoiled.width == 320 && spoiled.height == 100 && spoiled.brightness > 250)
    }

    /// Size and modification date of everything in the folder of originals.
    private func originals() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: photos.path).sorted().map { name in
            let attributes = try FileManager.default.attributesOfItem(atPath: photos.appending(path: name).path)
            return "\(name) \(attributes[.size] ?? 0) \(attributes[.modificationDate] ?? 0)"
        }
    }

    @Test func aWrongThumbnailIsMadeAgainThoughTheFileDidNotChange() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        let importer = Importer(catalog: catalog)
        _ = try await importer.addFolder(photos)
        let (a, b) = (try await photo("a.jpg"), try await photo("b.jpg"))
        let thumbnail = catalog.previews.thumbnailURL(for: a.uuid)
        let right = try look(of: thumbnail)
        let before = try originals()
        try spoilThumbnail(of: a.uuid)
        try spoilThumbnail(of: b.uuid)
        try await catalog.dbPool.write { db in
            try PhotoAnalysis.save(db, assetId: a.id, featurePrint: Data([1, 2, 3]), faceCount: 1)
            try PhotoAnalysis.save(db, assetId: b.id, featurePrint: Data([1, 2, 3]), faceCount: 1)
        }

        // An import does not help: the file is as it was, so it is skipped.
        #expect(try await importer.addFolder(photos).skipped == 2)
        #expect(try look(of: thumbnail).height == 100)

        let progress = Recorder()
        let result = try await ThumbnailRebuilder(catalog: catalog).run(assetIds: [a.id]) { progress.note($0) }

        #expect(result.total == 1 && result.rebuilt == 1)
        #expect(result.offline == 0 && result.failed == 0 && result.isFinished)
        #expect(progress.last == result)
        let rebuilt = try look(of: thumbnail)
        #expect(rebuilt.width == right.width && rebuilt.height == right.height)
        #expect(abs(rebuilt.brightness - right.brightness) < 3)
        // Only the photo that was asked for.
        #expect(try look(of: catalog.previews.thumbnailURL(for: b.uuid)).height == 100)
        // The original was only read, and nothing lies about next to the thumbnail.
        #expect(try originals() == before)
        let siblings = try FileManager.default.contentsOfDirectory(atPath: thumbnail.deletingLastPathComponent().path)
        #expect(siblings == [thumbnail.lastPathComponent])
        // What the analysis saw is not what is there now.
        let faces = try await catalog.dbPool.read { db in
            (try PhotoAnalysis.faceCount(db, assetId: a.id), try PhotoAnalysis.faceCount(db, assetId: b.id))
        }
        #expect(faces.0 == nil && faces.1 == 1)
    }

    /// A 4:3 JPEG with the EXIF thumbnail cameras write, 160 × 120. It has the picture's
    /// proportions, so only its size says that it is too small for the grid. Returns the
    /// thumbnail in the file.
    private func makeJPEGWithExifThumbnail(named name: String) throws -> CGImage {
        let context = try #require(
            CGContext(
                data: nil, width: 1600, height: 1200, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(red: 0.2, green: 0.45, blue: 0.7, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 1600, height: 1200))
        let url = photos.appending(path: name)
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        let properties = [kCGImageDestinationEmbedThumbnail: true] as CFDictionary
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), properties)
        #expect(CGImageDestinationFinalize(destination))

        // Without a size ImageIO would answer with the whole picture.
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let options = [kCGImageSourceThumbnailMaxPixelSize: PreviewStore.thumbnailPixelSize] as CFDictionary
        let embedded = try #require(CGImageSourceCreateThumbnailAtIndex(source, 0, options))
        #expect(embedded.width == 160 && embedded.height == 120)
        return embedded
    }

    @Test func anExifThumbnailOf160PixelsIsTooSmallForTheGrid() async throws {
        let small = try makeJPEGWithExifThumbnail(named: "a.jpg")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let photo = try await photo("a.jpg")
        let thumbnail = catalog.previews.thumbnailURL(for: photo.uuid)
        let imported = try look(of: thumbnail)
        #expect(imported.width == 320 && imported.height == 240)

        // An earlier version kept the small one. Making thumbnails again replaces it.
        try PreviewRenderer.store(DecodedImage(small), as: .thumbnail, for: photo.uuid, in: catalog.previews)
        #expect(try look(of: thumbnail).width == 160)

        #expect(try await ThumbnailRebuilder(catalog: catalog).run(assetIds: [photo.id]).rebuilt == 1)
        let rebuilt = try look(of: thumbnail)
        #expect(rebuilt.width == 320 && rebuilt.height == 240)
    }

    /// The same with a picture nothing can decode, like a RAW that was cut off while it was
    /// copied: only the thumbnail in it is whole.
    private func makeJPEGWithNothingButItsExifThumbnail(named name: String) throws {
        _ = try makeJPEGWithExifThumbnail(named: name)
        let url = photos.appending(path: name)
        var bytes = [UInt8](try Data(contentsOf: url))
        // The first frame header (FF C0) is the thumbnail's, the second the picture's. Its
        // Huffman tables (FF C4) follow up to the scan (FF DA); full of ones they are invalid.
        let frames = bytes.indices.dropLast(3).filter { Array(bytes[$0...($0 + 3)]) == [0xFF, 0xC0, 0, 17] }
        var segment = try #require(frames.count == 2 ? frames[1] : nil)
        while bytes[segment + 1] != 0xDA {
            let end = segment + 2 + Int(bytes[segment + 2]) << 8 + Int(bytes[segment + 3])
            if bytes[segment + 1] == 0xC4 {
                for index in (segment + 5)..<end { bytes[index] = 0xFF }
            }
            segment = end
        }
        try Data(bytes).write(to: url)
    }

    @Test func aPictureThatCannotBeDecodedComesInWithItsExifThumbnail() async throws {
        try makeJPEGWithNothingButItsExifThumbnail(named: "a.jpg")
        let result = try await Importer(catalog: catalog).addFolder(photos)
        #expect(result.failed == 0)
        let imported = try look(of: catalog.previews.thumbnailURL(for: try await photo("a.jpg").uuid))
        #expect(imported.width == 160 && imported.height == 120)
    }

    @Test func cancellingLeavesTheThumbnailsAsTheyAre() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let both = [try await photo("a.jpg"), try await photo("b.jpg")]
        for photo in both { try spoilThumbnail(of: photo.uuid) }
        let rebuilder = ThumbnailRebuilder(
            catalog: catalog,
            volumeRoot: { uuid in
                withUnsafeCurrentTask { $0?.cancel() }
                return VolumeLocator.rootURL(forVolumeUUID: uuid)
            })

        let run = Task { try await rebuilder.run(assetIds: both.map(\.id)) }
        await #expect(throws: CancellationError.self) { try await run.value }

        for photo in both { #expect(try look(of: catalog.previews.thumbnailURL(for: photo.uuid)).height == 100) }
        #expect(try await ThumbnailRebuilder(catalog: catalog).run(assetIds: both.map(\.id)).rebuilt == 2)
        for photo in both { #expect(try look(of: catalog.previews.thumbnailURL(for: photo.uuid)).height > 100) }
    }

    @Test func aPhotoThatCannotBeReadKeepsItsThumbnail() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let (a, b) = (try await photo("a.jpg"), try await photo("b.jpg"))
        try spoilThumbnail(of: a.uuid)
        try spoilThumbnail(of: b.uuid)
        let thumbnailA = catalog.previews.thumbnailURL(for: a.uuid)
        let thumbnailB = catalog.previews.thumbnailURL(for: b.uuid)
        let (dataA, dataB) = (try Data(contentsOf: thumbnailA), try Data(contentsOf: thumbnailB))

        // The volume is not connected: skipped and counted, nothing touched.
        let offline = try await ThumbnailRebuilder(catalog: catalog, volumeRoot: { _ in nil })
            .run(assetIds: [a.id, b.id])
        #expect(offline.total == 2 && offline.offline == 2)
        #expect(offline.rebuilt == 0 && offline.failed == 0 && offline.isFinished)
        #expect(try Data(contentsOf: thumbnailA) == dataA)
        #expect(try Data(contentsOf: thumbnailB) == dataB)

        // The volume is there, but one original is gone and one is no picture any more.
        try FileManager.default.removeItem(at: photos.appending(path: "a.jpg"))
        try Data("kein Bild".utf8).write(to: photos.appending(path: "b.jpg"))
        let broken = try await ThumbnailRebuilder(catalog: catalog).run(assetIds: [a.id, b.id])
        #expect(broken.failed == 2 && broken.rebuilt == 0 && broken.offline == 0)
        #expect(broken.failures.count == 2)
        #expect(try Data(contentsOf: thumbnailA) == dataA)
        #expect(try Data(contentsOf: thumbnailB) == dataB)

        // A photo that left the catalog is not counted at all.
        try await catalog.dbPool.write { db in try Asset.remove(db, assetIds: [a.id]) }
        let gone = try await ThumbnailRebuilder(catalog: catalog, volumeRoot: { _ in nil }).run(assetIds: [a.id, b.id])
        #expect(gone.total == 1 && gone.offline == 1)
    }

    @Test func restoringAnUneditedPhotoRetiresTheLaterRenderOnly() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let (a, b) = (try await self.photo("a.jpg"), try await self.photo("b.jpg"))
        let previews = catalog.previews
        let backup = try CatalogBackup.create(catalog)
        let smart = try await SmartPreviewGenerator(catalog: catalog).run(assetIds: [a.id, b.id])
        #expect(smart.created == 2)
        try await catalog.dbPool.write { db in
            var settings = DevelopSettings()
            settings.tone.exposure = -2
            try Edit.save(db, assetId: a.id, settings: settings)
            try db.execute(sql: "UPDATE file SET partialHash = 'changed' WHERE name = 'b.jpg'")
        }
        #expect(try await EditRenderer(catalog: catalog).run().rendered == 1)
        await PreviewGenerator(catalog: catalog).ensure(.full, assetIds: [a.id])
        #expect(previews.has(.full, for: a.uuid))
        try catalog.dbPool.close()
        let restored = try CatalogBackup.restore(of: backup, catalogURL: catalog.url)
        for level in PreviewLevel.allCases { #expect(!previews.has(level, for: a.uuid)) }
        #expect(previews.hasSmart(for: a.uuid))
        #expect(!previews.hasSmart(for: b.uuid))
        let offline = PreviewGenerator(catalog: restored, volumeRoot: { _ in nil })
        await offline.ensure(.thumbnail, assetIds: [a.id, b.id])
        #expect(previews.has(.thumbnail, for: a.uuid))
        #expect(!previews.has(.thumbnail, for: b.uuid))
        await PreviewGenerator(catalog: restored).ensure(.thumbnail, assetIds: [b.id])
        #expect(previews.has(.thumbnail, for: b.uuid))
    }

    /// The grid asks for this when a thumbnail shows nothing.
    @Test func aDamagedThumbnailIsMadeAgainOnceTheOriginalIsInReach() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let photo = try await self.photo("a.jpg")
        let thumbnail = catalog.previews.thumbnailURL(for: photo.uuid)
        let whole = try Data(contentsOf: thumbnail)
        let light = try brightness(of: thumbnail)

        // A whole one is left alone.
        let generator = PreviewGenerator(catalog: catalog)
        try FileManager.default.setAttributes([.modificationDate: Date.distantPast], ofItemAtPath: thumbnail.path)
        let written = try FileManager.default.attributesOfItem(atPath: thumbnail.path)[.modificationDate] as? Date
        await generator.ensure(.thumbnail, assetIds: [photo.id])
        #expect(try FileManager.default.attributesOfItem(atPath: thumbnail.path)[.modificationDate] as? Date == written)
        #expect(try Data(contentsOf: thumbnail) == whole)

        try clearPictureData(of: thumbnail)
        let damaged = try Data(contentsOf: thumbnail)
        await PreviewGenerator(catalog: catalog, volumeRoot: { _ in nil }).ensure(.thumbnail, assetIds: [photo.id])
        #expect(try Data(contentsOf: thumbnail) == damaged)

        await generator.ensure(.thumbnail, assetIds: [photo.id])
        #expect(try abs(brightness(of: thumbnail) - light) < 2)
    }

    @Test func aDevelopedPhotoGetsItsDevelopedThumbnailAgain() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let photo = try await self.photo("a.jpg")
        let thumbnail = catalog.previews.thumbnailURL(for: photo.uuid)
        let plain = try look(of: thumbnail)

        // Two stops darker and the left half only.
        var changed = DevelopSettings()
        changed.tone.exposure = -2
        changed.crop = .init(x: 0, y: 0, w: 0.5, h: 1)
        let settings = changed
        try await catalog.dbPool.write { db in try Edit.save(db, assetId: photo.id, settings: settings) }
        #expect(try await EditRenderer(catalog: catalog).run().rendered == 1)
        let developed = try look(of: thumbnail)
        #expect(developed.brightness < plain.brightness * 0.7)
        #expect(developed.width < developed.height)
        let stamp = try await self.photo("a.jpg").renderStamp
        // A full-size preview of the developed picture is there.
        let full = try #require(PreviewRenderer.render(photos.appending(path: "a.jpg"), level: .full, settings: settings))
        try PreviewRenderer.store(full, as: .full, for: photo.uuid, in: catalog.previews)

        try spoilThumbnail(of: photo.uuid)
        let result = try await ThumbnailRebuilder(catalog: catalog).run(assetIds: [photo.id])

        #expect(result.rebuilt == 1 && result.failed == 0)
        let rebuilt = try look(of: thumbnail)
        // The developed picture, not the photo as it came.
        #expect(rebuilt.width == developed.width && rebuilt.height == developed.height)
        #expect(abs(rebuilt.brightness - developed.brightness) < 3)
        // The settings and what the catalog knows about their previews are as before.
        let (kept, pending, after) = try await catalog.dbPool.read { db in
            (try Edit.settings(db, assetId: photo.id), try Edit.pendingCount(db), try GridPhoto.fetchGrid(db).first)
        }
        #expect(kept == settings)
        #expect(pending == 0)
        #expect(after?.renderStamp == stamp && after?.isEdited == true)
        #expect(catalog.previews.has(.standard, for: photo.uuid))
        #expect(catalog.previews.has(.full, for: photo.uuid))
    }
}

/// Keeps the last progress a run reported.
private final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var value: ThumbnailRebuildResult?

    func note(_ result: ThumbnailRebuildResult) {
        lock.withLock { value = result }
    }

    var last: ThumbnailRebuildResult? {
        lock.withLock { value }
    }
}
