import CoreGraphics
import Foundation
import GRDB
import ImageIO
import Testing

@testable import FolioCatalog
@testable import FolioCore
@testable import FolioImport

/// The RAW files in `assets/RAW`. The repository does not hold them (`/assets/` is
/// ignored), so the tests that need them only run where the folder has some.
private enum RawSamples {
    static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "assets/RAW", directoryHint: .isDirectory)

    static let files: [URL] =
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
        .filter { SupportedFormats.isRaw($0) }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

    static var isAvailable: Bool { !files.isEmpty }

    /// Everything in the folder with size and modification date: what must be the same
    /// after a test as before it.
    static func state() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted().map { name in
            let attributes = try FileManager.default.attributesOfItem(atPath: folder.appending(path: name).path)
            return "\(name) \(attributes[.size] ?? 0) \(attributes[.modificationDate] ?? 0)"
        }
    }
}

/// Real RAW files through import, previews, developing, export and smart previews.
/// The originals are only read: every test checks that their folder is as it was.
@Suite(.enabled(if: RawSamples.isAvailable, "no RAW files in assets/RAW"))
struct RawSampleImportTests {
    let root: URL
    let catalog: Catalog
    let before: [String]

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appending(path: "folio-raw-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        catalog = try Catalog(url: root.appending(path: "Raw.folio", directoryHint: .isDirectory))
        before = try RawSamples.state()
    }

    private func finish() throws {
        #expect(try RawSamples.state() == before)
        try? FileManager.default.removeItem(at: root)
    }

    private struct Imported: Decodable, FetchableRecord {
        var id: Int64
        var uuid: String
        var fileName: String
        var width: Int
        var height: Int
        var orientation: Int
        var cameraModel: String?
        var lens: String?
        var iso: Int?

        /// Width divided by height of the picture as it is shown.
        var ratio: Double {
            (5...8).contains(orientation) ? Double(height) / Double(width) : Double(width) / Double(height)
        }
        var longEdge: Int { max(width, height) }
    }

    private func importSamples() async throws -> [Imported] {
        let result = try await Importer(catalog: catalog).addFolder(RawSamples.folder)
        #expect(result.imported == RawSamples.files.count)
        #expect(result.failed == 0)
        return try await catalog.dbPool.read { db in
            try Imported.fetchAll(
                db,
                sql: """
                    SELECT asset.id, asset.uuid, file.name AS fileName, asset.width, asset.height, asset.orientation,
                           exif.cameraModel, exif.lens, exif.iso
                    FROM asset JOIN file ON file.id = asset.fileId LEFT JOIN exif ON exif.assetId = asset.id
                    ORDER BY file.name
                    """)
        }
    }

    private func size(of url: URL) throws -> (width: Int, height: Int, depth: Int) {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        return (
            try #require(properties[kCGImagePropertyPixelWidth] as? Int),
            try #require(properties[kCGImagePropertyPixelHeight] as? Int),
            properties[kCGImagePropertyDepth] as? Int ?? 8
        )
    }

    private func hasRatio(_ size: (width: Int, height: Int, depth: Int), of photo: Imported) -> Bool {
        abs(Double(size.width) / Double(size.height) / photo.ratio - 1) < 0.02
    }

    /// The mean brightness of an image file, 0 … 255.
    private func brightness(of url: URL) throws -> Double {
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
        return sum / Double(w * h * 3)
    }

    @Test func rawFilesComeInWithMetadataAndThumbnailsInTheirProportions() async throws {
        let photos = try await importSamples()
        #expect(photos.count == RawSamples.files.count)
        for photo in photos {
            #expect(photo.cameraModel?.isEmpty == false, "\(photo.fileName)")
            #expect(photo.lens?.isEmpty == false, "\(photo.fileName)")
            #expect((photo.iso ?? 0) > 0, "\(photo.fileName)")
            #expect(photo.longEdge >= 3000, "\(photo.fileName)")
            // A Sony RAW embeds a 16:9 preview squeezed from the 3:2 frame; the
            // thumbnail must show the picture, not that.
            let thumbnail = try size(of: catalog.previews.thumbnailURL(for: photo.uuid))
            #expect(max(thumbnail.width, thumbnail.height) == 320, "\(photo.fileName)")
            #expect(hasRatio(thumbnail, of: photo), "\(photo.fileName): \(thumbnail.width) × \(thumbnail.height)")
        }
        try finish()
    }

    @Test func thumbnailsFromTheEmbeddedPreviewAreMadeAgainInTheirProportions() async throws {
        let photos = try await importSamples()
        // What 0.6.0 wrote: the preview embedded in the file, whatever its shape.
        var squeezed = 0
        for (photo, url) in zip(photos, RawSamples.files) {
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 320,
            ]
            let embedded = try #require(CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary))
            try PreviewRenderer.store(DecodedImage(embedded), as: .thumbnail, for: photo.uuid, in: catalog.previews)
            if !hasRatio(try size(of: catalog.previews.thumbnailURL(for: photo.uuid)), of: photo) { squeezed += 1 }
        }
        // Only a file that embeds a squeezed preview shows the fault.
        let hasSony = RawSamples.files.contains { $0.pathExtension.lowercased() == "arw" }
        #expect(squeezed > 0 || !hasSony)

        let result = try await ThumbnailRebuilder(catalog: catalog).run(assetIds: photos.map(\.id))

        #expect(result.rebuilt == photos.count && result.failed == 0 && result.offline == 0)
        for photo in photos {
            let thumbnail = try size(of: catalog.previews.thumbnailURL(for: photo.uuid))
            #expect(max(thumbnail.width, thumbnail.height) == 320, "\(photo.fileName)")
            #expect(hasRatio(thumbnail, of: photo), "\(photo.fileName): \(thumbnail.width) × \(thumbnail.height)")
        }
        try finish()
    }

    @Test func loupePreviewsOfARawHaveItsProportionsAndEveryPixel() async throws {
        let photos = try await importSamples()
        for (photo, url) in zip(photos, RawSamples.files) {
            let fitted = try #require(await PictureWork.run { PreviewRenderer.fitted(url, maxPixelSize: 2560) })
            #expect(max(fitted.image.width, fitted.image.height) == 2560, "\(photo.fileName)")
            #expect(hasRatio((fitted.image.width, fitted.image.height, 8), of: photo), "\(photo.fileName)")

            let full = try #require(await PictureWork.run { PreviewRenderer.fullSize(url) })
            #expect(max(full.image.width, full.image.height) == photo.longEdge, "\(photo.fileName)")
            #expect(hasRatio((full.image.width, full.image.height, 8), of: photo), "\(photo.fileName)")
        }
        try finish()
    }

    @Test func aDevelopedRawGetsNewPreviewsAndIsExported() async throws {
        let photos = try await importSamples()
        var change = DevelopSettings()
        change.tone.exposure = 1
        let brighter = change
        var plain: [String: Double] = [:]
        for photo in photos {
            plain[photo.uuid] = try brightness(of: catalog.previews.thumbnailURL(for: photo.uuid))
        }
        try await catalog.dbPool.write { db in
            for photo in photos { try Edit.save(db, assetId: photo.id, settings: brighter) }
        }

        let rendered = try await EditRenderer(catalog: catalog).run()
        #expect(rendered.rendered == photos.count)
        #expect(rendered.failed == 0)
        for photo in photos {
            let thumbnail = catalog.previews.thumbnailURL(for: photo.uuid)
            #expect(try brightness(of: thumbnail) > (plain[photo.uuid] ?? 255) + 10, "\(photo.fileName)")
            #expect(hasRatio(try size(of: thumbnail), of: photo), "\(photo.fileName)")
            let standard = try size(of: catalog.previews.url(for: photo.uuid, level: .standard))
            #expect(max(standard.width, standard.height) == 2560, "\(photo.fileName)")
        }

        var options = ExportOptions()
        options.longEdge = 1200
        let jpegs = try await Exporter(catalog: catalog)
            .run(assetIds: photos.map(\.id), options: options, to: root.appending(path: "JPEG"))
        #expect(jpegs.exported == photos.count)
        #expect(jpegs.failed == 0 && jpegs.fromSmartPreview == 0)
        for (photo, file) in zip(photos, jpegs.files) {
            let exported = try size(of: file)
            #expect(max(exported.width, exported.height) == 1200, "\(photo.fileName)")
            #expect(hasRatio(exported, of: photo), "\(photo.fileName)")
            #expect(file.pathExtension == "jpg")
        }

        // A TIFF keeps 16 bits per channel.
        options.format = .tiff
        options.longEdge = 600
        let tiff = try await Exporter(catalog: catalog)
            .run(assetIds: [photos[0].id], options: options, to: root.appending(path: "TIFF"))
        #expect(try size(of: try #require(tiff.files.first)).depth == 16)
        try finish()
    }

    @Test func aSmartPreviewStandsInForARaw() async throws {
        let photos = try await importSamples()
        let made = try await SmartPreviewGenerator(catalog: catalog).run(assetIds: photos.map(\.id))
        #expect(made.created == photos.count)
        #expect(made.failed == 0)
        for photo in photos {
            let smart = try size(of: catalog.previews.smartURL(for: photo.uuid))
            #expect(max(smart.width, smart.height) == SmartPreviewGenerator.pixelSize, "\(photo.fileName)")
            #expect(hasRatio(smart, of: photo), "\(photo.fileName)")
        }

        // The volume goes away: the export develops from the smart previews.
        var change = DevelopSettings()
        change.tone.contrast = 20
        let settings = change
        try await catalog.dbPool.write { db in
            for photo in photos { try Edit.save(db, assetId: photo.id, settings: settings) }
        }
        var options = ExportOptions()
        options.longEdge = 1000
        let exported = try await Exporter(catalog: catalog, volumeRoot: { _ in nil })
            .run(assetIds: photos.map(\.id), options: options, to: root.appending(path: "Export"))
        #expect(exported.exported == photos.count)
        #expect(exported.fromSmartPreview == photos.count)
        for (photo, file) in zip(photos, exported.files) {
            #expect(hasRatio(try size(of: file), of: photo), "\(photo.fileName)")
        }
        try finish()
    }
}
