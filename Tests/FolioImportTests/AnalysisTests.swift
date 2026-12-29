import CoreGraphics
import Foundation
import GRDB
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FolioCatalog
@testable import FolioCore
@testable import FolioImport

/// Milestone 6: the analysis behind similar photos, and places from the file.
extension ImporterTests {
    private enum Motif {
        case stripes, discs
    }

    /// A picture with something on it, so that two of a kind look alike and two of
    /// different kinds do not.
    private func makePicture(
        named name: String, _ motif: Motif, tint: Double = 0, place: (Double, Double)? = nil, gpsStatus: String = "A"
    ) throws {
        let (width, height) = (480, 320)
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        switch motif {
        case .stripes:
            context.setFillColor(CGColor(red: 0.95, green: 0.95, blue: 0.9 - tint, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.setFillColor(CGColor(red: 0.1, green: 0.1 + tint, blue: 0.1, alpha: 1))
            for index in stride(from: 0, to: width, by: 40) {
                context.fill(CGRect(x: index, y: 0, width: 18, height: height))
            }
        case .discs:
            context.setFillColor(CGColor(red: 0.1, green: 0.3, blue: 0.7, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.setFillColor(CGColor(red: 0.95, green: 0.6, blue: 0.1, alpha: 1))
            for (x, y, r) in [(90, 90, 60), (300, 200, 90), (400, 70, 40)] {
                context.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
            }
        }
        var properties: [CFString: Any] = [
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2016:08:14 10:00:00"]
        ]
        if let place {
            properties[kCGImagePropertyGPSDictionary] = [
                kCGImagePropertyGPSLatitude: abs(place.0), kCGImagePropertyGPSLatitudeRef: place.0 < 0 ? "S" : "N",
                kCGImagePropertyGPSLongitude: abs(place.1), kCGImagePropertyGPSLongitudeRef: place.1 < 0 ? "W" : "E",
                kCGImagePropertyGPSStatus: gpsStatus,
            ]
        }
        let destination = try #require(
            CGImageDestinationCreateWithURL(
                photos.appending(path: name) as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
    }

    /// Unlike the other runs a cancelled analysis does not throw: it says how far it got.
    @Test func aCancelledAnalysisEndsQuietlyAndGoesOnLater() async throws {
        try makePicture(named: "streifen.jpg", .stripes)
        try makePicture(named: "scheiben.jpg", .discs)
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let analyzer = PhotoAnalyzer(catalog: catalog)

        let run = Task { try await analyzer.run { _ in withUnsafeCurrentTask { $0?.cancel() } } }
        let cancelled = try await run.value

        #expect(cancelled.total == 2)
        #expect(cancelled.analysed == 0 && cancelled.failed == 0)
        #expect(try await analyzer.run().analysed == 2)
    }

    @Test func theAnalysisFindsThePictureThatLooksAlike() async throws {
        try makePicture(named: "streifen-1.jpg", .stripes)
        try makePicture(named: "streifen-2.jpg", .stripes, tint: 0.08)
        try makePicture(named: "scheiben.jpg", .discs)
        let importer = Importer(catalog: catalog)
        _ = try await importer.addFolder(photos)

        let result = try await PhotoAnalyzer(catalog: catalog).run()

        #expect(result.total == 3)
        #expect(result.analysed == 3)
        #expect(result.failed == 0)
        let reference = try await assetId(named: "streifen-1.jpg")
        let twin = try await assetId(named: "streifen-2.jpg")
        let similar = try await catalog.dbPool.read { db in
            try PhotoAnalysis.similar(db, to: reference, minimumSimilarity: -1)
        }
        #expect(similar.count == 2)
        #expect(similar.first?.assetId == twin)
        #expect((similar.first?.similarity ?? 0) > (similar.last?.similarity ?? 1) + 0.05)

        // Nothing is left to look at, until a file changes.
        #expect(try await PhotoAnalyzer(catalog: catalog).run().total == 0)
        try makePicture(named: "scheiben.jpg", .stripes)
        _ = try await importer.addFolder(photos)
        let again = try await PhotoAnalyzer(catalog: catalog).run()
        #expect(again.total == 1)
        #expect(again.analysed == 1)
    }

    /// Cutting faces out of a picture ImageIO still decodes on demand crashed: for a
    /// preview with 10 bits per colour it reads a few bytes past the end when the crop
    /// reaches the bottom right corner. Whether that crashes is chance, so this looks at
    /// what rules it out: the picture has its pixels itself and hands out the same ones.
    @Test func aDeepFacePictureHoldsItsPixelsItself() async throws {
        let (width, height) = (640, 640)
        let deep = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 16, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.displayP3)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue))
        for column in 0..<width {
            let share = Double(column) / Double(width)
            deep.setFillColor(CGColor(red: share, green: 0.4, blue: 1 - share, alpha: 1))
            deep.fill(CGRect(x: column, y: 0, width: 1, height: height))
        }
        let source = DecodedImage(try #require(deep.makeImage()))
        let url = photos.appending(path: "tief.heic")

        try await PictureWork.run {
            try PreviewRenderer.writeHEIC(source.image, to: url, quality: 0.9, failure: .previewFailed(url))
            let plain = try #require(
                CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })
            #expect(plain.bitsPerComponent == 10, "ImageIO no longer reads the preview the way that crashed")

            let picture = try #require(PreviewRenderer.facePicture(at: url))
            #expect((picture.width, picture.height) == (width, height))
            #expect(picture.bitsPerComponent == plain.bitsPerComponent)
            #expect(picture.colorSpace == plain.colorSpace)
            let first = try #require(picture.dataProvider?.data)
            let second = try #require(picture.dataProvider?.data)
            #expect(CFDataGetBytePtr(first) == CFDataGetBytePtr(second), "the pixels are decoded anew each time")
            #expect(first as Data == plain.dataProvider?.data as Data?)

            // The crop that crashed: into the corner, its width no multiple of four.
            let crop = try #require(picture.cropping(to: CGRect(x: 142, y: 114, width: 498, height: 526)))
            #expect((crop.width, crop.height) == (498, 526))
        }
    }

    @Test func aPhotoWithoutThumbnailCountsAsLookedAt() async throws {
        try makePicture(named: "a.jpg", .discs)
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let uuid = try #require(try await catalog.dbPool.read { db in try String.fetchOne(db, sql: "SELECT uuid FROM asset") })
        try FileManager.default.removeItem(at: catalog.previews.thumbnailURL(for: uuid))

        let result = try await PhotoAnalyzer(catalog: catalog).run()

        #expect(result.analysed == 0)
        #expect(result.failed == 1)
        #expect(try await catalog.dbPool.read { db in try PhotoAnalysis.pendingCount(db) } == 0)
    }

    @Test func thePlaceInTheFileReachesTheMap() async throws {
        try makePicture(named: "reykjavik.jpg", .discs, place: (64.15, -21.94))
        try makePicture(named: "kapstadt.jpg", .stripes, place: (-33.92, 18.42))
        try makePicture(named: "ohne.jpg", .stripes)
        _ = try await Importer(catalog: catalog).addFolder(photos)

        let points = try await catalog.dbPool.read { db in try GeoPoint.fetch(db, filter: PhotoFilter()) }

        #expect(points.count == 2)
        let south = try #require(points.first { $0.latitude < 0 })
        #expect(abs(south.latitude + 33.92) < 0.001)
        #expect(abs(south.longitude - 18.42) < 0.001)
        let north = try #require(points.first { $0.latitude > 0 })
        #expect(abs(north.longitude + 21.94) < 0.001)
    }

    /// Without reception a Canon writes 0°/0° and the status "V" for an invalid position.
    /// Shortly after losing it, the camera writes the last position it knew, also with "V".
    @Test func aPhotoTakenWithoutGPSReceptionHasNoPlace() async throws {
        try makePicture(named: "ohne-empfang.jpg", .stripes, place: (0, 0), gpsStatus: "V")
        try makePicture(named: "letzter-ort.jpg", .stripes, place: (64.15, -21.94), gpsStatus: "V")
        try makePicture(named: "aequator.jpg", .discs, place: (0, 32.45))
        try makePicture(named: "nullmeridian.jpg", .discs, place: (51.48, 0))
        _ = try await Importer(catalog: catalog).addFolder(photos)

        let (points, withPlace) = try await catalog.dbPool.read { db in
            (try GeoPoint.fetch(db, filter: PhotoFilter()), try ExifRecord.withPlaceCount(db))
        }

        #expect(withPlace == 3)
        #expect(points.map { $0.latitude.rounded() }.sorted() == [0, 51, 64])
        #expect(!points.contains { $0.latitude == 0 && $0.longitude == 0 })
    }
}
