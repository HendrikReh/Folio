import CoreGraphics
import CoreVideo
import FolioCore
import FolioRender
import Foundation
import ImageIO
import UniformTypeIdentifiers
import VideoToolbox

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

    /// The preview embedded in a JPEG, HEIC or TIFF is used when it reaches this share of
    /// the size asked for. For a camera's RAW see `picture(in:url:maxPixelSize:)`.
    static let embeddedPreviewShare = 0.8

    /// The image a preview of `level` holds, upright. Nil if the file cannot be read.
    /// With develop settings it is the developed picture, which takes a decode of the
    /// image itself; without, the preview embedded in the file can serve (`fitted`).
    public static func render(_ url: URL, level: PreviewLevel, settings: DevelopSettings? = nil) -> DecodedImage? {
        if let settings, !settings.isNeutral {
            return developed(url, settings: settings, maxPixelSize: maxPixelSize(of: level))
        }
        guard let size = maxPixelSize(of: level) else { return fullSize(url) }
        return fitted(url, maxPixelSize: size)
    }

    /// The long edge of a preview, nil for every pixel.
    public static func maxPixelSize(of level: PreviewLevel) -> Int? {
        switch level {
        case .thumbnail: PreviewStore.thumbnailPixelSize
        case .standard: PreviewStore.standardPixelSize
        case .full: nil
        }
    }

    /// The picture developed with `settings`. `isStandIn` says that the file is a
    /// smart preview standing in for the original.
    public static func developed(
        _ url: URL, settings: DevelopSettings, maxPixelSize: Int?, isStandIn: Bool = false
    ) -> DecodedImage? {
        guard let source = RenderSource(url: url, isStandIn: isStandIn) else { return nil }
        return RenderEngine.shared.develop(source, settings: settings, options: RenderOptions(maxPixelSize: maxPixelSize))
            .map { DecodedImage($0.image) }
    }

    /// A smaller copy of an image that is decoded already.
    public static func scaled(_ image: DecodedImage, maxPixelSize: Int) -> DecodedImage? {
        let longEdge = max(image.image.width, image.image.height)
        guard longEdge > maxPixelSize else { return image }
        let factor = Double(maxPixelSize) / Double(longEdge)
        let width = max(Int((Double(image.image.width) * factor).rounded()), 1)
        let height = max(Int((Double(image.image.height) * factor).rounded()), 1)
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: image.image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image.image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage().map(DecodedImage.init)
    }

    /// An image with a long edge of `maxPixelSize`, or the original's size if that is
    /// smaller. Tries the preview embedded in the file first, which is quick, and decodes
    /// the image itself when that preview is too small or does not have the image's
    /// proportions. A camera's RAW always shows the image itself, as in the grid.
    public static func fitted(_ url: URL, maxPixelSize: Int) -> DecodedImage? {
        guard let source = openSource(url) else { return nil }
        if isCameraRaw(url), let image = picture(in: source, url: url, maxPixelSize: maxPixelSize) {
            return DecodedImage(image)
        }
        var options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        var image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        let wanted = min(maxPixelSize, longEdge(of: source) ?? maxPixelSize)
        if let embedded = image,
            Double(max(embedded.width, embedded.height)) < embeddedPreviewShare * Double(wanted)
                || !ImageReader.hasProportions(embedded, of: source)
        {
            if let picture = finishedPicture(url, maxPixelSize: maxPixelSize) { return picture }
            options[kCGImageSourceCreateThumbnailFromImageAlways] = true
            image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) ?? image
        }
        return image.map { DecodedImage(CameraOrientation.upright($0, from: url)) }
    }

    /// A DNG that holds a finished picture, like the ones Folio exports, decoded
    /// through the develop pipeline. ImageIO would treat it like a camera's RAW and
    /// give it Apple's contrast and its taming of strong colours. Nil for any other file.
    private static func finishedPicture(_ url: URL, maxPixelSize: Int?) -> DecodedImage? {
        guard RenderSource.holdsRenderedPicture(url) else { return nil }
        return developed(url, settings: DevelopSettings(), maxPixelSize: maxPixelSize)
    }

    /// The whole image at its own resolution, upright.
    public static func fullSize(_ url: URL) -> DecodedImage? {
        if let picture = finishedPicture(url, maxPixelSize: nil) { return picture }
        guard let source = openSource(url) else { return nil }
        return picture(in: source, url: url, maxPixelSize: nil).map(DecodedImage.init)
    }

    /// True for what a camera took: a RAW, but not a DNG that holds a finished picture. The
    /// preview embedded in one of those was made from the same picture.
    static func isCameraRaw(_ url: URL) -> Bool {
        (SupportedFormats.isRaw(url) || DNGInput.isDNG(url)) && !RenderSource.holdsRenderedPicture(url)
    }

    /// The image itself instead of the preview embedded in the file, upright. Nil for
    /// `maxPixelSize` means every pixel.
    ///
    /// A camera's RAW is shown this way at every size, or its brightness jumps between grid
    /// and loupe: Sony and Fujifilm embed a small JPEG that the camera brightened, up to
    /// twice as bright as what macOS makes of the RAW data. That does not cost a Canon
    /// anything. ImageIO takes the embedded JPEG by itself where it has the full size.
    static func picture(in source: CGImageSource, url: URL, maxPixelSize: Int?) -> CGImage? {
        if RenderSource.needsMoreExposure(url), (try? DNGInput.read(url))?.embedsFullSize == false,
            let picture = developed(url, settings: DevelopSettings(), maxPixelSize: maxPixelSize)
        {
            return picture.image
        }
        // Without a maximum size the "thumbnail" is the full image, and unlike
        // CGImageSourceCreateImageAtIndex this applies the EXIF orientation. For a Canon
        // whose tag does not tell the truth the rest follows below.
        var options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        if let maxPixelSize { options[kCGImageSourceThumbnailMaxPixelSize] = maxPixelSize }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            .map { CameraOrientation.upright($0, from: url) }
    }

    /// Reads a preview from the cache, decoded and ready to draw, and notes that it was
    /// used. With `maxPixelSize` it comes no larger than that. Nil if there is none or it
    /// is damaged.
    public static func cached(
        _ level: PreviewLevel, for assetUUID: String, in store: PreviewStore, maxPixelSize: Int? = nil
    ) -> DecodedImage? {
        let url = store.url(for: assetUUID, level: level)
        guard FileManager.default.fileExists(atPath: url.path), let source = openSource(url) else { return nil }
        let image: CGImage?
        if let maxPixelSize {
            let options: [CFString: Any] = [
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            ]
            image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        } else {
            image = readyForLayer(source)
        }
        guard let image else {
            // Half a file or not an image: out with it, so it is made again.
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        store.markUsed(url)
        return DecodedImage(image)
    }

    /// Reads a thumbnail, decoded and ready for a layer. Nil if there is none or it is
    /// damaged. Unlike with `cached` the file stays: `PreviewGenerator.ensure` replaces it
    /// once the new one is written, and the original may be out of reach.
    public static func thumbnail(at url: URL) -> DecodedImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return readyForLayer(source).map(DecodedImage.init)
    }

    /// Decodes the picture once, into memory a layer shows as it is. Nil if it is damaged.
    ///
    /// Core Animation (macOS 27.3) cannot use what ImageIO keeps of a decoded HEIC. It
    /// decoded the file again when the layer was committed, on the main thread: 20 to
    /// 30 ms for a standard preview, in which the window did nothing else, and a quarter
    /// of the main thread's work when scrolling fast through the grid. An IOSurface
    /// takes it less than a millisecond. The pixels are the same as ImageIO's. Core Image
    /// would fill the surface faster, but blends the colors at edges in another way, and
    /// the clipping warnings go by the exact values.
    private static func readyForLayer(_ source: CGImageSource) -> CGImage? {
        guard let image = CGImageSourceCreateImageAtIndex(
            source, 0, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        if let space = image.colorSpace, space.model == .rgb, image.bitsPerComponent == 8,
            [.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo),
            let surface = surface(width: image.width, height: image.height, space: space),
            let wasDrawn = draw(image, into: surface, space: space)
        {
            // ImageIO hands out a picture for half a file too. It only draws nothing.
            guard wasDrawn else { return nil }
            var ready: CGImage?
            VTCreateCGImageFromCVPixelBuffer(surface, options: nil, imageOut: &ready)
            if let ready { return ready }
        }
        // More than 8 bits, grey, see-through or no memory for a surface: as ImageIO has
        // it. None of this is damage, so the preview stays.
        return CGImageSourceCreateImageAtIndex(
            source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }

    private static func surface(width: Int, height: Int, space: CGColorSpace) -> CVPixelBuffer? {
        let attributes: [CFString: Any] = [
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
        ]
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &buffer)
        if let buffer { CVBufferSetAttachment(buffer, kCVImageBufferCGColorSpaceKey, space, .shouldPropagate) }
        return buffer
    }

    /// Whether the opaque `image` left anything in `buffer`. Nil if there is no drawing into it.
    private static func draw(_ image: CGImage, into buffer: CVPixelBuffer, space: CGColorSpace) -> Bool? {
        guard CVPixelBufferLockBaseAddress(buffer, []) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let pixels = CVPixelBufferGetBaseAddress(buffer),
            let context = CGContext(
                data: pixels, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        // The first pixel in memory is the one at the top left.
        context.clear(CGRect(x: 0, y: whole.maxY - 1, width: 1, height: 1))
        context.setBlendMode(.copy)
        context.interpolationQuality = .none
        context.draw(image, in: whole)
        return pixels.load(fromByteOffset: 3, as: UInt8.self) == 255
    }

    /// The preview at `url` as faces are looked for on it and cut out of it. Both must
    /// see the same picture: a face is kept as a share of its width and height. Any part
    /// of it can be cut out safely (`safeToCrop`).
    public static func facePicture(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(
            source, 0,
            [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 4096,
            ] as CFDictionary
        ).flatMap(safeToCrop)
    }

    /// A picture with more than 8 bits per colour gets memory of its own instead of
    /// ImageIO's, with the same pixels. Others stay as they are, which is faster.
    ///
    /// ImageIO (macOS 27.3) rounds the rows of a crop up to 16 bytes when it copies them
    /// out of a decoded HEIC with 10 bits per colour. If the crop reaches the bottom right
    /// corner and its width is no multiple of four, it reads up to 12 bytes past the end
    /// of the picture and now and then crashes. The whole picture is copied safely, and
    /// with 8 bits ImageIO goes by the width.
    private static func safeToCrop(_ image: CGImage) -> CGImage? {
        guard image.bitsPerComponent > 8 else { return image }
        guard let space = image.colorSpace, let pixels = image.dataProvider?.data,
            let provider = CGDataProvider(data: pixels), CFDataGetLength(pixels) >= image.bytesPerRow * image.height
        else { return nil }
        return CGImage(
            width: image.width, height: image.height, bitsPerComponent: image.bitsPerComponent,
            bitsPerPixel: image.bitsPerPixel, bytesPerRow: image.bytesPerRow,
            space: space, bitmapInfo: image.bitmapInfo, provider: provider,
            decode: image.decode, shouldInterpolate: image.shouldInterpolate, intent: image.renderingIntent)
    }

    /// Writes `image` into the cache as the preview of `level`. The file appears under
    /// its name only when it is complete, so nobody reads half a preview.
    @discardableResult
    public static func store(
        _ image: DecodedImage, as level: PreviewLevel, for assetUUID: String, in store: PreviewStore
    ) throws -> URL {
        let destination = store.url(for: assetUUID, level: level)
        try writeHEIC(image.image, to: destination, quality: level == .thumbnail ? 0.7 : quality,
                      failure: .previewFailed(destination))
        return destination
    }

    /// Writes `image` as HEIC. The file appears under its name only when it is complete and
    /// can be decoded (`HEICFile`): a thumbnail that cannot shows nothing, and since an
    /// import skips unchanged files, it would stay. `encode` is there for the tests.
    static func writeHEIC(
        _ image: CGImage, to destination: URL, quality: Double, failure: ImportError,
        encode: (CGImage, Double, URL) -> Bool = encodeHEIC
    ) throws {
        let directory = destination.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let temporary = directory.appending(path: ".\(UUID().uuidString).tmp", directoryHint: .notDirectory)
        defer { try? FileManager.default.removeItem(at: temporary) }
        guard HEICFile.write(to: temporary, encode: { encode(image, quality, temporary) }),
            rename(temporary.path, destination.path) == 0
        else {
            throw failure
        }
    }

    /// Writes `image` to `url`. False if that did not work.
    static func encodeHEIC(_ image: CGImage, quality: Double, to url: URL) -> Bool {
        guard
            let output = CGImageDestinationCreateWithURL(url as CFURL, UTType.heic.identifier as CFString, 1, nil)
        else { return false }
        CGImageDestinationAddImage(output, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(output)
    }

    private static func openSource(_ url: URL) -> CGImageSource? {
        try? ImageReader(url).source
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
