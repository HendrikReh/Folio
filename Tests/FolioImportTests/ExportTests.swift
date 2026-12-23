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
    private func importPhotos(_ count: Int) async throws {
        for index in 0..<count {
            try makeJPEG(named: String(format: "IMG_%04d.jpg", index), date: "2016:08:14 10:00:0\(index)")
        }
        _ = try await Importer(catalog: catalog).addFolder(photos)
    }

    private func assetId(named name: String, in catalog: Catalog? = nil) async throws -> Int64 {
        let catalog = catalog ?? self.catalog
        return try #require(
            try await catalog.dbPool.read { db in
                try Int64.fetchOne(
                    db, sql: "SELECT asset.id FROM asset JOIN file ON file.id = asset.fileId WHERE file.name = ?",
                    arguments: [name])
            })
    }

    private func properties(of url: URL) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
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

    private var exportFolder: URL { root.appending(path: "Export", directoryHint: .isDirectory) }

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

    @Test func aNameTemplateCannotLeadOutOfTheFolder() {
        let file = AssetFile(
            assetId: 1, uuid: "u", volumeUUID: "v", folderPath: "", fileName: "a.jpg", captureTime: nil, rating: 3,
            flag: .unflagged, settingsJSON: nil)
        #expect(Exporter.fileName(for: file, template: "../{name}/{rating}", sequence: 1) == "-a-3")
        #expect(Exporter.fileName(for: file, template: "  ", sequence: 1) == "a")
    }

    @Test func exportLeavesOutThePlaceOrAllMetadataOnRequest() async throws {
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

    @Test func aSmartPreviewStandsInForAnOriginalThatIsAway() async throws {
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
