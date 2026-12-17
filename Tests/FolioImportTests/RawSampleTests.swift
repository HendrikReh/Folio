import CoreGraphics
import Foundation
import GRDB
import ImageIO
import Testing

@testable import FolioCatalog
@testable import FolioCore
@testable import FolioImport
import FolioRender

/// The RAW files in `assets/RAW` and the DNGs of DxO PureRAW in `assets/PureRAW…`.
/// The repository does not hold them (`/assets/` is ignored), so the tests that need
/// them only run where the folders have some. `FOLIO_ASSETS` names another `assets`
/// folder, for a worktree, which has none of its own.
///
/// The same as in the render tests' `RawSampleTests`: keep the two alike.
private enum RawSamples {
    static let assets: URL =
        ProcessInfo.processInfo.environment["FOLIO_ASSETS"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "assets", directoryHint: .isDirectory)

    static let folder = assets.appending(path: "RAW", directoryHint: .isDirectory)

    /// Every RAW file in `assets/RAW`.
    static let allFiles: [URL] = rawFiles(in: folder)

    /// The RAW files the tests take. `assets/RAW` may hold hundreds of files, and every
    /// test over every one of them takes hours. So the tests take a few of each kind:
    /// of every camera, file type and way the file says which side is up, the first and
    /// the last by name. `FOLIO_ALL_SAMPLES=1` makes them take every file.
    static let files: [URL] =
        ProcessInfo.processInfo.environment["FOLIO_ALL_SAMPLES"] == "1" ? allFiles : chosen(from: allFiles)

    static var isAvailable: Bool { !files.isEmpty }

    private static func chosen(from all: [URL]) -> [URL] {
        Dictionary(grouping: all, by: kind)
            .values
            .flatMap { urls in urls.count <= 2 ? urls : [urls[0], urls[urls.count - 1]] }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Camera, file type and how the file tells which side is up: by its orientation
    /// tag, only in the camera's notes (a Canon in portrait with the automatic
    /// rotation switched off, see `CameraOrientation`), or not at all because it was
    /// held level.
    private static func kind(of url: URL) -> String {
        let properties = CGImageSourceCreateWithURL(url as CFURL, nil)
            .flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] }
        let tiff = properties?[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let model = tiff?[kCGImagePropertyTIFFModel] as? String ?? "?"
        let tag = properties?[kCGImagePropertyOrientation] as? Int ?? 1
        let way = (5...8).contains(tag) ? "tag" : CameraOrientation.read(from: url) != nil ? "notes" : "level"
        return "\(model) \(url.pathExtension.lowercased()) \(way)"
    }

    /// The folders of PureRAW's DNGs, one per version: `PureRAW4` and so on.
    static let pureRawFolders: [URL] =
        ((try? FileManager.default.contentsOfDirectory(at: assets, includingPropertiesForKeys: nil)) ?? [])
        .filter { $0.lastPathComponent.hasPrefix("PureRAW") }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

    /// Linear DNGs: demosaiced and denoised by PureRAW.
    static let pureRawFiles: [URL] = pureRawFolders.flatMap { rawFiles(in: $0) }

    private static func rawFiles(in folder: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { SupportedFormats.isRaw($0) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Everything in the sample folders with size and modification date: what must be
    /// the same after a test as before it.
    static func state() throws -> [String] {
        try ([folder] + pureRawFolders).flatMap { folder in
            try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted().map { name in
                let attributes = try FileManager.default.attributesOfItem(atPath: folder.appending(path: name).path)
                return "\(folder.lastPathComponent)/\(name) \(attributes[.size] ?? 0) \(attributes[.modificationDate] ?? 0)"
            }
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

    /// Imports the files the tests take, not the whole folder, which may hold hundreds.
    private func importSamples(_ files: [URL] = RawSamples.files) async throws -> [Imported] {
        let result = try await Importer(catalog: catalog).addFiles(files)
        #expect(result.failed == 0)
        #expect(result.imported == files.count)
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

    @Test func importAlongsideLoupeDecodesAndExport() async throws {
        let files = RawSamples.files
        let photo = try #require(files.first)
        let seed = try await importSamples([photo])
        let target = root.appending(path: "Concurrent.folio")
        let other = try Catalog(url: target)
        async let imported = Importer(catalog: other).addFiles(files)
        async let exported = Exporter(catalog: catalog).run(assetIds: seed.map(\.id), options: ExportOptions(),
                                                            to: root.appending(path: "JPEG"))
        for file in files.prefix(6) {
            let frame = await PictureWork.run(qos: .userInitiated) {
                PreviewRenderer.render(file, level: .standard)
            }
            #expect(frame != nil)
        }
        let results = try await (imported, exported)
        #expect(results.0.imported == files.count && results.0.failed == 0)
        #expect(results.1.exported == 1 && results.1.failed == 0)
        try finish()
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

        // A DNG names the RAW it came from and carries the camera's data.
        options.format = .dng
        let dngs = try await Exporter(catalog: catalog)
            .run(assetIds: photos.map(\.id), options: options, to: root.appending(path: "DNG"))
        #expect(dngs.exported == photos.count)
        for (photo, file) in zip(photos, dngs.files) {
            let source = try #require(CGImageSourceCreateWithURL(file as CFURL, nil))
            let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
            let dng = try #require(properties[kCGImagePropertyDNGDictionary] as? [CFString: Any])
            #expect(dng[kCGImagePropertyDNGOriginalRawFileName] as? String == photo.fileName)
            let tiff = try #require(properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any])
            #expect(tiff[kCGImagePropertyTIFFModel] as? String == photo.cameraModel, "\(photo.fileName)")
            // Upright already: the exported picture has no orientation to apply.
            let exported = try size(of: file)
            #expect(max(exported.width, exported.height) == 600, "\(photo.fileName)")
            #expect(hasRatio((exported.width, exported.height, 16), of: photo), "\(photo.fileName)")
            #expect(RenderSource.holdsRenderedPicture(file))
            // And no camera's note that would turn it a second time.
            #expect(CameraOrientation.read(from: file) == nil, "\(photo.fileName)")
        }
        options.includesMetadata = false
        options.nameTemplate = "{seq}"
        let anonymous = try await Exporter(catalog: catalog)
            .run(assetIds: [photos[0].id], options: options, to: root.appending(path: "Anonymous"))
        let data = try Data(contentsOf: #require(anonymous.files.first))
        #expect(data.range(of: Data(photos[0].fileName.utf8)) == nil)
        try finish()
    }

    // MARK: Canon files whose orientation tag does not say that they were taken in portrait

    private static let untoldFiles = (RawSamples.files + RawSamples.pureRawFiles)
        .filter { CameraOrientation.read(from: $0) != nil }

    /// The picture as 24 × 24 grey values around their mean, turned by half if asked.
    private func pattern(_ image: CGImage, upsideDown: Bool = false) -> [Double] {
        let side = 24
        var buffer = [UInt8](repeating: 0, count: side * side)
        buffer.withUnsafeMutableBytes { raw in
            let context = CGContext(
                data: raw.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        let values = (upsideDown ? buffer.reversed() : buffer).map(Double.init)
        let mean = values.reduce(0, +) / Double(values.count)
        return values.map { $0 - mean }
    }

    /// 1 for the same picture, around 0 for pictures that have nothing to do with each other.
    private func likeness(_ a: [Double], _ b: [Double]) -> Double {
        let product = zip(a, b).reduce(0) { $0 + $1.0 * $1.1 }
        let sizes = (a.reduce(0) { $0 + $1 * $1 } * b.reduce(0) { $0 + $1 * $1 }).squareRoot()
        return sizes > 0 ? product / sizes : 0
    }

    private func image(at url: URL) throws -> CGImage {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    /// ImageIO's pictures are turned by `CameraOrientation`, the RAW decoder turns its own:
    /// both have to show the same picture the same way up.
    @Test(.enabled(if: !untoldFiles.isEmpty, "no Canon file in portrait whose tag says upright"), arguments: untoldFiles)
    func everyWayToDecodeShowsTheSameWayUp(_ url: URL) async throws {
        let result = try await Importer(catalog: catalog).addFiles([url])
        #expect(result.imported == 1 && result.failed == 0)
        let photo = try #require(try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }.first)
        let orientation = try await catalog.dbPool.read { db in try Int.fetchOne(db, sql: "SELECT orientation FROM asset") }
        #expect(orientation == CameraOrientation.read(from: url).map { Int($0.rawValue) })

        let developed = try #require(
            await PictureWork.run { PreviewRenderer.developed(url, settings: DevelopSettings(), maxPixelSize: 600) }).image
        #expect(developed.width < developed.height)
        let (right, wrong) = (pattern(developed), pattern(developed, upsideDown: true))
        let pictures = [
            ("thumbnail", try image(at: catalog.previews.thumbnailURL(for: photo.uuid))),
            ("fitted", try #require(await PictureWork.run { PreviewRenderer.fitted(url, maxPixelSize: 2560) }).image),
            ("full", try #require(await PictureWork.run { PreviewRenderer.fullSize(url) }).image),
        ]
        for (name, picture) in pictures {
            #expect(picture.width < picture.height, "\(name)")
            let shown = pattern(picture)
            #expect(likeness(shown, right) > 0.9, "\(name): \(likeness(shown, right))")
            #expect(likeness(shown, right) > likeness(shown, wrong) + 0.2, "\(name): \(likeness(shown, wrong))")
        }
        try finish()
    }

    /// What a catalog holds that 0.7.0 filled: the photo lying on its side everywhere.
    @Test(
        .enabled(
            if: untoldFiles.contains { RawSamples.files.contains($0) },
            "no Canon file in assets/RAW in portrait whose tag says upright"))
    func makingThumbnailsAgainPutsPhotosUpright() async throws {
        let photos = try await importSamples()
        let untold = Set(Self.untoldFiles.map(\.lastPathComponent))
        let previews = catalog.previews
        for photo in photos {
            let thumbnail = DecodedImage(try image(at: previews.thumbnailURL(for: photo.uuid)))
            for level in [PreviewLevel.standard, .full] {
                try PreviewRenderer.store(thumbnail, as: level, for: photo.uuid, in: previews)
            }
            try FileManager.default.createDirectory(
                at: previews.smartURL(for: photo.uuid).deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(
                at: previews.thumbnailURL(for: photo.uuid), to: previews.smartURL(for: photo.uuid))
        }
        let ids = photos.filter { untold.contains($0.fileName) }.map(\.id)
        #expect(!ids.isEmpty)
        try await catalog.dbPool.write { db in
            for id in ids { try db.execute(sql: "UPDATE asset SET orientation = 1 WHERE id = ?", arguments: [id]) }
        }

        let result = try await ThumbnailRebuilder(catalog: catalog).run(assetIds: photos.map(\.id))

        #expect(result.rebuilt == photos.count && result.failed == 0)
        for photo in photos {
            let orientation = try await catalog.dbPool.read { db in
                try Int.fetchOne(db, sql: "SELECT orientation FROM asset WHERE id = ?", arguments: [photo.id])
            }
            #expect(orientation == photo.orientation, "\(photo.fileName)")
            // Only the photos that were turned lose what still shows them lying.
            let kept = !untold.contains(photo.fileName)
            for level in [PreviewLevel.standard, .full] {
                let exists = FileManager.default.fileExists(atPath: previews.url(for: photo.uuid, level: level).path)
                #expect(exists == kept, "\(photo.fileName)")
            }
            #expect(previews.hasSmart(for: photo.uuid) == kept, "\(photo.fileName)")
        }
        try finish()
    }

    // MARK: DNGs of DxO PureRAW

    @Test(.enabled(if: !RawSamples.pureRawFiles.isEmpty, "no DNG from DxO PureRAW in assets/PureRAW…"))
    func pureRawDngsComeInWithMetadataThumbnailsAndPreviews() async throws {
        let photos = try await importSamples(RawSamples.pureRawFiles)
        let urls = Dictionary(uniqueKeysWithValues: RawSamples.pureRawFiles.map { ($0.lastPathComponent, $0) })
        for photo in photos {
            #expect(photo.cameraModel?.isEmpty == false, "\(photo.fileName)")
            #expect(photo.lens?.isEmpty == false, "\(photo.fileName)")
            #expect((photo.iso ?? 0) > 0, "\(photo.fileName)")
            #expect(photo.longEdge >= 3000, "\(photo.fileName)")
            let thumbnail = try size(of: catalog.previews.thumbnailURL(for: photo.uuid))
            #expect(max(thumbnail.width, thumbnail.height) == 320, "\(photo.fileName)")
            #expect(hasRatio(thumbnail, of: photo), "\(photo.fileName): \(thumbnail.width) × \(thumbnail.height)")

            let url = try #require(urls[photo.fileName])
            let standard = try #require(PreviewRenderer.fitted(url, maxPixelSize: PreviewStore.standardPixelSize)).image
            #expect(max(standard.width, standard.height) == PreviewStore.standardPixelSize, "\(photo.fileName)")
            #expect(hasRatio((standard.width, standard.height, 8), of: photo), "\(photo.fileName)")
            let full = try #require(PreviewRenderer.fullSize(url)).image
            #expect(max(full.width, full.height) == photo.longEdge, "\(photo.fileName)")
            #expect(hasRatio((full.width, full.height, 8), of: photo), "\(photo.fileName)")
        }
        try finish()
    }

    /// What collecting the results of an external developer relies on: a PureRAW DNG
    /// finds the RAW it came from by name and capture time.
    @Test(.enabled(if: !RawSamples.pureRawFiles.isEmpty, "no DNG from DxO PureRAW in assets/PureRAW…"))
    func aPureRawDngFindsItsOriginal() async throws {
        let photos = try await importSamples()
        let originals = try await catalog.dbPool.read { db in
            try Row.fetchAll(
                db,
                sql: "SELECT asset.id, file.name, asset.captureTime FROM asset JOIN file ON file.id = asset.fileId"
            ).map { row in
                ResultMatcher.Original(
                    assetId: row["id"], baseName: ResultMatcher.fold(row["name"]), captureTime: row["captureTime"],
                    directoryKey: "")
            }
        }
        #expect(originals.count == photos.count)
        for url in RawSamples.pureRawFiles {
            let captureTime = try ImageReader(url).metadata().captureTime
            #expect(captureTime != nil, "\(url.lastPathComponent)")
            let match = ResultMatcher.match(
                resultName: ResultMatcher.fold(url.lastPathComponent), captureTime: captureTime, among: originals)
            // `20150427-HREH-45497-DxO_DeepPRIME XD2s.dng` came from `20150427-HREH-45497.CR2`.
            let expected = photos.first { photo in
                ResultMatcher.extends(
                    ResultMatcher.fold(url.lastPathComponent), ResultMatcher.fold(photo.fileName))
            }
            let original = try #require(expected, "\(url.lastPathComponent)")
            #expect(match == .original(original.id), "\(url.lastPathComponent)")
        }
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

extension ImporterTests {
    @Test(.enabled(if: RawSamples.files.contains { $0.pathExtension.lowercased() == "cr2" }, "no Canon CR2 sample"))
    func selectedJPEGPNGAndCR2ImportTogether() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let original = try #require(RawSamples.files.first { $0.pathExtension.lowercased() == "cr2" })
        let names = ["camera.cr2", "photo.jpg", "picture.png"]
        try FileManager.default.copyItem(at: original, to: photos.appending(path: names[0]))
        try makeJPEG(named: names[1], date: "2016:08:14 10:00:00")
        try makePNG(named: names[2])
        try makePNG(named: "other.png")

        let result = try await Importer(catalog: catalog).addSelection(names.map { photos.appending(path: $0) })
        #expect(result.imported == names.count)
        #expect(result.failed == 0)
        let grid = try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        #expect(grid.map(\.fileName).sorted() == names)
        for item in grid {
            #expect(FileManager.default.fileExists(atPath: catalog.previews.thumbnailURL(for: item.uuid).path))
        }
    }
}
