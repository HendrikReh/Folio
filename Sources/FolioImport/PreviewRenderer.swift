import CoreGraphics
import FolioCore
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// CGImage is immutable, so handing it across threads is safe.
public struct DecodedImage: @unchecked Sendable {
    public let image: CGImage

    public init(_ image: CGImage) {
        self.image = image
    }
}

/// Turns an original into the images the loupe shows, and reads and writes the copies
/// of them in the preview cache. Everything here blocks: call it off the main thread.
public enum PreviewRenderer {
    /// HEIC quality of standard and full-size previews.
    static let quality = 0.8

    /// An embedded preview is used when it reaches this share of the size asked for.
    /// Canon RAWs embed a JPEG of the full size. Many Sony RAWs embed about 1600 px,
    /// which looks soft on a large display, so for those the image itself is decoded.
    static let embeddedPreviewShare = 0.8

    /// The image a preview of `level` holds, upright. Nil if the file cannot be read.
    public static func render(_ url: URL, level: PreviewLevel) -> DecodedImage? {
        switch level {
        case .thumbnail: fitted(url, maxPixelSize: 320)
        case .standard: fitted(url, maxPixelSize: PreviewStore.standardPixelSize)
        case .full: fullSize(url)
        }
    }

    /// An image with a long edge of `maxPixelSize`, or the original's size if that is
    /// smaller. Tries the preview embedded in the file first, which is quick even for
    /// RAW files, and decodes the image itself when that preview is too small.
    public static func fitted(_ url: URL, maxPixelSize: Int) -> DecodedImage? {
        guard let source = openSource(url) else { return nil }
        var options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        var image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        let wanted = min(maxPixelSize, longEdge(of: source) ?? maxPixelSize)
        if let small = image,
            Double(max(small.width, small.height)) < embeddedPreviewShare * Double(wanted)
        {
            options[kCGImageSourceCreateThumbnailFromImageAlways] = true
            image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) ?? image
        }
        return image.map(DecodedImage.init)
    }

    /// The whole image at its own resolution, upright.
    public static func fullSize(_ url: URL) -> DecodedImage? {
        guard let source = openSource(url) else { return nil }
        // Without a maximum size the "thumbnail" is the full image, and unlike
        // CGImageSourceCreateImageAtIndex this applies the EXIF orientation.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            .map(DecodedImage.init)
    }

    /// Reads a preview from the cache, decoded and ready to draw, and notes that it was
    /// used. Nil if there is none or it is damaged.
    public static func cached(_ level: PreviewLevel, for assetUUID: String, in store: PreviewStore) -> DecodedImage? {
        let url = store.url(for: assetUUID, level: level)
        guard FileManager.default.fileExists(atPath: url.path), let source = openSource(url) else { return nil }
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, options) else {
            // Half a file or not an image: out with it, so it is made again.
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        store.markUsed(url)
        return DecodedImage(image)
    }

    /// Writes `image` into the cache as the preview of `level`. The file appears under
    /// its name only when it is complete, so nobody reads half a preview.
    @discardableResult
    public static func store(
        _ image: DecodedImage, as level: PreviewLevel, for assetUUID: String, in store: PreviewStore
    ) throws -> URL {
        let destination = store.url(for: assetUUID, level: level)
        let directory = destination.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let temporary = directory.appending(path: ".\(UUID().uuidString).tmp", directoryHint: .notDirectory)
        guard
            let output = CGImageDestinationCreateWithURL(
                temporary as CFURL, UTType.heic.identifier as CFString, 1, nil)
        else {
            throw ImportError.previewFailed(destination)
        }
        let properties = [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        CGImageDestinationAddImage(output, image.image, properties)
        guard CGImageDestinationFinalize(output), rename(temporary.path, destination.path) == 0 else {
            try? FileManager.default.removeItem(at: temporary)
            throw ImportError.previewFailed(destination)
        }
        return destination
    }

    private static func openSource(_ url: URL) -> CGImageSource? {
        CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
    }

    private static func longEdge(of source: CGImageSource) -> Int? {
        guard
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        return max(width, height)
    }
}
