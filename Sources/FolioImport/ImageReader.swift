import CryptoKit
import FolioCore
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Metadata read from an image file via ImageIO.
public struct ImageMetadata: Sendable, Equatable {
    public var width: Int?
    public var height: Int?
    public var orientation = 1
    public var captureTime: Date?
    public var cameraMake: String?
    public var cameraModel: String?
    public var lens: String?
    public var iso: Int?
    public var exposureTime: Double?
    public var fNumber: Double?
    public var focalLength: Double?
    public var gpsLatitude: Double?
    public var gpsLongitude: Double?
}

enum ImageReader {
    static func openSource(_ url: URL) throws -> CGImageSource {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options) else {
            throw ImportError.unreadableImage(url)
        }
        return source
    }

    static func metadata(from source: CGImageSource, url: URL) throws -> ImageMetadata {
        guard
            let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else {
            throw ImportError.unreadableImage(url)
        }
        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any] ?? [:]
        let exifAux = props[kCGImagePropertyExifAuxDictionary] as? [CFString: Any] ?? [:]

        var meta = ImageMetadata()
        meta.width = props[kCGImagePropertyPixelWidth] as? Int
        meta.height = props[kCGImagePropertyPixelHeight] as? Int
        meta.orientation = props[kCGImagePropertyOrientation] as? Int ?? 1

        if let original = exif[kCGImagePropertyExifDateTimeOriginal] as? String {
            let offset = exif[kCGImagePropertyExifOffsetTimeOriginal] as? String
            meta.captureTime = ExifDate.parse(original, offset: offset)
        }
        meta.cameraMake = (tiff[kCGImagePropertyTIFFMake] as? String)?.trimmed
        meta.cameraModel = (tiff[kCGImagePropertyTIFFModel] as? String)?.trimmed
        meta.lens =
            (exif[kCGImagePropertyExifLensModel] as? String)?.trimmed
            ?? (exifAux[kCGImagePropertyExifAuxLensModel] as? String)?.trimmed
        meta.iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [Int])?.first
        meta.exposureTime = exif[kCGImagePropertyExifExposureTime] as? Double
        meta.fNumber = exif[kCGImagePropertyExifFNumber] as? Double
        meta.focalLength = exif[kCGImagePropertyExifFocalLength] as? Double

        if let lat = gps[kCGImagePropertyGPSLatitude] as? Double,
            let lon = gps[kCGImagePropertyGPSLongitude] as? Double
        {
            let latRef = gps[kCGImagePropertyGPSLatitudeRef] as? String
            let lonRef = gps[kCGImagePropertyGPSLongitudeRef] as? String
            meta.gpsLatitude = latRef == "S" ? -lat : lat
            meta.gpsLongitude = lonRef == "W" ? -lon : lon
        }
        return meta
    }

    /// Writes a HEIC thumbnail, preferring the preview embedded in the file.
    ///
    /// Falls back to decoding the full image when the embedded preview is
    /// too small, e.g. the 160 px EXIF thumbnail of older RAW files.
    static func writeThumbnail(
        from source: CGImageSource,
        url: URL,
        to destination: URL,
        maxPixelSize: Int
    ) throws {
        var options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        var thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        if let small = thumbnail, max(small.width, small.height) < maxPixelSize / 2 {
            options[kCGImageSourceCreateThumbnailFromImageAlways] = true
            thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }
        guard let thumbnail else { throw ImportError.thumbnailFailed(url) }

        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        guard
            let output = CGImageDestinationCreateWithURL(
                destination as CFURL,
                UTType.heic.identifier as CFString,
                1,
                nil
            )
        else {
            throw ImportError.thumbnailFailed(url)
        }
        let properties = [kCGImageDestinationLossyCompressionQuality: 0.7] as CFDictionary
        CGImageDestinationAddImage(output, thumbnail, properties)
        guard CGImageDestinationFinalize(output) else { throw ImportError.thumbnailFailed(url) }
    }
}

enum PartialHash {
    static let chunkSize = 1 << 20

    /// SHA-256 over file size, first MB and last MB: fast duplicate detection for large RAWs.
    static func compute(_ url: URL, size: Int64) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        withUnsafeBytes(of: size.littleEndian) { hasher.update(bufferPointer: $0) }
        if let head = try handle.read(upToCount: chunkSize) {
            hasher.update(data: head)
        }
        if size > Int64(2 * chunkSize) {
            try handle.seek(toOffset: UInt64(size) - UInt64(chunkSize))
            if let tail = try handle.read(upToCount: chunkSize) {
                hasher.update(data: tail)
            }
        }
        return hasher.finalize().prefix(16).map { String(format: "%02x", $0) }.joined()
    }
}

extension String {
    fileprivate var trimmed: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        return value.isEmpty ? nil : value
    }
}
