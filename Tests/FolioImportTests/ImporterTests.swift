import CoreGraphics
import Foundation
import GRDB
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FolioCatalog
@testable import FolioImport

@Suite struct ImporterTests {
    let root: URL
    let photos: URL
    let catalog: Catalog

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appending(path: "folio-import-\(UUID().uuidString)", directoryHint: .isDirectory)
        photos = root.appending(path: "Fotos/2016-08 Island", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
        catalog = try Catalog(url: root.appending(path: "Test.folio", directoryHint: .isDirectory))
    }

    @Test func importsJPEGsWithMetadataAndThumbnails() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 09:00:00")
        try Data("keine Bilddatei".utf8).write(to: photos.appending(path: "notes.txt"))

        let result = try await Importer(catalog: catalog).addFolder(root.appending(path: "Fotos"))

        #expect(result.discovered == 2)
        #expect(result.imported == 2)
        #expect(result.failed == 0)

        let (grid, exif) = try await catalog.dbPool.read { db in
            (try GridPhoto.fetchGrid(db, folderId: nil), try ExifRecord.fetchAll(db))
        }
        #expect(grid.map(\.fileName) == ["b.jpg", "a.jpg"])
        #expect(exif.allSatisfy { $0.cameraModel == "Canon EOS-1D X Mark II" && $0.iso == 400 })

        for item in grid {
            let thumbnail = catalog.previews.thumbnailURL(for: item.uuid)
            let source = try #require(CGImageSourceCreateWithURL(thumbnail as CFURL, nil))
            let props = try #require(
                CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
            )
            #expect(props[kCGImagePropertyPixelWidth] as? Int == 320)
        }
    }

    @Test func reimportSkipsUnchangedAndUpdatesChangedFiles() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        let importer = Importer(catalog: catalog)
        _ = try await importer.addFolder(photos)

        try makeJPEG(named: "b.jpg", date: "2016:08:15 11:00:00", width: 800)
        let second = try await importer.addFolder(photos)

        #expect(second.skipped == 1)
        #expect(second.updated == 1)
        #expect(second.imported == 0)
        let count = try await catalog.dbPool.read { db in try Asset.fetchCount(db) }
        #expect(count == 2)
    }

    @Test func storesFolderRelativeToVolume() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let summaries = try await catalog.dbPool.read(FolderSummary.fetchSummaries)
        #expect(summaries.count == 1)
        #expect(summaries.first?.displayName == "2016-08 Island")
        #expect(summaries.first?.path.hasPrefix("/") == false)
    }

    @Test func ignoresCatalogPackageInsideImportedFolder() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        let inside = try Catalog(url: photos.appending(path: "Innen.folio", directoryHint: .isDirectory))
        let importer = Importer(catalog: inside)
        _ = try await importer.addFolder(photos)
        let second = try await importer.addFolder(photos)

        #expect(second.discovered == 1)
        #expect(second.skipped == 1)
        let count = try await inside.dbPool.read { db in try Asset.fetchCount(db) }
        #expect(count == 1)
    }

    private func makeJPEG(named name: String, date: String, width: Int = 640) throws {
        let height = width * 2 / 3
        let context = try #require(
            CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        context.setFillColor(CGColor(red: 0.2, green: 0.45, blue: 0.7, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())

        let url = photos.appending(path: name)
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        )
        let properties: [CFString: Any] = [
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: date,
                kCGImagePropertyExifISOSpeedRatings: [400],
            ],
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "Canon",
                kCGImagePropertyTIFFModel: "Canon EOS-1D X Mark II",
            ],
        ]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
    }
}
