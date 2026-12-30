import CoreGraphics
import FolioRender
import Foundation
import GRDB
import ImageIO
import Synchronization
import Testing
import UniformTypeIdentifiers

@testable import FolioCatalog
@testable import FolioCore
@testable import FolioImport

/// Milestone 5: export, smart previews and XMP sidecars.
extension ImporterTests {
    private func brighter() -> DevelopSettings {
        var settings = DevelopSettings()
        settings.tone.exposure = 1
        return settings
    }

    // MARK: Export

    /// Pictures, DNG files and sidecars say the same when a file cannot be written.
    @Test func everyFileThatCannotBeWrittenIsNamedAlike() {
        let url = URL(filePath: "/Ordner/Bild.dng")
        let text = L10n.text("Bild.dng konnte nicht geschrieben werden.", en: "Bild.dng could not be written.")
        let errors: [any Error] = [
            ExportError.cannotWrite(url), SidecarError.cannotWrite(url), LinearDNG.Failure.cannotWrite(url),
        ]
        #expect(errors.map(\.localizedDescription) == [text, text, text])
    }

    @Test func unsupportedProcessSkipsOnlyThatExportAndKeepsTheEditPending() async throws {
        try await importPhotos(2)
        let first = try await assetId(named: "IMG_0000.jpg")
        let second = try await assetId(named: "IMG_0001.jpg")
        let json = #"{"process_version":99,"future":{"tone":42}}"#
        try await catalog.dbPool.write { db in
            try db.execute(sql: "INSERT INTO edit (assetId, settingsJSON, isNeutral, updatedAt) VALUES (?, ?, 0, ?)",
                           arguments: [first, json, Date.now])
        }
        let result = try await Exporter(catalog: catalog).run(assetIds: [first, second], options: ExportOptions(), to: exportFolder)
        #expect(result.files.map(\.lastPathComponent) == ["IMG_0001.jpg"])
        #expect(result.failed == 1)
        #expect(result.errors.messages.first?.contains("99") == true)
        #expect(try FileManager.default.contentsOfDirectory(atPath: exportFolder.path) == ["IMG_0001.jpg"])
        let previews = try await EditRenderer(catalog: catalog).run()
        #expect(previews.failed == 1 && previews.rendered == 0)
        let pending = try await catalog.dbPool.read { db in try Edit.pending(db, limit: 1) }
        #expect(pending.first?.settingsJSON == json)
    }

    @Test func exportWritesDevelopedFilesWithWhatTheCatalogKnows() async throws {
        try await importPhotos(2)
        let first = try await assetId(named: "IMG_0000.jpg")
        let second = try await assetId(named: "IMG_0001.jpg")
        let settings = brighter()
        try await catalog.dbPool.write { db in
            try Asset.setRating(db, assetIds: [first], rating: 4)
            try Keyword.assign(db, names: ["Island"], to: [first])
            try Edit.save(db, assetId: first, settings: settings)
        }
        var options = ExportOptions()
        options.longEdge = 320

        let result = try await Exporter(catalog: catalog).run(assetIds: [first, second], options: options, to: exportFolder)

        #expect(result.exported == 2)
        #expect(result.failed == 0)
        #expect(result.files.map(\.lastPathComponent) == ["IMG_0000.jpg", "IMG_0001.jpg"])
        let developed = try properties(of: result.files[0])
        #expect(developed[kCGImagePropertyPixelWidth] as? Int == 320)
        let iptc = try #require(developed[kCGImagePropertyIPTCDictionary] as? [CFString: Any])
        #expect(iptc[kCGImagePropertyIPTCKeywords] as? [String] == ["Island"])
        #expect((iptc[kCGImagePropertyIPTCStarRating] as? NSNumber)?.intValue == 4)
        let tiff = try #require(developed[kCGImagePropertyTIFFDictionary] as? [CFString: Any])
        #expect(tiff[kCGImagePropertyTIFFModel] as? String == "Canon EOS-1D X Mark II")
        // One stop more exposure shows in the file.
        #expect(try brightness(of: result.files[0]) > brightness(of: result.files[1]) + 20)
        // The original is as it was.
        #expect(try properties(of: photos.appending(path: "IMG_0000.jpg"))[kCGImagePropertyPixelWidth] as? Int == 640)
    }

    @Test func luminosityMaskReachesExportWithoutChangingTheSource() async throws {
        try await importPhotos(1)
        let id = try await assetId(named: "IMG_0000.jpg")
        let original = photos.appending(path: "IMG_0000.jpg")
        let before = try Data(contentsOf: original)
        var mask = DevelopSettings.LocalAdjustment(kind: .luminosity)
        mask.tones = .midtones
        mask.level = 4
        mask.exposure = -2
        var edited = DevelopSettings()
        edited.masks = [mask]
        let settings = edited
        try await catalog.dbPool.write { db in try Edit.save(db, assetId: id, settings: settings) }
        var options = ExportOptions()
        options.format = .tiff
        let result = try await Exporter(catalog: catalog).run(assetIds: [id], options: options, to: exportFolder)
        let output = try #require(result.files.first)
        #expect(try brightness(of: output) < brightness(of: original) - 25)
        #expect(try Data(contentsOf: original) == before)
    }

    @Test func exportNamesFilesByTemplateAndNeverOverwrites() async throws {
        try await importPhotos(1)
        let id = try await assetId(named: "IMG_0000.jpg")
        var options = ExportOptions()
        options.format = .png
        options.nameTemplate = "{date}_{name}_{seq}"
        let exporter = Exporter(catalog: catalog)

        let first = try await exporter.run(assetIds: [id], options: options, to: exportFolder)
        let second = try await exporter.run(assetIds: [id], options: options, to: exportFolder)

        #expect(first.files.map(\.lastPathComponent) == ["2016-08-14_IMG_0000_0001.png"])
        #expect(second.files.map(\.lastPathComponent) == ["2016-08-14_IMG_0000_0001-2.png"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: exportFolder.path).count == 2)
    }

    /// A ramp with far more levels than 8 bits can hold. A watermark draws the picture
    /// into a bitmap of its own, which must not cost the depth either.
    @Test(arguments: ["", "© H"])
    func aPNGKeepsSixteenBitsPerChannelOnRequest(watermark: String) async throws {
        try makeRamp(named: "ramp.tif", width: 600, height: 400)
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let id = try await assetId(named: "ramp.tif")
        try await catalog.dbPool.write { db in try Keyword.assign(db, names: ["Island"], to: [id]) }
        var options = ExportOptions()
        options.format = .png
        options.watermark = watermark
        let exporter = Exporter(catalog: catalog)

        let shallow = try #require(
            try await exporter.run(assetIds: [id], options: options, to: exportFolder).files.first)
        options.pngDepth = .sixteen
        let deep = try #require(
            try await exporter.run(assetIds: [id], options: options, to: exportFolder).files.first)

        #expect(try properties(of: shallow)[kCGImagePropertyDepth] as? Int == 8)
        #expect(Set(try redSamples(of: shallow)).count <= 256)
        let found = try properties(of: deep)
        #expect(found[kCGImagePropertyDepth] as? Int == 16)
        #expect(found[kCGImagePropertyPixelWidth] as? Int == 600)
        #expect(found[kCGImagePropertyPixelHeight] as? Int == 400)
        #expect(found[kCGImagePropertyProfileName] as? String == "sRGB IEC61966-2.1")
        // Not 65,536: the pipeline works in half floats. Nothing more is lost on the way
        // into the file, so the picture is the one a TIFF holds.
        options.format = .tiff
        let tiff = try #require(
            try await exporter.run(assetIds: [id], options: options, to: exportFolder).files.first)
        let samples = try redSamples(of: deep)
        #expect(Set(samples).count > 4000)
        #expect(try redSamples(of: tiff) == samples)
        // The keywords are in the file whatever the depth.
        let source = try #require(CGImageSourceCreateWithURL(deep as CFURL, nil))
        let xmp = try #require(CGImageSourceCopyMetadataAtIndex(source, 0, nil))
        #expect(CGImageMetadataCopyTagWithPath(xmp, nil, "dc:subject" as CFString) != nil)
    }

    /// A 16-bit TIFF whose grey rises evenly from the first pixel to the last.
    private func makeRamp(named name: String, width: Int, height: Int) throws {
        let count = width * height
        let samples = (0..<count).flatMap { index -> [UInt16] in
            let grey = UInt16(index * 65_535 / (count - 1))
            return [grey, grey, grey, .max]
        }
        let provider = try #require(CGDataProvider(data: samples.withUnsafeBytes { Data($0) } as CFData))
        let image = try #require(
            CGImage(
                width: width, height: height, bitsPerComponent: 16, bitsPerPixel: 64, bytesPerRow: width * 8,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGBitmapInfo(
                    rawValue: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let destination = try #require(
            CGImageDestinationCreateWithURL(
                photos.appending(path: name) as CFURL, UTType.tiff.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
    }

    /// The red channel of a file, 16 bits per pixel.
    private func redSamples(of url: URL) throws -> [UInt16] {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let space = try #require(image.colorSpace)
        var samples = [UInt16](repeating: 0, count: image.width * image.height * 4)
        try samples.withUnsafeMutableBytes { raw in
            let context = try #require(
                CGContext(
                    data: raw.baseAddress, width: image.width, height: image.height, bitsPerComponent: 16,
                    bytesPerRow: image.width * 8, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return stride(from: 0, to: samples.count, by: 4).map { samples[$0] }
    }

    /// `freeURL` finds a free name, but another program can take it before the export
    /// is done. That file stays, and nothing of the export is left beside it.
    @Test(arguments: ExportOptions.Format.allCases)
    func anExportWhoseNameIsTakenMeanwhileLeavesNothingBehind(format: ExportOptions.Format) async throws {
        try await importPhotos(1)
        let id = try await assetId(named: "IMG_0000.jpg")
        let file = try #require(try await catalog.dbPool.read { db in try AssetFile.fetch(db, assetIds: [id]) }.first)
        let original = photos.appending(path: "IMG_0000.jpg")
        try FileManager.default.createDirectory(at: exportFolder, withIntermediateDirectories: true)
        let taken = exportFolder.appending(path: "IMG_0000.\(format.fileExtension)")
        try Data("other".utf8).write(to: taken)
        var chosen = ExportOptions()
        chosen.format = format
        let options = chosen

        await #expect(throws: CocoaError.self) {
            try await PictureWork.run {
                try Exporter.export(
                    file, keywords: FileKeywords(), from: original, isStandIn: false, options: options, to: taken)
            }
        }

        #expect(try FileManager.default.contentsOfDirectory(atPath: exportFolder.path) == [taken.lastPathComponent])
        #expect(try Data(contentsOf: taken) == Data("other".utf8))
    }

    /// macOS's encoder can report success for a HEIC nobody can open, see
    /// `HEICFile`. Such a file must not leave Folio.
    @Test func aHEICThatCannotBeDecodedIsExportedAgain() async throws {
        try await importPhotos(1)
        let id = try await assetId(named: "IMG_0000.jpg")
        try await catalog.dbPool.write { db in try Asset.setRating(db, assetIds: [id], rating: 4) }
        let file = try #require(try await catalog.dbPool.read { db in try AssetFile.fetch(db, assetIds: [id]) }.first)
        let original = photos.appending(path: "IMG_0000.jpg")
        try FileManager.default.createDirectory(at: exportFolder, withIntermediateDirectories: true)
        let exported = exportFolder.appending(path: "IMG_0000.heic")
        var chosen = ExportOptions()
        chosen.format = .heic
        let options = chosen

        let attempts = try await PictureWork.run {
            var attempts = 0
            try Exporter.export(
                file, keywords: FileKeywords(), from: original, isStandIn: false, options: options, to: exported
            ) { written in
                attempts += 1
                if attempts == 1 { try? clearPictureData(of: written) }
            }
            return attempts
        }

        #expect(attempts == 2)
        #expect(abs(try brightness(of: exported) - brightness(of: original)) < 3)
        // The second file says the same about itself as the first would have.
        let tiff = try #require(try properties(of: exported)[kCGImagePropertyTIFFDictionary] as? [CFString: Any])
        #expect(tiff[kCGImagePropertyTIFFModel] as? String == "Canon EOS-1D X Mark II")
        let source = try #require(CGImageSourceCreateWithURL(exported as CFURL, nil))
        #expect(CGImageSourceCopyMetadataAtIndex(source, 0, nil).flatMap(ImageReader.rating(in:)) == 4)
        #expect(try FileManager.default.contentsOfDirectory(atPath: exportFolder.path) == ["IMG_0000.heic"])
    }

    @Test func aHEICThatNeverCanBeDecodedIsNamedAndNotExported() async throws {
        try await importPhotos(1)
        let id = try await assetId(named: "IMG_0000.jpg")
        let file = try #require(try await catalog.dbPool.read { db in try AssetFile.fetch(db, assetIds: [id]) }.first)
        let original = photos.appending(path: "IMG_0000.jpg")
        try FileManager.default.createDirectory(at: exportFolder, withIntermediateDirectories: true)
        let exported = exportFolder.appending(path: "IMG_0000.heic")
        var chosen = ExportOptions()
        chosen.format = .heic
        let options = chosen

        await #expect(throws: ExportError.self) {
            try await PictureWork.run {
                try Exporter.export(
                    file, keywords: FileKeywords(), from: original, isStandIn: false, options: options, to: exported
                ) { try? clearPictureData(of: $0) }
            }
        }

        #expect(try FileManager.default.contentsOfDirectory(atPath: exportFolder.path).isEmpty)
    }

    @Test func aNameTemplateCannotLeadOutOfTheFolder() {
        let file = AssetFile(
            assetId: 1, uuid: "u", volumeUUID: "v", folderPath: "", fileName: "a.jpg", captureTime: nil, rating: 3,
            flag: .unflagged, settingsJSON: nil)
        #expect(Exporter.fileName(for: file, template: "../{name}/{rating}", sequence: 1) == "-a-3")
        #expect(Exporter.fileName(for: file, template: "  ", sequence: 1) == "a")
    }

    private func importGeotaggedPhoto() async throws -> Int64 {
        try makeJPEG(named: "ort.jpg", date: "2016:08:14 10:00:00")
        // Give the file a place.
        let url = photos.appending(path: "ort.jpg")
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var tagged = try properties(of: url)
        tagged[kCGImagePropertyGPSDictionary] = [
            kCGImagePropertyGPSLatitude: 64.1, kCGImagePropertyGPSLatitudeRef: "N",
            kCGImagePropertyGPSLongitude: 21.9, kCGImagePropertyGPSLongitudeRef: "W",
        ]
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, tagged as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let id = try await assetId(named: "ort.jpg")
        return id
    }

    @Test("EXP-20 · Private exports omit identifying metadata")
    func privateSharingOverridesIdentifyingOptionsInEveryFormat() async throws {
        let id = try await importGeotaggedPhoto()
        try await catalog.dbPool.write { db in
            try Asset.setTitle(db, assetIds: [id], title: "SecretTitle")
            try Asset.setCaption(db, assetIds: [id], caption: "SecretCaption")
            try Asset.setRating(db, assetIds: [id], rating: 5)
            try Keyword.assign(db, names: ["SecretPlace"], to: [id])
            let face = NamedFace(name: "SecretPerson", rect: CGRect(x: 0.2, y: 0.2, width: 0.1, height: 0.2))
            try People.adopt(db, assetId: id, faces: [face])
        }
        let exporter = Exporter(catalog: catalog)
        for format in ExportOptions.Format.allCases {
            var options = ExportOptions()
            options.format = format
            options.longEdge = 320
            options.nameTemplate = "{name}-{date}-{rating}"
            options.watermark = "SecretOwner"
            let normal = try await exporter.run(assetIds: [id], options: options, to: exportFolder)
            let original = try #require(normal.files.first)
            #expect(original.lastPathComponent.hasPrefix("ort-"))
            let source = try #require(CGImageSourceCreateWithURL(original as CFURL, nil))
            let xmp = try #require(CGImageSourceCopyMetadataAtIndex(source, 0, nil))
            #expect(XMPPeople.regions(in: xmp)?.list.first?.name == "SecretPerson", "\(format)")

            options.sharesPrivately = true
            let result = try await exporter.run(assetIds: [id], options: options, to: exportFolder)
            let url = try #require(result.files.first)
            #expect(url.lastPathComponent == "0001.\(format.fileExtension)")
            let info = try properties(of: url)
            #expect(info[kCGImagePropertyPixelWidth] as? Int == 320, "\(format)")
            #expect(info[kCGImagePropertyGPSDictionary] == nil)
            #expect(info[kCGImagePropertyIPTCDictionary] == nil)
            let exif = info[kCGImagePropertyExifDictionary] as? [CFString: Any]
            #expect(exif?[kCGImagePropertyExifDateTimeOriginal] == nil)
            // Include embedded previews and XMP packets beyond ImageIO's top-level properties.
            let bytes = try Data(contentsOf: url)
            for marker in ["Secret", "ort.jpg", "2016:08:14", "Canon EOS", "xmp:Rating", "mwg-rs:Regions"] {
                #expect(bytes.range(of: Data(marker.utf8)) == nil, "\(format) \(marker)")
            }
        }
    }

    @Test func exportLeavesOutThePlaceOrAllMetadataOnRequest() async throws {
        let id = try await importGeotaggedPhoto()
        let exporter = Exporter(catalog: catalog)

        var options = ExportOptions()
        let withPlace = try await exporter.run(assetIds: [id], options: options, to: exportFolder)
        options.includesLocation = false
        let withoutPlace = try await exporter.run(assetIds: [id], options: options, to: exportFolder)
        options.includesMetadata = false
        let bare = try await exporter.run(assetIds: [id], options: options, to: exportFolder)

        #expect(try properties(of: withPlace.files[0])[kCGImagePropertyGPSDictionary] != nil)
        let stripped = try properties(of: withoutPlace.files[0])
        #expect(stripped[kCGImagePropertyGPSDictionary] == nil)
        #expect((stripped[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFModel] != nil)
        let nothing = try properties(of: bare.files[0])
        #expect(nothing[kCGImagePropertyGPSDictionary] == nil)
        #expect((nothing[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFModel] == nil)
    }

    // MARK: Smart previews

    @Test("VOR-4 · Offline export uses a smart preview")
    func aSmartPreviewStandsInForAnOriginalThatIsAway() async throws {
        try await importPhotos(1)
        let id = try await assetId(named: "IMG_0000.jpg")
        let uuid = try #require(try await catalog.dbPool.read { db in try String.fetchOne(db, sql: "SELECT uuid FROM asset") })

        let made = try await SmartPreviewGenerator(catalog: catalog).run(assetIds: [id])
        let again = try await SmartPreviewGenerator(catalog: catalog).run(assetIds: [id])

        #expect(made.created == 1)
        #expect(again.created == 0)
        #expect(again.existing == 1)
        #expect(catalog.previews.hasSmart(for: uuid))
        #expect(catalog.previews.smartUsage().fileCount == 1)

        // The volume goes away. Developing and exporting still work.
        let neutral = try brightness(of: catalog.previews.thumbnailURL(for: uuid))
        let settings = brighter()
        try await catalog.dbPool.write { db in try Edit.save(db, assetId: id, settings: settings) }
        let rendered = try await EditRenderer(catalog: catalog, volumeRoot: { _ in nil }).run()
        #expect(rendered.rendered == 1)
        #expect(rendered.offline == 0)
        #expect(try brightness(of: catalog.previews.thumbnailURL(for: uuid)) > neutral + 20)

        let exported = try await Exporter(catalog: catalog, volumeRoot: { _ in nil })
            .run(assetIds: [id], options: ExportOptions(), to: exportFolder)
        #expect(exported.exported == 1)
        #expect(exported.fromSmartPreview == 1)

        // Without a smart preview there is nothing to export from.
        catalog.previews.clearSmart()
        let nothing = try await Exporter(catalog: catalog, volumeRoot: { _ in nil })
            .run(assetIds: [id], options: ExportOptions(), to: exportFolder)
        #expect(nothing.exported == 0)
        #expect(nothing.offline == 1)
        let unreachable = try await SmartPreviewGenerator(catalog: catalog, volumeRoot: { _ in nil }).run(assetIds: [id])
        #expect(unreachable.offline == 1)
    }

    @Test func smartPreviewsCountEveryPhotoAndNameFailuresInTheirOrder() async throws {
        try await importPhotos(8)
        var ids: [Int64] = []
        for index in 0..<8 { ids.append(try await assetId(named: "IMG_000\(index).jpg")) }
        let broken = [1, 4, 6]
        for index in broken {
            try Data("not a picture".utf8).write(to: photos.appending(path: "IMG_000\(index).jpg"))
        }
        let reports = Mutex<[SmartPreviewResult]>([])

        let result = try await SmartPreviewGenerator(catalog: catalog).run(assetIds: ids) { progress in
            reports.withLock { $0.append(progress) }
        }

        #expect(result.created == 5)
        #expect(result.failed == 3)
        #expect(result.failures.count == 3)
        for (message, index) in zip(result.failures, broken) {
            #expect(message.contains("IMG_000\(index).jpg"), "\(message)")
        }
        // One report for each photo and one at the end.
        #expect(reports.withLock { $0.map { $0.created + $0.failed } } == [1, 2, 3, 4, 5, 6, 7, 8, 8])
    }

    @Test func cancellingSmartPreviewsLeavesTheRestOut() async throws {
        try await importPhotos(12)
        let ids = try await catalog.dbPool.read { db in try Int64.fetchAll(db, sql: "SELECT id FROM asset") }
        let generator = SmartPreviewGenerator(catalog: catalog)

        let run = Task {
            try await generator.run(assetIds: ids) { _ in withUnsafeCurrentTask { $0?.cancel() } }
        }

        await #expect(throws: CancellationError.self) { try await run.value }
        // Those under way are finished, and nothing half done is left.
        let made = catalog.previews.smartUsage().fileCount
        #expect(made >= 1 && made <= PictureWork.backgroundLimit)
    }

    @Test func aSmartPreviewThatCannotTakeItsPlaceLeavesNothingBehind() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        let original = photos.appending(path: "a.jpg")
        let folder = root.appending(path: "Smart", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appending(path: "a.heic")
        try Data("old".utf8).write(to: destination)
        // A locked file cannot be replaced.
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: destination.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: destination.path) }

        await #expect(throws: (any Error).self) {
            try await PictureWork.run { try SmartPreviewGenerator.write(original, to: destination) }
        }

        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["a.heic"])
        #expect(try Data(contentsOf: destination) == Data("old".utf8))
    }

    // MARK: Sidecars

    @Test func aRatingWriteAndReimportKeepUnrecognizedSidecarSettings() async throws {
        try await importPhotos(2)
        let texts = [
            #"{"process_version":1, "masks":[{"kind":"brush","effect":{"future":[null,42]}}]}"#,
            #"{"process_version":42,"future":{"tone":0.1234567890123456789}}"#,
        ]
        let ids = [try await assetId(named: "IMG_0000.jpg"), try await assetId(named: "IMG_0001.jpg")]
        let files = try await catalog.dbPool.read { db in try AssetFile.fetch(db, assetIds: ids) }
        try #require(files.count == texts.count)
        // Simulate a newer editor writing an XMP after this catalog's import.
        for (var file, text) in zip(files, texts) {
            file.settingsJSON = text
            #expect(!file.keepsFrame)
            let url = Sidecar.writeURL(for: photos.appending(path: file.fileName))
            try Sidecar.write(SidecarContent(file: file, keywords: FileKeywords()), to: url)
        }
        try await catalog.dbPool.write { db in
            try SidecarQueue.setEnabled(db, true)
            try Asset.setRating(db, assetIds: ids, rating: 4)
            let face = NamedFace(name: "Anna", rect: CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2))
            try People.adopt(db, assetId: ids[0], faces: [face])
        }
        let result = try await SidecarWriter(catalog: catalog).run()
        #expect(result.written == 2)
        let other = try Catalog(url: root.appending(path: "Other.folio"))
        _ = try await Importer(catalog: other).addFolder(photos)
        for (file, text) in zip(files, texts) {
            let content = Sidecar.content(for: photos.appending(path: file.fileName))
            #expect(content.developJSON == text)
            #expect(content.regions == nil)
            #expect(content.rating == 4)
            let id = try await assetId(named: file.fileName, in: other)
            let saved = try await other.dbPool.read { db in try Edit.settings(db, assetId: id) }
            #expect(saved?.json == text)
            await #expect(throws: DevelopSettings.CompatibilityError.self) {
                try await other.dbPool.write { db in _ = try Edit.reset(db, assetIds: [id]) }
            }
        }
    }

    @Test func sidecarsAreWrittenOnlyOnceTheyAreSwitchedOn() async throws {
        try await importPhotos(2)
        let id = try await assetId(named: "IMG_0000.jpg")
        let settings = brighter()
        try await catalog.dbPool.write { db in
            try Asset.setRating(db, assetIds: [id], rating: 4)
            try Asset.setFlag(db, assetIds: [id], flag: .picked)
            try Keyword.assign(db, names: ["Island", "Gletscher"], to: [id])
            try Edit.save(db, assetId: id, settings: settings)
        }
        let writer = SidecarWriter(catalog: catalog)
        let sidecar = photos.appending(path: "IMG_0000.jpg.xmp")

        let off = try await writer.run()
        #expect(off.written == 0)
        #expect(!FileManager.default.fileExists(atPath: sidecar.path))

        try await catalog.dbPool.write { db in try SidecarQueue.setEnabled(db, true) }
        let on = try await writer.run()

        // Only the photo that has something to say gets a sidecar.
        #expect(on.written == 1)
        #expect(!FileManager.default.fileExists(atPath: photos.appending(path: "IMG_0001.jpg.xmp").path))
        let content = Sidecar.content(for: photos.appending(path: "IMG_0000.jpg"))
        #expect(content.rating == 4)
        #expect(content.flag == 1)
        #expect(Set(content.keywords) == ["Island", "Gletscher"])
        #expect(content.developJSON.flatMap { DevelopSettings(json: $0) } == settings)
        #expect(try await catalog.dbPool.read { db in try SidecarQueue.pendingCount(db) } == 0)

        // A later change puts the photo back on the list.
        try await catalog.dbPool.write { db in try Asset.setRating(db, assetIds: [id], rating: 2) }
        #expect(try await catalog.dbPool.read { db in try SidecarQueue.pendingCount(db) } == 1)
        let changed = try await writer.run()
        #expect(changed.written == 1)
        #expect(Sidecar.content(for: photos.appending(path: "IMG_0000.jpg")).rating == 2)
    }

    @Test func aSidecarKeepsWhatAnotherProgramWroteAndABrokenOneIsLeftAlone() async throws {
        try await importPhotos(2)
        let foreign = photos.appending(path: "IMG_0000.jpg.xmp")
        let metadata = CGImageMetadataCreateMutable()
        #expect(CGImageMetadataSetValueWithPath(metadata, nil, "xmp:CreatorTool" as CFString, "Fremdprogramm" as CFString))
        try (try #require(CGImageMetadataCreateXMPData(metadata, nil) as Data?)).write(to: foreign)
        let broken = photos.appending(path: "IMG_0001.jpg.xmp")
        let garbage = Data("kein XMP".utf8)
        try garbage.write(to: broken)
        let ids = [try await assetId(named: "IMG_0000.jpg"), try await assetId(named: "IMG_0001.jpg")]
        try await catalog.dbPool.write { db in
            try SidecarQueue.setEnabled(db, true)
            try Asset.setRating(db, assetIds: ids, rating: 5)
        }

        let result = try await SidecarWriter(catalog: catalog).run()

        #expect(result.written == 1)
        #expect(result.failed == 1)
        let written = try #require(CGImageMetadataCreateFromXMPData(try Data(contentsOf: foreign) as CFData))
        #expect(CGImageMetadataCopyStringValueWithPath(written, nil, "xmp:CreatorTool" as CFString) as String? == "Fremdprogramm")
        #expect(CGImageMetadataCopyStringValueWithPath(written, nil, "xmp:Rating" as CFString) as String? == "5")
        #expect(try Data(contentsOf: broken) == garbage)
    }

    @Test func anotherCatalogReadsRatingFlagAndSettingsBackFromTheSidecar() async throws {
        try await importPhotos(1)
        let id = try await assetId(named: "IMG_0000.jpg")
        var mask = DevelopSettings.LocalAdjustment(kind: .luminosity)
        mask.tones = .darks
        mask.level = 3
        mask.invert = true
        mask.warmth = 35
        mask.selection.source = .blue
        var gradient = DevelopSettings.LocalAdjustment(kind: .linear)
        gradient.selection.gradient = .smooth
        gradient.selection.other = mask.id
        gradient.effect.opacity = 55
        gradient.effect.blend = .multiply
        var edited = brighter()
        edited.monochrome.mode = .monochrome
        edited.monochrome.use(.orange)
        edited.monochrome.highlightTint = 30
        edited.masks = [mask, gradient]
        let settings = edited
        try await catalog.dbPool.write { db in
            try SidecarQueue.setEnabled(db, true)
            try Asset.setRating(db, assetIds: [id], rating: 3)
            try Asset.setFlag(db, assetIds: [id], flag: .rejected)
            try Keyword.assign(db, paths: [["Himmel", "Nordlicht"]], to: [id])
            try Edit.save(db, assetId: id, settings: settings)
        }
        _ = try await SidecarWriter(catalog: catalog).run()
        // The plain list names the parent too, for programs that know no tree.
        let written = Sidecar.content(for: photos.appending(path: "IMG_0000.jpg"))
        #expect(written.keywords.sorted() == ["Himmel", "Nordlicht"])
        #expect(written.hierarchicalKeywords == ["Himmel|Nordlicht"])

        let other = try Catalog(url: root.appending(path: "Zweiter.folio", directoryHint: .isDirectory))
        _ = try await Importer(catalog: other).addFolder(photos)

        let otherId = try await assetId(named: "IMG_0000.jpg", in: other)
        let (asset, keywords, edit) = try await other.dbPool.read { db in
            (try Asset.fetchOne(db, key: otherId), try Keyword.names(db, assetId: otherId), try Edit.settings(db, assetId: otherId))
        }
        #expect(asset?.rating == 3)
        #expect(asset?.flag == PhotoFlag.rejected.rawValue)
        #expect(keywords == ["Nordlicht"])
        #expect(edit == settings)
        let tree = KeywordTree(try await other.dbPool.read(KeywordSummary.fetchSummaries))
        let northernLights = try #require(tree.summaries.first { $0.name == "Nordlicht" })
        #expect(tree.path(of: northernLights.id) == ["Himmel", "Nordlicht"])

        // What was set in Folio wins over the file when it is read again.
        try await other.dbPool.write { db in try Asset.setRating(db, assetIds: [otherId], rating: 5) }
        try makeJPEG(named: "IMG_0000.jpg", date: "2016:08:14 10:00:00", width: 800)
        _ = try await Importer(catalog: other).addFolder(photos)
        let rating = try await other.dbPool.read { db in try Asset.fetchOne(db, key: otherId)?.rating }
        #expect(rating == 5)
    }
}
