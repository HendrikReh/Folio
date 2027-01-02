import CoreGraphics
import FolioCore
import Foundation
import GRDB
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FolioCatalog
@testable import FolioImport

/// Standard and full-size previews: the second pass of an import and the cache behind
/// the loupe.
extension ImporterTests {
    /// A generator that finds the test's volume and never thinks the disk is full.
    private func generator(freeBytes: Int64 = .max) -> PreviewGenerator {
        var generator = PreviewGenerator(
            catalog: catalog,
            volumeRoot: { VolumeLocator.rootURL(forVolumeUUID: $0) },
            freeBytes: { _ in freeBytes })
        generator.minimumFreeBytes = 1_000
        return generator
    }

    private func waiting() async throws -> Int {
        try await catalog.dbPool.read { db in try PreviewRequest.count(db) }
    }

    private func pixelSize(_ url: URL) throws -> [Int] {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let props = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        return [try #require(props[kCGImagePropertyPixelWidth] as? Int), try #require(props[kCGImagePropertyPixelHeight] as? Int)]
    }

    private func size(of decoded: DecodedImage) -> [Int] {
        [decoded.image.width, decoded.image.height]
    }

    private func importing(_ level: PreviewLevel) -> Importer {
        var importer = Importer(catalog: catalog)
        importer.previewLevel = level
        return importer
    }

    @Test func anImportOfThumbnailsAsksForNoPreviews() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)

        #expect(try await waiting() == 0)
        let result = try await generator().run()
        #expect(result.total == 0 && result.created == 0 && result.isFinished)
        #expect(!catalog.previews.has(.standard, for: try await photo("a.jpg").uuid))
    }

    @Test func theSecondPassMakesStandardPreviews() async throws {
        try makeJPEG(named: "large.jpg", date: "2016:08:14 10:00:00", width: 3000)
        try makeJPEG(named: "small.jpg", date: "2016:08:14 11:00:00", width: 640)
        _ = try await importing(.standard).addFolder(photos)
        #expect(try await waiting() == 2)

        let result = try await generator().run()

        #expect(result.total == 2)
        #expect(result.created == 2)
        #expect(result.existing == 0 && result.offline == 0 && result.failed == 0)
        #expect(result.stop == nil && result.isFinished)
        #expect(try await waiting() == 0)

        let large = try await photo("large.jpg").uuid
        let small = try await photo("small.jpg").uuid
        #expect(try pixelSize(catalog.previews.url(for: large, level: .standard)) == [2560, 1707])
        // A small original is not blown up.
        #expect(try pixelSize(catalog.previews.url(for: small, level: .standard)) == [640, 426])
        #expect(!catalog.previews.has(.full, for: large))
    }

    @Test func fullSizeIncludesTheStandardPreview() async throws {
        try makeJPEG(named: "large.jpg", date: "2016:08:14 10:00:00", width: 3000)
        _ = try await importing(.full).addFolder(photos)

        let result = try await generator().run()

        #expect(result.created == 1)
        let uuid = try await photo("large.jpg").uuid
        #expect(try pixelSize(catalog.previews.url(for: uuid, level: .standard)) == [2560, 1707])
        #expect(try pixelSize(catalog.previews.url(for: uuid, level: .full)) == [3000, 2000])
    }

    @Test func previewsAreUpright() async throws {
        // 600 x 400 pixels, to be shown turned by 90 degrees.
        try makeJPEG(named: "turned.jpg", date: "2016:08:14 10:00:00", width: 600)
        let url = photos.appending(path: "turned.jpg")
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImageFromSource(
            destination, source, 0, [kCGImagePropertyOrientation: 6] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))

        _ = try await importing(.full).addFolder(photos)
        _ = try await generator().run()

        let uuid = try await photo("turned.jpg").uuid
        #expect(try pixelSize(catalog.previews.url(for: uuid, level: .standard)) == [400, 600])
        #expect(try pixelSize(catalog.previews.url(for: uuid, level: .full)) == [400, 600])
    }

    @Test func whatIsThereIsNotMadeAgain() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        _ = try await importing(.standard).addFolder(photos)
        _ = try await generator().run()
        let a = try await photo("a.jpg")
        let b = try await photo("b.jpg")
        let standard = catalog.previews.url(for: a.uuid, level: .standard)
        let written = try #require(try standard.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)

        // The user asks for the standard preview of one and the full size of the other.
        try await catalog.dbPool.write { db in
            try PreviewRequest.add(db, assetIds: [a.id], level: .standard)
            try PreviewRequest.add(db, assetIds: [b.id], level: .full)
        }
        let result = try await generator().run()

        #expect(result.total == 2)
        #expect(result.existing == 1)
        #expect(result.created == 1)
        #expect(catalog.previews.has(.full, for: b.uuid))
        #expect(!catalog.previews.has(.full, for: a.uuid))
        let after = try standard.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        #expect(after == written)
        #expect(try await waiting() == 0)
    }

    @Test func photosOnAVolumeThatIsNotConnectedWaitOnTheList() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        _ = try await importing(.standard).addFolder(photos)

        let offline = PreviewGenerator(catalog: catalog, volumeRoot: { _ in nil }, freeBytes: { _ in .max })
        let result = try await offline.run()

        #expect(result.total == 2)
        #expect(result.offline == 2)
        #expect(result.created == 0 && result.failed == 0)
        #expect(result.isFinished && result.stop == nil)
        // They are made once the volume is back.
        #expect(try await waiting() == 2)
        #expect(try await generator().run().created == 2)
        #expect(try await waiting() == 0)
    }

    @Test func aMissingOrBrokenOriginalFailsAndLeavesTheList() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        try makeJPEG(named: "c.jpg", date: "2016:08:14 12:00:00")
        _ = try await importing(.standard).addFolder(photos)
        try FileManager.default.removeItem(at: photos.appending(path: "a.jpg"))
        try Data("kein Bild".utf8).write(to: photos.appending(path: "b.jpg"))

        let result = try await generator().run()

        #expect(result.created == 1)
        #expect(result.failed == 2)
        #expect(result.failures.count == 2)
        #expect(result.failures.contains { $0.contains("a.jpg") })
        #expect(result.failures.contains { $0.contains("b.jpg") })
        #expect(try await waiting() == 0)
        #expect(catalog.previews.has(.standard, for: try await photo("c.jpg").uuid))
    }

    @Test func aRunWritesNoMoreThanTheCacheHolds() async throws {
        for index in 0..<6 {
            try makeJPEG(named: "p\(index).jpg", date: "2016:08:14 10:0\(index):00")
        }
        _ = try await importing(.standard).addFolder(photos)
        var limited = generator()
        limited.concurrency = 1  // batches of four
        limited.standardByteLimit = 1

        let result = try await limited.run()

        #expect(result.stop == .limitReached)
        #expect(result.created == 4)
        #expect(result.dropped == 2)
        #expect(result.isFinished)
        // What could not be made is off the list, or every launch would start it again.
        #expect(try await waiting() == 0)
        #expect(catalog.previews.usage(of: .standard).fileCount == 4)
    }

    @Test func aNearlyFullDiskStopsTheRun() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await importing(.standard).addFolder(photos)

        let result = try await generator(freeBytes: 10).run()

        #expect(result.stop == .diskFull)
        #expect(result.created == 0)
        #expect(result.dropped == 1)
        #expect(catalog.previews.usage(of: .standard).fileCount == 0)
    }

    @Test func aCancelledRunLeavesTheListForLater() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await importing(.standard).addFolder(photos)
        let generator = generator()

        let run = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await generator.run()
        }
        await #expect(throws: (any Error).self) { try await run.value }

        #expect(try await waiting() == 1)
        #expect(try await generator.run().created == 1)
    }

    @Test func cancellingARunStartsNoMorePreviewsAndKeepsTheList() async throws {
        for index in 0..<6 { try makeJPEG(named: "\(index).jpg", date: "2016:08:14 10:00:0\(index)") }
        _ = try await importing(.standard).addFolder(photos)
        let generator = PreviewGenerator(
            catalog: catalog,
            volumeRoot: { uuid in
                // The batch is read and nothing of it is made yet.
                withUnsafeCurrentTask { $0?.cancel() }
                return VolumeLocator.rootURL(forVolumeUUID: uuid)
            }, freeBytes: { _ in .max })

        let run = Task { try await generator.run() }
        await #expect(throws: CancellationError.self) { try await run.value }

        #expect(try await waiting() == 6)
        #expect(catalog.previews.usage(of: .standard).fileCount == 0)
        #expect(try await self.generator().run().created == 6)
    }

    @Test func aChangedFileLosesItsOldPreviews() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00", width: 3000)
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        _ = try await importing(.full).addFolder(photos)
        _ = try await generator().run()
        let a = try await photo("a.jpg").uuid
        let b = try await photo("b.jpg").uuid
        #expect(catalog.previews.has(.full, for: a) && catalog.previews.has(.full, for: b))

        try makeJPEG(named: "a.jpg", date: "2016:08:15 10:00:00", width: 1200)
        let second = try await importing(.standard).addFolder(photos)

        #expect(second.updated == 1 && second.skipped == 1)
        #expect(try await photo("a.jpg").uuid == a)
        #expect(catalog.previews.has(.thumbnail, for: a))
        #expect(!catalog.previews.has(.standard, for: a))
        #expect(!catalog.previews.has(.full, for: a))
        // The untouched file keeps its previews and is not asked for again.
        #expect(catalog.previews.has(.standard, for: b) && catalog.previews.has(.full, for: b))
        #expect(try await waiting() == 1)

        _ = try await generator().run()
        #expect(try pixelSize(catalog.previews.url(for: a, level: .standard)) == [1200, 800])
    }

    @Test func neighboursGetTheirPreviewWithoutTheList() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let a = try await photo("a.jpg")
        let b = try await photo("b.jpg")

        await generator().ensure(.standard, assetIds: [a.id])

        #expect(catalog.previews.has(.standard, for: a.uuid))
        #expect(!catalog.previews.has(.standard, for: b.uuid))
        #expect(try await waiting() == 0)
    }

    /// The catalog decides which of the two comes first, so each takes its turn offline.
    @Test(arguments: ["a.jpg", "b.jpg"])
    func aNeighbourOnAnOfflineVolumeDoesNotHoldUpTheOther(offline: String) async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        try await catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "OFFLINE", name: "Offline")
            let folderId = try Folder.findOrCreate(db, volumeId: volumeId, path: "Fotos")
            try db.execute(sql: "UPDATE file SET folderId = ? WHERE name = ?", arguments: [folderId, offline])
        }
        let gone = try await photo(offline)
        let reachable = try await photo(offline == "a.jpg" ? "b.jpg" : "a.jpg")

        await generator().ensure(.standard, assetIds: [gone.id, reachable.id])

        #expect(catalog.previews.has(.standard, for: reachable.uuid))
        #expect(!catalog.previews.has(.standard, for: gone.uuid))
    }

    @Test func cancellingLeavesTheRemainingNeighboursOut() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let neighbours = [try await photo("a.jpg"), try await photo("b.jpg")]
        let generator = PreviewGenerator(
            catalog: catalog,
            volumeRoot: { uuid in
                // The user moves on while the first neighbour is being made.
                withUnsafeCurrentTask { $0?.cancel() }
                return VolumeLocator.rootURL(forVolumeUUID: uuid)
            })

        await Task { await generator.ensure(.standard, assetIds: neighbours.map(\.id)) }.value

        #expect(neighbours.filter { catalog.previews.has(.standard, for: $0.uuid) }.count == 1)
    }

    @Test func theLoupeReadsBackWhatItStored() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00", width: 3000)
        let original = photos.appending(path: "a.jpg")
        let uuid = "0a1b2c3d-0000-4000-8000-000000000001"
        #expect(PreviewRenderer.cached(.standard, for: uuid, in: catalog.previews) == nil)

        let standard = try #require(PreviewRenderer.render(original, level: .standard))
        #expect(size(of: standard) == [2560, 1707])
        let full = try #require(PreviewRenderer.render(original, level: .full))
        #expect(size(of: full) == [3000, 2000])

        let url = try PreviewRenderer.store(standard, as: .standard, for: uuid, in: catalog.previews)
        // Stored a while ago, so that reading it shows as a use.
        try FileManager.default.setAttributes(
            [.modificationDate: Date.now.addingTimeInterval(-86_400)], ofItemAtPath: url.path)

        let cached = try #require(PreviewRenderer.cached(.standard, for: uuid, in: catalog.previews))
        #expect(size(of: cached) == [2560, 1707])
        let used = try #require(try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
        #expect(used.timeIntervalSinceNow > -60)
        // Nothing but the preview is left in its folder.
        let folder = try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
        #expect(folder == ["\(uuid).heic"])

        // A damaged file is thrown out, so the preview is made again.
        try Data("kaputt".utf8).write(to: url)
        #expect(PreviewRenderer.cached(.standard, for: uuid, in: catalog.previews) == nil)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    /// Coloured stripes, or a picture that is transparent all over.
    private func drawing(isTransparent: Bool = false) throws -> DecodedImage {
        let context = try #require(
            CGContext(
                data: nil, width: 320, height: 213, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: (isTransparent ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast).rawValue))
        for index in 0..<(isTransparent ? 0 : 8) {
            context.setFillColor(CGColor(red: 0.9, green: Double(index) / 8, blue: 0.4, alpha: 1))
            context.fill(CGRect(x: index * 40, y: 0, width: 40, height: 213))
        }
        return DecodedImage(try #require(context.makeImage()))
    }

    /// Writes a HEIC as Folio does that cannot be decoded.
    private static func encodeSpoiled(_ image: CGImage, quality: Double, to url: URL) -> Bool {
        PreviewRenderer.encodeHEIC(image, quality: quality, to: url) && (try? clearPictureData(of: url)) != nil
    }

    private func files(beside url: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
    }

    /// A layer takes this form as it is. Anything else Core Animation would decode or
    /// convert once more on the main thread.
    @Test(arguments: [PreviewLevel.thumbnail, .standard])
    func aPreviewComesReadyForTheLayerWithThePixelsOfTheFile(_ level: PreviewLevel) async throws {
        let uuid = "0a1b2c3d-0000-4000-8000-000000000001"
        let previews = catalog.previews
        let picture = try drawing()
        let see = try drawing(isTransparent: true)
        func pixels(_ image: CGImage) throws -> Data {
            let space = try #require(image.colorSpace)
            let context = try #require(CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            let data = try #require(context.data)
            return Data(bytes: data, count: image.width * 4 * image.height)
        }
        // The grid reads its thumbnails by their address, the loupe its previews by the photo.
        func read() async -> DecodedImage? {
            await PictureWork.run {
                level == .thumbnail
                    ? PreviewRenderer.thumbnail(at: previews.thumbnailURL(for: uuid))
                    : PreviewRenderer.cached(level, for: uuid, in: previews)
            }
        }

        #expect(await read() == nil)
        let url = try await PictureWork.run { try PreviewRenderer.store(picture, as: level, for: uuid, in: previews) }
        let file = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let expected = try #require(CGImageSourceCreateImageAtIndex(file, 0, nil))
        let ready = try #require(await read()).image
        #expect(ready.byteOrderInfo == .order32Little && ready.alphaInfo == .premultipliedFirst)
        #expect(ready.colorSpace == expected.colorSpace)
        #expect(try pixels(ready) == pixels(expected))

        // See-through pictures keep their form: nothing drawn is no damage there.
        _ = try await PictureWork.run { try PreviewRenderer.store(see, as: level, for: uuid, in: previews) }
        #expect(await read() != nil)
        #expect(previews.has(level, for: uuid))

        // ImageIO hands out a picture for this file too, but it draws nothing.
        #expect(await PictureWork.run { Self.encodeSpoiled(picture.image, quality: 0.8, to: url) })
        #expect(await read() == nil)
        // A thumbnail stays until the new one is there: the original may be out of reach.
        #expect(previews.has(level, for: uuid) == (level == .thumbnail))
    }

    @Test func aThumbnailThatCannotBeDecodedIsWrittenAgain() async throws {
        let picture = try drawing()
        // ImageIO does not say that it cannot decode the file. The image draws nothing.
        let spoiled = root.appending(path: "spoiled.heic")
        #expect(await PictureWork.run { Self.encodeSpoiled(picture.image, quality: 0.7, to: spoiled) })
        #expect(try pixelSize(spoiled) == [320, 213])
        #expect(try brightness(of: spoiled) == 0)

        let url = catalog.previews.thumbnailURL(for: "0a1b2c3d-0000-4000-8000-000000000001")
        let attempts = try await PictureWork.run {
            var attempts = 0
            try PreviewRenderer.writeHEIC(picture.image, to: url, quality: 0.7, failure: .thumbnailFailed(url)) {
                attempts += 1
                return attempts == 1
                    ? Self.encodeSpoiled($0, quality: $1, to: $2) : PreviewRenderer.encodeHEIC($0, quality: $1, to: $2)
            }
            return attempts
        }

        #expect(attempts == 2)
        #expect(try brightness(of: url) > 100)
        #expect(try files(beside: url) == [url.lastPathComponent])
    }

    @Test func aThumbnailThatNeverCanBeDecodedLeavesTheOldOne() async throws {
        let picture = try drawing()
        let url = catalog.previews.thumbnailURL(for: "0a1b2c3d-0000-4000-8000-000000000001")
        try await PictureWork.run {
            try PreviewRenderer.writeHEIC(picture.image, to: url, quality: 0.7, failure: .thumbnailFailed(url))
        }
        let old = try Data(contentsOf: url)

        await #expect(throws: ImportError.self) {
            try await PictureWork.run {
                try PreviewRenderer.writeHEIC(
                    picture.image, to: url, quality: 0.7, failure: .thumbnailFailed(url), encode: Self.encodeSpoiled)
            }
        }

        #expect(try Data(contentsOf: url) == old)
        #expect(try files(beside: url) == [url.lastPathComponent])
    }

    /// Nothing to see is not the same as not to be decoded.
    @Test func aTransparentPictureIsWrittenAtTheFirstAttempt() async throws {
        let picture = try drawing(isTransparent: true)
        let url = catalog.previews.thumbnailURL(for: "0a1b2c3d-0000-4000-8000-000000000001")

        let attempts = try await PictureWork.run {
            var attempts = 0
            try PreviewRenderer.writeHEIC(picture.image, to: url, quality: 0.7, failure: .thumbnailFailed(url)) {
                attempts += 1
                return PreviewRenderer.encodeHEIC($0, quality: $1, to: $2)
            }
            return attempts
        }

        #expect(attempts == 1)
        #expect(try brightness(of: url) == 0)
    }

    @Test func excludingAPhotoRemovesAllItsPreviews() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await importing(.full).addFolder(photos)
        _ = try await generator().run()
        let a = try await photo("a.jpg")
        try await catalog.dbPool.write { db in try Asset.setFlag(db, assetIds: [a.id], flag: .rejected) }

        #expect(try await catalog.excludeRejected(assetIds: [a.id]) == 1)
        #expect(PreviewLevel.allCases.allSatisfy { !catalog.previews.has($0, for: a.uuid) })
    }
}
