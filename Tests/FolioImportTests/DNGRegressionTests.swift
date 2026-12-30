import CoreGraphics
import FolioCore
import Foundation
import GRDB
import ImageIO
import Testing

@testable import FolioCatalog
@testable import FolioImport
@testable import FolioRender

/// Synthetic files from the DNG review. Keep the originals compressed and only
/// change copies in the test catalog's temporary directory.
extension ImporterTests {
    private func fixture(_ name: String, as fileName: String? = nil) throws -> URL {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Fixtures/DNG")
        let data = try NSData(contentsOf: folder.appending(path: name + ".zlib"), options: []).decompressed(using: .zlib)
        let url = photos.appending(path: fileName ?? name)
        try (data as Data).write(to: url)
        return url
    }

    private func exportDNG(metadata: Bool = true, privately: Bool = false) async throws -> ExportResult {
        let ids = try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db).map(\.id) }
        var options = ExportOptions()
        options.format = .dng
        options.nameTemplate = "{seq}"
        options.includesMetadata = metadata
        options.sharesPrivately = privately
        return try await Exporter(catalog: catalog).run(assetIds: ids, options: options, to: root.appending(path: "output"))
    }

    @Test func dngRejectsInvalidRatingsWithoutLosingTheBatch() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        for (index, rating) in ["NaN", "inf", "1e90", "3.5", "4.0"].enumerated() {
            let url = try fixture("patchesdng.dng", as: "case\(index).dng")
            let packet = String(decoding: sidecar([]), as: UTF8.self)
                .replacingOccurrences(of: "Rating=\"3\"", with: "Rating=\"\(rating)\"")
            try Data(packet.utf8).write(to: url.deletingPathExtension().appendingPathExtension("xmp"))
        }
        let embedded = try fixture("far.dng", as: "embedded.dng")
        var data = try Data(contentsOf: embedded)
        let tag = try #require(data.range(of: Data("  <xmp:Rating>3</xmp:Rating>".utf8)))
        data.replaceSubrange(tag, with: Data("<xmp:Rating>NaN</xmp:Rating>".utf8))
        try data.write(to: embedded)
        let result = try await Importer(catalog: catalog).addFolder(photos)
        #expect(result.imported == 6)
        let ratings = try await catalog.dbPool.read { db in
            try Int.fetchAll(db, sql: "SELECT rating FROM asset ORDER BY rating")
        }
        #expect(ratings == [0, 0, 0, 0, 0, 4])
    }

    @Test func dngSkipsUnsupportedEightBitLinearRawInStripsAndTiles() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let odd = try fixture("u8.dng", as: "odd.tif")
        #expect(throws: DNGInput.Failure.self) { try DNGInput.read(odd) }
        let lossy = try fixture("u8lossy.dng")
        #expect(try DNGInput.read(lossy)?.linear == true)
        try FileManager.default.removeItem(at: lossy)
        for layout in ["strip", "tile"] {
            let url = try fixture("ramp512-\(layout).dng")
            let supported = await PictureWork.run { RenderSource(url: url) != nil }
            #expect(!supported)
            _ = try fixture("ramp16-512-\(layout).dng")
        }
        let result = try await Importer(catalog: catalog).addFolder(photos)
        #expect(result.failed == 3)
        #expect(result.imported == 2)
        let grid = try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        #expect(grid.allSatisfy { $0.fileName.hasPrefix("ramp16-") })
        for item in grid {
            let url = photos.appending(path: item.fileName)
            let image = try #require(await PictureWork.run {
                PreviewRenderer.developed(url, settings: DevelopSettings(), maxPixelSize: nil)
            })
            for (index, value) in [0, 46, 128, 255].enumerated() {
                let rgb = try pixel(image.image, x: index * 128 + 64, y: 100)
                #expect(abs(Int(rgb[0]) - value) <= 2)
            }
        }
    }

    @Test func dngFloatingPointChecksThePrimaryBeforeImportAndRendering() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        // All have intact previews. The c charts are scene-referred, the s charts display-referred.
        let unsupported = [
            ("c-float16-zip", "dng"), ("c-float16-zip-p1", "tif"), ("s-float16-zip", "dng"),
            ("c-float24-zip-p3", "TIFF"), ("c-float32-zip-p3", "dng"),
            ("s-float24-plain", "dng"), ("s-float32-plain", "dng"),
        ]
        for (name, suffix) in unsupported {
            let url = try fixture(name + ".dng", as: name + "." + suffix)
            #expect(throws: DNGInput.Failure.self) { try ImageReader(url) }
            let refused = await PictureWork.run {
                RenderSource(url: url) == nil && PreviewRenderer.render(url, level: .thumbnail) == nil
            }
            #expect(refused, "\(name)")
        }

        let controls = ["c-float16-plain.dng", "c-float16-zip-p3.dng"]
        for name in controls { _ = try fixture(name) }
        let result = try await Importer(catalog: catalog).addFolder(photos)
        #expect(result.failed == unsupported.count)
        #expect(result.imported == controls.count)
        for (name, suffix) in unsupported {
            #expect(result.failures.contains { $0.contains(name + "." + suffix) })
        }
        let grid = try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        #expect(grid.map(\.fileName).sorted() == controls)
        for name in controls {
            let url = photos.appending(path: name)
            let rendered = try #require(await PictureWork.run {
                PreviewRenderer.developed(url, settings: DevelopSettings(), maxPixelSize: nil)
            })
            #expect(rendered.image.width == 512 && rendered.image.height == 512)
            for (x, grey) in [(128, 67), (256, 136), (384, 204)] {
                let rgb = try pixel(rendered.image, x: x, y: 11)
                #expect(rgb.allSatisfy { abs(Int($0) - grey) <= 2 }, "\(name), \(x): \(rgb)")
            }
        }
        let exported = try await exportDNG()
        #expect(exported.files.count == controls.count)
        #expect(exported.failures.isEmpty)
    }

    @Test func dngFloatingPointCannotExportUnsupportedOriginalsInAnExistingCatalog() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let replacements = [
            "c-float16-zip.dng", "c-float16-zip-p1.dng", "c-float24-zip-p3.dng", "c-float32-zip-p3.dng",
        ]
        for name in replacements { _ = try fixture("c-float16-plain.dng", as: name) }
        let imported = try await Importer(catalog: catalog).addFolder(photos)
        #expect(imported.imported == replacements.count)
        for name in replacements { _ = try fixture(name) }
        let result = try await exportDNG(metadata: false)
        #expect(result.failed == replacements.count)
        #expect(result.files.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.appending(path: "output").path).isEmpty)
    }

    @Test func dngCannotExportWhitePixelsWhenAnOriginalIsReplaced() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let input = try fixture("ramp16-512-tile.dng")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        _ = try fixture("ramp512-tile.dng", as: input.lastPathComponent)
        let result = try await exportDNG()
        #expect(result.failed == 1)
        #expect(result.files.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.appending(path: "output").path).isEmpty)
    }

    @Test func dngWithMetadataOffDoesNotDiscloseTheFilename() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let name = "private-session-name.dng"
        _ = try fixture("far.dng", as: name)
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let result = try await exportDNG(metadata: false)
        let output = try #require(result.files.first, "\(result.failures)")
        let data = try Data(contentsOf: output)
        let reader = try #require(TIFFReader(data))
        let main = try #require(reader.directory(at: reader.firstDirectoryOffset))
        for tag: UInt16 in [50827, 34665, 34853, 700, 33723] { #expect(main[tag] == nil) }
        #expect(data.range(of: Data(name.utf8)) == nil)
        #expect(await PictureWork.run { RenderSource(url: output)?.isRendered == true })
    }

    @Test func dngWhiteBalanceSavedOnAnOlderExportIsAppliedOnce() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try fixture("small-panorama.dng")
        let imported = try await Importer(catalog: catalog).addFolder(photos)
        try #require(imported.imported == 1)
        let start = try #require(await PictureWork.run { RenderSource(url: url)?.asShot })
        #expect(abs(start.temperature - 6500) < 100)
        let edit = DevelopSettings.WhiteBalance(
            temperature: 5000, tint: 35, asShotTemperature: start.temperature, asShotTint: start.tint)
        let id = try await catalog.dbPool.write { db in
            let id = try #require(GridPhoto.fetchGrid(db).first).id
            var settings = DevelopSettings()
            settings.whiteBalance = edit
            try Edit.save(db, assetId: id, settings: settings)
            return id
        }
        let saved = try await catalog.dbPool.read { db in try Edit.settings(db, assetId: id) }
        let settings = try #require(saved)
        #expect(settings.whiteBalance == edit)

        let direct = try #require(await PictureWork.run {
            RenderSource(url: url).flatMap { RenderEngine.shared.develop($0, settings: settings) }
        })
        let expected = try pixel(direct.image, x: 160, y: 29)
        // The original panorama is neutral. Cooling and adding magenta must
        // move the blue channel above both red and green.
        #expect(Int(expected[2]) - Int(expected[0]) > 15)
        #expect(Int(expected[2]) - Int(expected[1]) > 15)

        let exported = try await exportDNG()
        let file = try #require(exported.files.first, "\(exported.failures)")
        let reopened = try #require(await PictureWork.run { PreviewRenderer.fullSize(file) })
        let actual = try pixel(reopened.image, x: 160, y: 29)
        for channel in 0..<3 {
            #expect(abs(Int(actual[channel]) - Int(expected[channel])) <= 2)
        }
    }

    @Test(arguments: ["dng", "tif", "TIFF"])
    func dngOlderPanoramaKeepsItsPrimaryOnImportAndReexport(suffix: String) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try fixture("small-panorama.dng", as: "legacy.\(suffix)")
        let original = try Data(contentsOf: url)
        try #require(original.count < 102_400)
        let result = try await Importer(catalog: catalog).addFolder(photos)
        try #require(result.imported == 1)
        let size = try await catalog.dbPool.read { db in
            try String.fetchOne(db, sql: "SELECT width || 'x' || height FROM asset")
        }
        #expect(size == "320x58")
        let exported = try await exportDNG()
        let output = try #require(exported.files.first)
        for file in [url, output] {
            let frame = try #require(await PictureWork.run { PreviewRenderer.fullSize(file) })
            #expect(frame.image.width == 320 && frame.image.height == 58)
            let rgb = try pixel(frame.image, x: 0, y: 0)
            #expect(rgb.allSatisfy { abs(Int($0) - 188) <= 3 })
        }
        #expect(try Data(contentsOf: url) == original)
    }

    @Test(arguments: [102_399, 102_400])
    func dngSameSizeThumbnailCannotReplaceThePrimary(length: Int) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try fixture("small-chart.dng")
        var data = try Data(contentsOf: url)
        try #require(data.count == 102_399)
        if length == 102_400 { data.append(0) }
        try data.write(to: url)
        // Both pictures are 32 × 22. Only IFD0 is solid red.
        try await PictureWork.run {
            let file = try ImageReader(url)
            let image = try #require(CGImageSourceCreateImageAtIndex(file.source, 0, nil))
            #expect(image.bitsPerComponent == 16)
        }
        let frame = try #require(await PictureWork.run { PreviewRenderer.fullSize(url) })
        let rgb = try pixel(frame.image, x: 0, y: 0)
        #expect(abs(Int(rgb[0]) - 122) <= 3 && abs(Int(rgb[1]) - 118) <= 3 && abs(Int(rgb[2]) - 131) <= 3)
        #expect(try Data(contentsOf: url) == data)
    }

    @Test(arguments: [false, true])
    func dngRebuildingThumbnailsRepairsAnOlderCatalog(edited: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try fixture("small-panorama.dng")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let photo = try await catalog.dbPool.write { db in
            let photo = try #require(GridPhoto.fetchGrid(db).first)
            try db.execute(sql: "UPDATE asset SET width = 256, height = 46 WHERE id = ?", arguments: [photo.id])
            if edited {
                var settings = DevelopSettings()
                settings.crop = .init(x: 0, y: 0, w: 0.5, h: 1)
                try Edit.save(db, assetId: photo.id, settings: settings)
            }
            return photo
        }
        let previews = catalog.previews
        let old = try #require(await PictureWork.run { PreviewRenderer.fullSize(url) })
        for level in [PreviewLevel.standard, .full] {
            try PreviewRenderer.store(old, as: level, for: photo.uuid, in: previews)
        }
        let result = try await ThumbnailRebuilder(catalog: catalog).run(assetIds: [photo.id])
        #expect(result.rebuilt == 1)
        let detail = try await catalog.dbPool.read { db in try PhotoDetail.fetch(db, assetId: photo.id) }
        #expect(detail?.width == 320 && detail?.height == 58)
        #expect(!previews.has(.full, for: photo.uuid))
        #expect(previews.has(.standard, for: photo.uuid) == edited)
        let thumbnail = try #require(PreviewRenderer.cached(.thumbnail, for: photo.uuid, in: previews))
        #expect(thumbnail.image.width == (edited ? 160 : 320))
        let rgb = try pixel(thumbnail.image, x: 0, y: 0)
        #expect(rgb.allSatisfy { abs(Int($0) - 188) <= 6 })
        let fitted = try #require(await PictureWork.run { PreviewRenderer.fitted(url, maxPixelSize: 320) })
        #expect(fitted.image.width == 320 && fitted.image.height == 58)
    }

    @Test func dngSmallTruncatedTileIsRejectedBeforePadding() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try fixture("small-panorama.dng")
        let (reader, main) = try firstIFD(url)
        let rawOffset = try #require(main[330]?.integers.first)
        let raw = try #require(reader.directory(at: rawOffset))
        let end = try #require(raw[324]?.integers.last) + (try #require(raw[325]?.integers.last))
        try reader.data.prefix(end - 1).write(to: url)
        #expect(throws: DNGInput.Failure.self) { try ImageReader(url) }
        #expect(RenderSource(url: url) == nil)
    }

    @Test func dngUsesThePrimaryIFDRegardlessOfSuffixOrThumbnail() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let dng = try fixture("patchesdng.dng")
        let tif = try fixture("patchesdng.dng", as: "renamed.tif")
        let split = try fixture("chart-split-strip-fit.dng")
        let cfa = try fixture("cfaBESingle.dng")
        let xmp = photos.appending(path: "renamed.xmp")
        try sidecar(["Blue"]).write(to: xmp)
        #expect(Sidecar.url(for: tif) == xmp)
        let tiff = try fixture("patchesdng.dng", as: "second.TIFF")
        for url in [dng, tif, tiff, split] {
            let source = try #require(await PictureWork.run { RenderSource(url: url) })
            #expect(source.isRaw && source.isLinearRaw && source.isRendered)
            #expect(RenderSource.holdsRenderedPicture(url))
            let image = try #require(await PictureWork.run {
                RenderEngine.shared.develop(source, settings: DevelopSettings(), colorSpace: RenderEngine.sRGB)
            })
            try #require(image.image.width == 513 && image.image.height == 401, "\(url.lastPathComponent) \(image.image.width)x\(image.image.height)")
            let blue = try pixel(image.image, x: 320, y: 250)
            #expect(blue[0] < 4 && blue[1] < 4 && blue[2] > 251)
        }
        let source = try #require(await PictureWork.run { RenderSource(url: cfa) })
        #expect(source.isRaw && !source.isLinearRaw && !source.isRendered)
        let rgb = photos.appending(path: "ordinary.tif")
        try await PictureWork.run {
            let input = try #require(CGImageSourceCreateWithURL(dng as CFURL, nil))
            let image = try #require(CGImageSourceCreateThumbnailAtIndex(
                input, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true] as CFDictionary))
            let output = try #require(CGImageDestinationCreateWithURL(rgb as CFURL, "public.tiff" as CFString, 1, nil))
            CGImageDestinationAddImage(output, image, nil)
            try #require(CGImageDestinationFinalize(output))
            let raster = try #require(RenderSource(url: rgb))
            #expect(!raster.isRaw && !raster.isLinearRaw && !raster.isRendered)
        }
    }

    private func pixel(_ image: CGImage, x: Int, y: Int) throws -> [UInt8] {
        let crop = try #require(image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
        let context = try #require(CGContext(
            data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: RenderEngine.sRGB,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let rgb = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        return [rgb[0], rgb[1], rgb[2]]
    }

    @Test func dngDoesNotAcceptAPreviewOverMissingTiles() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try fixture("patchesdng.dng")
        let data = try Data(contentsOf: url)
        let reader = try #require(TIFFReader(data))
        let main = try #require(reader.directory(at: reader.firstDirectoryOffset))
        let rawOffset = try #require(main[330]?.integers.first)
        let raw = try #require(reader.directory(at: rawOffset))
        let offsets = try #require(raw[324]?.integers)
        let sizes = try #require(raw[325]?.integers)
        let table = try #require(reader.valueRange(of: 324, inDirectoryAt: rawOffset))
        try data.prefix(offsets[0]).write(to: photos.appending(path: "no-tiles.dng"))
        let shortened = try #require(offsets.last) + (try #require(sizes.last)) / 2
        try data.prefix(shortened).write(to: photos.appending(path: "last-tile.dng"))
        var invalid = data
        invalid.replaceSubrange(table.prefix(4), with: [255, 255, 255, 255])
        try invalid.write(to: photos.appending(path: "bad-offset.dng"))
        let result = try await Importer(catalog: catalog).addFolder(photos)
        #expect(result.failed == 3)
        #expect(result.imported == 1)
        let grid = try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        #expect(grid.map(\.fileName) == [url.lastPathComponent])
    }

    @Test func dngChecksStripCountsAndAllowsLateDirectories() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try fixture("ramp16-512-strip.dng")
        let (reader, main) = try firstIFD(file)
        let count = try #require(reader.valueRange(of: 279, inDirectoryAt: reader.firstDirectoryOffset))
        var damaged = reader.data
        damaged.replaceSubrange(count, with: [1, 0, 0, 0])
        try damaged.write(to: file)
        #expect(throws: DNGInput.Failure.self) { try DNGInput.read(file) }
        try reader.data.dropLast().write(to: file)
        #expect(throws: DNGInput.Failure.self) { try DNGInput.read(file) }

        // Copy IFD0 behind the pixels. Embedded values and absolute offsets stay valid.
        var late = reader.data
        let offset = late.count
        try #require(offset > 1 << 20 && !reader.bigEndian)
        late.append(main.data(at: offset))
        withUnsafeBytes(of: UInt32(offset).littleEndian) { late.replaceSubrange(4..<8, with: $0) }
        try late.write(to: file)
        #expect(try DNGInput.read(file)?.linear == true)
    }

    @Test(arguments: [(1, 1), (1, 32), (32, 1), (21, 32), (32, 21), (22, 32), (32, 22)])
    func dngTinyCropsKeepTheirSizeOnReimportAndTIFFExport(width: Int, height: Int) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try fixture("small-chart.dng")
        let imported = try await Importer(catalog: catalog).addFolder(photos)
        try #require(imported.imported == 1)
        try await catalog.dbPool.write { db in
            let id = try #require(GridPhoto.fetchGrid(db).first).id
            // The chart is 32 × 22. Crop coordinates refer to the frame after the turn.
            let portrait = height > width
            var settings = DevelopSettings()
            settings.crop = .init(
                x: 0, y: 0, w: Double(width) / (portrait ? 22 : 32),
                h: Double(height) / (portrait ? 32 : 22), turns: portrait ? 1 : 0)
            try Edit.save(db, assetId: id, settings: settings)
        }

        let dng = try await exportDNG(metadata: false)
        let file = try #require(dng.files.first, "\(dng.failures)")
        let frame = try #require(await PictureWork.run { PreviewRenderer.fullSize(file) })
        try #require(frame.image.width == width && frame.image.height == height)

        // Start with just the exported DNG, as someone receiving the tiny file would.
        let reimport = try await Importer(catalog: catalog).addFiles([file])
        try #require(reimport.imported == 1)
        let id = try await catalog.dbPool.read { db in
            let photo = try #require(GridPhoto.fetchGrid(db).first { $0.fileName == file.lastPathComponent })
            let detail = try PhotoDetail.fetch(db, assetId: photo.id)
            #expect(detail?.width == width && detail?.height == height)
            return photo.id
        }
        var options = ExportOptions()
        options.format = .tiff
        options.includesMetadata = false
        let tiff = try await Exporter(catalog: catalog).run(
            assetIds: [id], options: options, to: root.appending(path: "tiff"))
        let output = try #require(tiff.files.first, "\(tiff.failures)")
        let source = try #require(CGImageSourceCreateWithURL(output as CFURL, nil))
        #expect(CGImageSourceGetType(source) as String? == "public.tiff")
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        try #require(image.width == width && image.height == height)
        #expect(image.bitsPerComponent == 16)
        for x in [0, width - 1] {
            for y in [0, height - 1] {
                let expected = try pixel(frame.image, x: x, y: y)
                let actual = try pixel(image, x: x, y: y)
                #expect(zip(expected, actual).allSatisfy { abs(Int($0) - Int($1)) <= 3 })
            }
        }
    }

    @Test func dngTinyOutputsKeepTheFullFrameBeforeAndAfterATurn() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try fixture("grid.dng")
        let source = try #require(await PictureWork.run { RenderSource(url: url) })
        for edge in [32, 61, 62, 64] {
            for turn in [0, 1] {
                let output = try #require(await PictureWork.run {
                    var settings = DevelopSettings()
                    if turn == 1 { settings.crop = .init(x: 0, y: 0, w: 1, h: 1, turns: turn) }
                    return RenderEngine.shared.develop(
                        source, settings: settings, options: RenderOptions(maxPixelSize: edge),
                        colorSpace: RenderEngine.sRGB)
                })
                let image = output.image
                #expect(max(image.width, image.height) == edge)
                // The black top left moves to the top right after a clockwise turn.
                let black = try pixel(image, x: (turn == 0 ? 1 : 7) * image.width / 8, y: image.height / 8)
                #expect(black.allSatisfy { $0 < 5 })
                let corner = try pixel(image, x: (turn == 0 ? 7 : 1) * image.width / 8, y: 7 * image.height / 8)
                #expect(abs(Int(corner[0]) - 189) < 5 && abs(Int(corner[2]) - 106) < 5)
            }
        }
    }

    private func firstIFD(_ url: URL) throws -> (TIFFReader, TIFFDirectory) {
        let reader = try #require(TIFFReader(try Data(contentsOf: url)))
        return (reader, try #require(reader.directory(at: reader.firstDirectoryOffset)))
    }

    @Test func dngPreservesBothTheInstantAndTheLocalOffset() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try fixture("far.dng")
        _ = try fixture("location.dng")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let grid = try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        let dates = ISO8601DateFormatter()
        #expect(grid.first { $0.fileName == "far.dng" }?.captureTime == dates.date(from: "2026-03-07T16:00:00Z"))
        #expect(grid.first { $0.fileName == "location.dng" }?.captureTime == dates.date(from: "2026-03-07T08:00:00Z"))
        let result = try await exportDNG()
        #expect(result.exported == 2)
        var offsets: [String] = []
        for url in result.files {
            let (reader, main) = try firstIFD(url)
            let pointer = try #require(main[34665]?.integers.first)
            let exif = try #require(reader.directory(at: pointer))
            #expect(exif[36867]?.text == "2026:03:07 09:00:00")
            if let offset = exif[36881]?.text { offsets.append(offset) }
        }
        #expect(offsets.sorted() == ["+01:00", "-07:00"])
    }

    @Test func dngReExportPreservesOnlyGenuineOriginalNames() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try fixture("patchesdng.dng")
        let folder = photos
        try await PictureWork.run {
            let source = try #require(RenderSource(url: file))
            let image = try #require(RenderEngine.shared.develop(source, settings: DevelopSettings()))
            try LinearDNG.write(image.image, originalFileName: "IMG_007.CR2", to: folder.appending(path: "derived.dng"))
            try LinearDNG.write(image.image, originalFileName: "older.dng", to: folder.appending(path: "again.dng"))
        }
        let imported = try await Importer(catalog: catalog).addFolder(photos)
        #expect(imported.imported == 3)
        let result = try await exportDNG()
        #expect(result.exported == 3, "\(result.failures)")
        let names = try result.files.compactMap { try firstIFD($0).1[50827]?.text }
        #expect(names == ["IMG_007.CR2"])
        let privateResult = try await exportDNG(privately: true)
        #expect(privateResult.exported == 3)
        for url in privateResult.files { #expect(try firstIFD(url).1[50827] == nil) }
        let id = try #require(try await catalog.dbPool.read { db in
            try GridPhoto.fetchGrid(db).first { $0.fileName == "derived.dng" }?.id
        })
        _ = try await SmartPreviewGenerator(catalog: catalog).run(assetIds: [id])
        var options = ExportOptions()
        options.format = .dng
        let offline = try await Exporter(catalog: catalog, volumeRoot: { _ in nil })
            .run(assetIds: [id], options: options, to: root.appending(path: "offline"))
        #expect(offline.fromSmartPreview == 1)
        let preview = try #require(offline.files.first)
        #expect(try firstIFD(preview).1[50827] == nil)
    }

    private func wrappedXMP(in main: TIFFDirectory) throws -> CGImageMetadata {
        let field = try #require(main[700])
        #expect(field.type == 1)
        let packet = try #require(String(data: field.bytes, encoding: .utf8))
        #expect(packet.hasPrefix("<?xpacket begin=\"\u{FEFF}\" id=\"W5M0MpCehiHzreSzNTczkc9d\"?>"))
        #expect(packet.hasSuffix("<?xpacket end=\"w\"?>"))
        #expect(packet.components(separatedBy: "<?xpacket").count == 3)
        return try #require(CGImageMetadataCreateFromXMPData(field.bytes as CFData))
    }

    @Test func dngExportWrapsMergedXMPAndKeepsIPTC() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try fixture("far.dng")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let result = try await exportDNG()
        let url = try #require(result.files.first, "\(result.failures)")
        let (_, main) = try firstIFD(url)
        let metadata = try wrappedXMP(in: main)
        #expect(ImageReader.rating(in: metadata) == 3)
        let iptc = try #require(main[33723])
        #expect(iptc.type == 4)
        #expect(iptc.bytes.range(of: Data("Test title".utf8)) != nil)
    }

    @Test func dngWriterPadsIPTCToWholeLongsWithoutSwappingBytes() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try fixture("patchesdng.dng")
        let output = root.appending(path: "iptc.dng")
        try await PictureWork.run {
            let source = try #require(RenderSource(url: file))
            let image = try #require(RenderEngine.shared.develop(source, settings: DevelopSettings()))
            var padding = Set<Int>()
            for extra in 0..<4 {
                let keyword = "Küste & Meer" + String(repeating: "!", count: extra)
                let properties = [kCGImagePropertyIPTCDictionary: [kCGImagePropertyIPTCKeywords: [keyword]]]
                try LinearDNG.write(image.image, properties: properties, to: output)
                let field = try #require(firstIFD(output).1[33723])
                #expect(field.type == 4)
                #expect(field.count * 4 == field.bytes.count)
                // IIM record 2:25 carries the UTF-8 byte length in big-endian order.
                let record = Data([0x1C, 2, 25, 0, UInt8(keyword.utf8.count)]) + Data(keyword.utf8)
                #expect(field.bytes.range(of: record) != nil)
                padding.insert(field.bytes.reversed().prefix { $0 == 0 }.count)
            }
            #expect(padding == [0, 1, 2, 3])
        }
    }

    @Test func dngWriterRetainsXMPWithoutProperties() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try fixture("patchesdng.dng")
        let output = root.appending(path: "xmp.dng")
        try await PictureWork.run {
            let source = try #require(RenderSource(url: file))
            let image = try #require(RenderEngine.shared.develop(source, settings: DevelopSettings()))
            let metadata = CGImageMetadataCreateMutable()
            try #require(CGImageMetadataSetValueWithPath(metadata, nil, "xmp:Rating" as CFString, "4" as CFString))
            try LinearDNG.write(image.image, xmp: metadata, to: output)
        }
        let metadata = try wrappedXMP(in: firstIFD(output).1)
        #expect(ImageReader.rating(in: metadata) == 4)
    }

    private final class TestBundleMarker {}

    @Test func dngCommandStatusReportsPartialAndTotalFailure() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let binary = Bundle(for: TestBundleMarker.self).bundleURL.deletingLastPathComponent()
            .appending(path: "folio-cli")
        let database = root.appending(path: "cli.folio")
        let destination = root.appending(path: "results")
        func run(_ command: String, _ arguments: [String]) throws -> Int32 {
            let process = Process()
            process.executableURL = binary
            process.arguments = [command, "--catalog", database.path] + arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            #expect(process.terminationReason == .exit)
            return process.terminationStatus
        }
        let bad = photos.appending(path: "bad.dng")
        try Data([0, 1]).write(to: bad)
        #expect(try run("import", [photos.path]) != 0)
        let good = try fixture("patchesdng.dng")
        #expect(try run("import", [photos.path]) != 0)
        try FileManager.default.removeItem(at: bad)
        for name in ["c-float16-zip.dng", "c-float32-zip-p3.dng"] {
            let unsupported = try fixture(name)
            #expect(try run("import", [photos.path]) == 1)
            try FileManager.default.removeItem(at: unsupported)
        }
        _ = try fixture("location.dng")
        #expect(try run("import", [photos.path]) == 0)
        let options = ["--to", destination.path, "--format", "dng"]
        #expect(try run("import", [photos.path]) == 0)  // unchanged
        #expect(try run("export", ["--all"] + options) == 0)
        try Data([0, 1]).write(to: good)
        #expect(try run("export", ["--search", "patchesdng"] + options) != 0)
        #expect(try run("export", ["--all"] + options) != 0)
        try FileManager.default.removeItem(at: good)
        #expect(try run("export", ["--search", "patchesdng"] + options) != 0)  // offline
        #expect(try FileManager.default.contentsOfDirectory(atPath: destination.path).count == 3)
    }
}
