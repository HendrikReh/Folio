import CoreGraphics
import Foundation
import GRDB
import ImageIO
import Testing

@testable import FolioCatalog
@testable import FolioImport

// Small helpers several of the import tests use.

extension ImporterTests {
    var exportFolder: URL { root.appending(path: "Export", directoryHint: .isDirectory) }

    /// Imports IMG_0000.jpg, IMG_0001.jpg and so on.
    func importPhotos(_ count: Int) async throws {
        for index in 0..<count {
            try makeJPEG(named: String(format: "IMG_%04d.jpg", index), date: "2016:08:14 10:00:0\(index)")
        }
        _ = try await Importer(catalog: catalog).addFolder(photos)
    }

    func photo(_ name: String) async throws -> GridPhoto {
        try #require(try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }.first { $0.fileName == name })
    }

    /// The photo of that file name, in the catalog of the suite unless told otherwise.
    func assetId(named name: String, in catalog: Catalog? = nil) async throws -> Int64 {
        let catalog = catalog ?? self.catalog
        return try #require(
            try await catalog.dbPool.read { db in
                try Int64.fetchOne(
                    db, sql: "SELECT asset.id FROM asset JOIN file ON file.id = asset.fileId WHERE file.name = ?",
                    arguments: [name])
            })
    }
}

func properties(of url: URL) throws -> [CFString: Any] {
    let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
    return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
}

/// Clears the picture data of a HEIC, so that it cannot be decoded any more. ImageIO still
/// hands out an image of the right size for it.
func clearPictureData(of url: URL) throws {
    var data = try Data(contentsOf: url)
    let start = try #require(data.range(of: Data("mdat".utf8))).upperBound
    data.replaceSubrange(start..., with: Data(count: data.count - start))
    try data.write(to: url)
}

/// The mean brightness of an image file, 0 … 255.
func brightness(of url: URL) throws -> Double {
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
