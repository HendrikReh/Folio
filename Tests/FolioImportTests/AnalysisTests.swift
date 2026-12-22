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
    private func makePicture(named name: String, _ motif: Motif, tint: Double = 0, place: (Double, Double)? = nil) throws {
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
            ]
        }
        let destination = try #require(
            CGImageDestinationCreateWithURL(
                photos.appending(path: name) as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
    }

    private func id(named name: String) async throws -> Int64 {
        try #require(
            try await catalog.dbPool.read { db in
                try Int64.fetchOne(
                    db, sql: "SELECT asset.id FROM asset JOIN file ON file.id = asset.fileId WHERE file.name = ?",
                    arguments: [name])
            })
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
        let reference = try await id(named: "streifen-1.jpg")
        let twin = try await id(named: "streifen-2.jpg")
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
}
