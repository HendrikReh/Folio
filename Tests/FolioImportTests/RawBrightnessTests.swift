import CoreGraphics
import CoreImage
import FolioCore
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FolioCatalog
@testable import FolioImport
@testable import FolioRender

/// Grid and loupe have to show a RAW equally bright, whatever picture the camera embedded.
extension ImporterTests {
    private func jpeg(gray: UInt8, width: Int, height: Int) throws -> Data {
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: RenderEngine.sRGB,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let value = CGFloat(gray) / 255
        context.setFillColor(CGColor(srgbRed: value, green: value, blue: value, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let data = NSMutableData()
        let output = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(output, try #require(context.makeImage()), nil)
        try #require(CGImageDestinationFinalize(output))
        return data as Data
    }

    /// A dark picture that embeds a bright one, half its size. Folio goes by the name and
    /// takes the file for a RAW, ImageIO goes by the content and reads a JPEG.
    private func write(embedding embedded: UInt8, in picture: UInt8, as name: String) throws -> URL {
        let preview = try jpeg(gray: embedded, width: 600, height: 400)
        // Exif keeps its thumbnail in the second directory of a TIFF.
        let first = TIFFDirectory([.short(274, [1])])
        var second = TIFFDirectory([.short(259, [6]), .long(513, [0]), .long(514, [preview.count])])
        let start = 8 + first.byteCount
        second.set(.long(513, [start + second.byteCount]))
        var exif = Data([0x49, 0x49, 42, 0, 8, 0, 0, 0]) + first.data(at: 8)
        withUnsafeBytes(of: UInt32(start).littleEndian) { exif.replaceSubrange((start - 4)..<start, with: $0) }
        exif += second.data(at: start) + preview
        let segment = Data("Exif\0\0".utf8) + exif
        let length = segment.count + 2
        var file = try jpeg(gray: picture, width: 1200, height: 800)
        file.insert(contentsOf: Data([0xFF, 0xE1, UInt8(length >> 8), UInt8(length & 255)]) + segment, at: 2)
        let url = photos.appending(path: name)
        try file.write(to: url)
        return url
    }

    /// A DNG with sensor data, a ramp, from the camera of that name.
    private func write(from camera: String, baselineExposure: Double?, as name: String) throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "Fixtures/DNG")
        let fixture =
            try NSData(contentsOf: folder.appending(path: "cfaBESingle.dng.zlib"), options: [])
            .decompressed(using: .zlib) as Data
        let reader = try #require(TIFFReader(fixture))
        var main = try #require(reader.directory(at: reader.firstDirectoryOffset))
        let strip = try #require(main[273]?.integers.first)
        let count = try #require(main[279]?.integers.first)
        // The fixture is big-endian and nearly white: three stops less leave room for more.
        var data = Data([0x49, 0x49, 42, 0, 0, 0, 0, 0])
        main.set(.long(273, [data.count]))
        for index in stride(from: strip, to: strip + count, by: 2) {
            let value = Int(fixture[index]) << 8 + Int(fixture[index + 1])
            withUnsafeBytes(of: UInt16(512 + max(value - 512, 0) / 8).littleEndian) { data.append(contentsOf: $0) }
        }
        // macOS takes a stop off a known Canon below ISO 100, and off one without an ISO.
        main.set(.long(34665, [data.count]))
        data += TIFFDirectory([.short(34855, [200])]).data(at: data.count)
        main.set(.ascii(50708, camera))
        if let baselineExposure { main.set(.signedRational(50730, [baselineExposure])) }
        withUnsafeBytes(of: UInt32(data.count).littleEndian) { data.replaceSubrange(4..<8, with: $0) }
        data += main.data(at: data.count)
        try data.write(to: photos.appending(path: name))
    }

    private func brightness(_ image: CGImage) throws -> Double {
        let context = try #require(
            CGContext(
                data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 256, space: RenderEngine.sRGB,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: 64, height: 64))
        let bytes = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        return (0..<4096).reduce(0.0) { $0 + Double(bytes[$1 * 4 + 1]) } / 4096
    }

    /// The brightness of the thumbnail in the catalog, the loupe, its 100% view and Develop.
    private func looks(of name: String) async throws -> [String: Double] {
        let grid = try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        let photo = try #require(grid.first { $0.fileName == name })
        let thumbnail = try #require(PreviewRenderer.cached(.thumbnail, for: photo.uuid, in: catalog.previews))
        let url = photos.appending(path: name)
        return try await PictureWork.run {
            [
                "thumbnail": try self.brightness(thumbnail.image),
                "standard": try self.brightness(try #require(PreviewRenderer.render(url, level: .standard)).image),
                "full": try self.brightness(try #require(PreviewRenderer.render(url, level: .full)).image),
                "develop": try self.brightness(
                    try #require(PreviewRenderer.developed(url, settings: DevelopSettings(), maxPixelSize: 320)).image),
            ]
        }
    }

    @Test func aRawIsAsBrightInTheGridAsInTheLoupe() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let url = try write(embedding: 200, in: 100, as: "whole.nef")
        _ = try write(embedding: 200, in: 100, as: "other.jpg")
        _ = try await Importer(catalog: catalog).addFolder(photos)

        for (view, value) in try await looks(of: "whole.nef") { #expect(abs(value - 100) < 4, "\(view): \(value)") }
        // The embedded picture of a JPEG is the same picture, and quicker.
        #expect(abs(try #require(try await looks(of: "other.jpg")["thumbnail"]) - 200) < 4)
        // The import preview reads from memory cards, where decoding whole RAWs takes too long.
        let quick = try #require(await PictureWork.run { ImportCandidates.File.thumbnail(of: url) })
        #expect(abs(try brightness(quick.image) - 200) < 4)
    }

    /// What is left of a photo may be all there is, and ImageIO shows some of these black.
    @Test func aRawThatWasCutOffKeepsItsEmbeddedPicture() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write(from: "Canon EOS-1D X", baselineExposure: nil, as: "whole.nef")
        let whole = photos.appending(path: "whole.nef")
        let cut = photos.appending(path: "cut.nef")
        // The last of the sensor data would stand behind the end of the file.
        var data = try Data(contentsOf: whole)
        let reader = try #require(TIFFReader(data))
        var main = try #require(reader.directory(at: reader.firstDirectoryOffset))
        main.set(.long(273, [data.count - 1000]))
        withUnsafeBytes(of: UInt32(data.count).littleEndian) { data.replaceSubrange(4..<8, with: $0) }
        try (data + main.data(at: data.count)).write(to: cut)
        #expect(ImageReader.showsRawData(whole))
        #expect(!ImageReader.showsRawData(cut))
        #expect(!ImageReader.showsRawData(photos.appending(path: "a.jpg")))
    }

    /// Canon's Highlight Tone Priority exposes a stop less. A DNG made from such a photo asks
    /// for it back, but macOS goes by its own exposure for a camera it knows.
    @Test func dngOfAKnownCameraGetsTheExposureItAsksFor() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let camera = "Canon EOS-1D X"
        for (name, exposure) in [("usual", nil), ("less", -1), ("similar", 0.5), ("more", 1)] as [(String, Double?)] {
            try write(from: camera, baselineExposure: exposure, as: "\(name).dng")
        }
        let own = try #require(CIRAWFilter(imageURL: photos.appending(path: "more.dng"))?.baselineExposure)
        try #require(own == 0.25, "macOS has another exposure for this camera now: \(own)")
        _ = try await Importer(catalog: catalog).addFolder(photos)

        let usual = try await looks(of: "usual.dng")
        let more = try await looks(of: "more.dng")
        for (view, value) in usual {
            #expect(try #require(more[view]) > value + 15, "\(view)")
            #expect(abs(try #require(more[view]) - (try #require(more["standard"]))) < 4, "\(view)")
            // Where the file asks for less or hardly more, macOS's value for the camera stays.
            for name in ["less.dng", "similar.dng"] {
                #expect(abs(try #require(try await looks(of: name)[view]) - value) < 1, "\(name) \(view)")
            }
        }
    }

    /// An earlier version made all of them too dark.
    @Test func dngThatGetsMoreExposureLosesItsOldPreviewsWithItsOldThumbnail() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write(from: "Canon EOS-1D X", baselineExposure: 1, as: "more.dng")
        try write(from: "Canon EOS-1D X", baselineExposure: nil, as: "usual.dng")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let all = try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        for photo in all {
            let old = try #require(PreviewRenderer.cached(.thumbnail, for: photo.uuid, in: catalog.previews))
            for level in [PreviewLevel.standard, .full] {
                try PreviewRenderer.store(old, as: level, for: photo.uuid, in: catalog.previews)
            }
            let smart = catalog.previews.smartURL(for: photo.uuid)
            try FileManager.default.createDirectory(
                at: smart.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data([1]).write(to: smart)
        }
        #expect(try await ThumbnailRebuilder(catalog: catalog).run(assetIds: all.map(\.id)).rebuilt == 2)
        for photo in all {
            for level in [PreviewLevel.standard, .full] {
                #expect(catalog.previews.has(level, for: photo.uuid) == (photo.fileName == "usual.dng"))
            }
            #expect(catalog.previews.hasSmart(for: photo.uuid) == (photo.fileName == "usual.dng"))
        }
    }
}
