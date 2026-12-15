import CoreGraphics
import Foundation
import GRDB
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FolioCatalog
@testable import FolioCore
@testable import FolioImport
@testable import FolioRender

/// Every file format Folio reads and writes, through the importer and the exporter.
extension ImporterTests {
    /// The colour `makeJPEG` fills its pictures with, in sRGB. `CGColor(red:green:blue:)`
    /// takes generic RGB, hence not 51, 115, 179.
    private static let fixtureColour = (r: 64, g: 135, b: 191)

    private func makePNG(named name: String) throws {
        let context = try #require(
            CGContext(
                data: nil, width: 600, height: 400, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.2, green: 0.45, blue: 0.7, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 600, height: 400))
        let destination = try #require(
            CGImageDestinationCreateWithURL(
                photos.appending(path: name) as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
        #expect(CGImageDestinationFinalize(destination))
    }

    /// The colour in the middle of a picture, in sRGB.
    private func centre(of image: CGImage) throws -> (r: Int, g: Int, b: Int) {
        var pixel = [UInt8](repeating: 0, count: 4)
        try pixel.withUnsafeMutableBytes { raw in
            let context = try #require(
                CGContext(
                    data: raw.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            // Draw the picture so that its middle pixel lands on the one pixel.
            context.draw(
                image,
                in: CGRect(
                    x: -Double(image.width / 2), y: -Double(image.height / 2), width: Double(image.width),
                    height: Double(image.height)))
        }
        return (Int(pixel[0]), Int(pixel[1]), Int(pixel[2]))
    }

    private func isClose(_ a: (r: Int, g: Int, b: Int), _ b: (r: Int, g: Int, b: Int), within tolerance: Int) -> Bool {
        abs(a.r - b.r) <= tolerance && abs(a.g - b.g) <= tolerance && abs(a.b - b.b) <= tolerance
    }

    private func assetId(named name: String) async throws -> Int64 {
        try #require(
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

    private var exportFolder: URL { root.appending(path: "Export", directoryHint: .isDirectory) }

    // MARK: Import

    @Test func importsJpegsByEveryNameAndPngs() async throws {
        for name in ["a.jpeg", "b.JPG", "c.JPEG"] {
            try makeJPEG(named: name, date: "2016:08:14 10:00:00")
        }
        try makePNG(named: "e.png")
        try makePNG(named: "f.PNG")

        let result = try await Importer(catalog: catalog).addFolder(photos)

        #expect(result.imported == 5)
        #expect(result.failed == 0)
        let grid = try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        #expect(Set(grid.map(\.fileName)) == ["a.jpeg", "b.JPG", "c.JPEG", "e.png", "f.PNG"])
        for item in grid {
            let thumbnail = try properties(of: catalog.previews.thumbnailURL(for: item.uuid))
            #expect(thumbnail[kCGImagePropertyPixelWidth] as? Int == 320, "\(item.fileName)")
        }
        // A PNG without a date gets the file's.
        let png = try await catalog.dbPool.read { db in
            try Row.fetchOne(
                db,
                sql: "SELECT asset.captureTime, asset.width FROM asset JOIN file ON file.id = asset.fileId WHERE file.name = 'e.png'"
            ).map { ($0["captureTime"] as Date?, $0["width"] as Int?) }
        }
        #expect(png?.0 != nil)
        #expect(png?.1 == 600)
    }

    // MARK: Export

    @Test func everyExportFormatShowsThePictureAndComesBackIn() async throws {
        try makeJPEG(named: "IMG_0001.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let id = try await assetId(named: "IMG_0001.jpg")

        var files: [ExportOptions.Format: URL] = [:]
        for format in ExportOptions.Format.allCases {
            var options = ExportOptions()
            options.format = format
            let result = try await Exporter(catalog: catalog).run(assetIds: [id], options: options, to: exportFolder)
            #expect(result.exported == 1, "\(format)")
            let file = try #require(result.files.first)
            files[format] = file
        }

        for (format, url) in files {
            #expect(url.pathExtension == format.fileExtension)
            let found = try properties(of: url)
            #expect(found[kCGImagePropertyPixelWidth] as? Int == 640, "\(format)")
            #expect(found[kCGImagePropertyPixelHeight] as? Int == 426, "\(format)")
            // A DNG is read the way Folio reads it; ImageIO would develop it like a camera's RAW.
            let picture: CGImage
            if format == .dng {
                picture = try #require(PreviewRenderer.fullSize(url)).image
            } else {
                let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
                picture = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            }
            let colour = try centre(of: picture)
            #expect(isClose(colour, Self.fixtureColour, within: 3), "\(format): \(colour)")
        }
        let tiff = try #require(files[.tiff])
        #expect(try properties(of: tiff)[kCGImagePropertyDepth] as? Int == 16)

        // Every exported file can go into a catalog again.
        let again = try await Importer(catalog: catalog).addFolder(exportFolder)
        #expect(again.imported == ExportOptions.Format.allCases.count)
        #expect(again.failed == 0)
        let rows = try await catalog.dbPool.read { db in
            try Row.fetchAll(
                db,
                sql: """
                    SELECT file.name, asset.width, asset.height, exif.cameraModel, asset.captureTime
                    FROM asset JOIN file ON file.id = asset.fileId LEFT JOIN exif ON exif.assetId = asset.id
                    WHERE asset.id != ?
                    """, arguments: [id]
            ).map { row in
                (
                    name: row["name"] as String, width: row["width"] as Int?, height: row["height"] as Int?,
                    cameraModel: row["cameraModel"] as String?, captureTime: row["captureTime"] as Date?
                )
            }
        }
        #expect(rows.count == ExportOptions.Format.allCases.count)
        let original = try await catalog.dbPool.read { db in
            try Date.fetchOne(db, sql: "SELECT captureTime FROM asset WHERE id = ?", arguments: [id])
        }
        for row in rows {
            #expect(row.width == 640, "\(row.name)")
            #expect(row.height == 426, "\(row.name)")
            // PNG keeps no camera data.
            if !row.name.hasSuffix(".png") {
                #expect(row.cameraModel == "Canon EOS-1D X Mark II", "\(row.name)")
                #expect(row.captureTime == original, "\(row.name)")
            }
        }
    }

    @Test func aDngExportIsALinearDngWithWhatTheCatalogKnows() async throws {
        try makeJPEG(named: "IMG_0001.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let id = try await assetId(named: "IMG_0001.jpg")
        var settings = DevelopSettings()
        settings.tone.exposure = 1
        let brighter = settings
        try await catalog.dbPool.write { db in
            try Asset.setRating(db, assetIds: [id], rating: 4)
            try Keyword.assign(db, names: ["Island"], to: [id])
            try Edit.save(db, assetId: id, settings: brighter)
        }
        var jpegOptions = ExportOptions()
        jpegOptions.longEdge = 320
        var dngOptions = jpegOptions
        dngOptions.format = .dng
        dngOptions.colorProfile = .displayP3

        let exporter = Exporter(catalog: catalog)
        let jpeg = try #require(try await exporter.run(assetIds: [id], options: jpegOptions, to: exportFolder).files.first)
        let dng = try #require(try await exporter.run(assetIds: [id], options: dngOptions, to: exportFolder).files.first)

        #expect(dng.lastPathComponent == "IMG_0001.dng")
        let found = try properties(of: dng)
        #expect(found[kCGImagePropertyPixelWidth] as? Int == 320)
        let tiff = try #require(found[kCGImagePropertyTIFFDictionary] as? [CFString: Any])
        #expect(tiff[kCGImagePropertyTIFFModel] as? String == "Canon EOS-1D X Mark II")
        #expect(tiff[kCGImagePropertyTIFFPhotometricInterpretation] as? Int == 34892)
        let exif = try #require(found[kCGImagePropertyExifDictionary] as? [CFString: Any])
        #expect(exif[kCGImagePropertyExifDateTimeOriginal] as? String == "2016:08:14 10:00:00")
        let iptc = try #require(found[kCGImagePropertyIPTCDictionary] as? [CFString: Any])
        #expect(iptc[kCGImagePropertyIPTCKeywords] as? [String] == ["Island"])
        // The developed picture, the same as in the JPEG, whatever colour profile was set.
        let source = try #require(RenderSource(url: dng))
        #expect(source.isLinearRaw && source.isRendered)
        let fromDng = try centre(of: try #require(PreviewRenderer.fullSize(dng)).image)
        let jpegSource = try #require(CGImageSourceCreateWithURL(jpeg as CFURL, nil))
        let fromJpeg = try centre(of: try #require(CGImageSourceCreateImageAtIndex(jpegSource, 0, nil)))
        #expect(isClose(fromDng, fromJpeg, within: 3), "\(fromDng) against \(fromJpeg)")
        #expect(fromDng.g > Self.fixtureColour.g + 20)

        // Imported again, it brings its keyword and its rating along.
        _ = try await Importer(catalog: catalog).addFolder(exportFolder)
        let back = try await assetId(named: "IMG_0001.dng")
        let (rating, keywords) = try await catalog.dbPool.read { db in
            (
                try Int.fetchOne(db, sql: "SELECT rating FROM asset WHERE id = ?", arguments: [back]),
                try Keyword.names(db, assetId: back)
            )
        }
        #expect(rating == 4)
        #expect(keywords == ["Island"])
    }
}
