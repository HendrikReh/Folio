import CoreGraphics
import CoreImage
import FolioCore
import Foundation

/// A finished picture. CGImage is immutable, so handing it across threads is safe.
public struct RenderedImage: @unchecked Sendable {
    public let image: CGImage

    public init(_ image: CGImage) {
        self.image = image
    }
}

/// Renders the graphs `DevelopPipeline` builds. One engine with its Core Image context
/// serves the whole process; rendering blocks, so call it off the main thread.
public final class RenderEngine: @unchecked Sendable {
    public static let shared = RenderEngine()

    public static let displayP3 = CGColorSpace(name: CGColorSpace.displayP3)!
    public static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    static let extendedLinear = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!

    let context: CIContext

    public init() {
        // Half floats keep what lies above white until the tone stages have dealt with it.
        context = CIContext(options: [
            .workingFormat: NSNumber(value: CIFormat.RGBAh.rawValue),
            .cacheIntermediates: false,
        ])
    }

    /// Renders a graph to a picture in `colorSpace`, 8 bits per channel, or 16 with `deep`.
    public func render(_ image: CIImage, colorSpace: CGColorSpace = RenderEngine.displayP3, deep: Bool = false)
        -> RenderedImage?
    {
        let extent = image.extent
        guard !extent.isInfinite, extent.width >= 1, extent.height >= 1 else { return nil }
        // Not deferred: Core Image otherwise puts a large render off until the picture is
        // drawn, and then renders it again for every draw, on the thread that draws.
        return context.createCGImage(
            image, from: extent, format: deep ? .RGBA16 : .RGBA8, colorSpace: colorSpace, deferred: false
        ).map(RenderedImage.init)
    }

    /// Develops a file in one go: what the previews, the export and the tests use.
    public func develop(
        _ source: RenderSource, settings: DevelopSettings, options: RenderOptions = RenderOptions(),
        colorSpace: CGColorSpace = RenderEngine.displayP3, deep: Bool = false
    ) -> RenderedImage? {
        guard let image = DevelopPipeline.image(source: source, settings: settings, options: options) else {
            return nil
        }
        return render(image, colorSpace: colorSpace, deep: deep)
    }

    /// Renders a graph into a bitmap in linear light that keeps values above white,
    /// to go on working from it.
    func intermediate(_ image: CIImage) -> CIImage? {
        let extent = image.extent
        guard !extent.isInfinite, extent.width >= 1, extent.height >= 1 else { return nil }
        return context.createCGImage(
            image, from: extent, format: .RGBAh, colorSpace: RenderEngine.extendedLinear, deferred: false
        ).map { CIImage(cgImage: $0).transformed(by: CGAffineTransform(translationX: extent.minX, y: extent.minY)) }
    }
}

/// How often each brightness occurs in a picture, per channel: 256 steps from black
/// to white.
public struct Histogram: Sendable, Equatable {
    public var red = [Int](repeating: 0, count: 256)
    public var green = [Int](repeating: 0, count: 256)
    public var blue = [Int](repeating: 0, count: 256)
    public var luma = [Int](repeating: 0, count: 256)

    public init() {}

    /// Counts a sample of the picture's pixels, at most about `sampleCount`.
    public init?(_ rendered: RenderedImage, sampleCount: Int = 250_000) {
        let image = rendered.image
        guard image.bitsPerComponent == 8, image.bitsPerPixel == 32,
            let data = image.dataProvider?.data, let bytes = CFDataGetBytePtr(data)
        else { return nil }
        let width = image.width
        let height = image.height
        let step = max(1, Int((Double(width * height) / Double(sampleCount)).squareRoot().rounded(.up)))
        var y = 0
        while y < height {
            var offset = y * image.bytesPerRow
            var x = 0
            while x < width {
                let r = Int(bytes[offset])
                let g = Int(bytes[offset + 1])
                let b = Int(bytes[offset + 2])
                red[r] += 1
                green[g] += 1
                blue[b] += 1
                luma[(r * 54 + g * 183 + b * 19) >> 8] += 1
                offset += 4 * step
                x += step
            }
            y += step
        }
    }

    /// The share of the sampled pixels that are pure black or pure white in any channel.
    public var clipping: (shadows: Double, highlights: Double) {
        let total = Double(max(luma.reduce(0, +), 1))
        return (
            Double(max(red[0], green[0], blue[0])) / total,
            Double(max(red[255], green[255], blue[255])) / total
        )
    }

    /// The mean brightness, 0 … 1.
    public var meanLuma: Double {
        let total = luma.reduce(0, +)
        guard total > 0 else { return 0 }
        return Double(luma.enumerated().reduce(0) { $0 + $1.offset * $1.element }) / Double(total) / 255
    }
}

/// Develops one picture again and again while its controls move. It keeps the decoded
/// picture, so a change of contrast, curve or colour starts from there instead of
/// from the file: the decode is by far the longest part.
///
/// A queue of its own runs the frames one after the other, off Swift's task pool
/// (see `PictureWork`), and guards what the session keeps.
public final class DevelopSession: @unchecked Sendable {
    public struct Frame: Sendable {
        public let picture: RenderedImage
        public let histogram: Histogram?
    }

    public let source: RenderSource
    private let engine: RenderEngine
    private let queue = DispatchQueue(label: "folio.develop-session", qos: .userInitiated)
    private var decodeKey: DevelopPipeline.DecodeKey?
    private var decoded: CIImage?

    public init(source: RenderSource, engine: RenderEngine = .shared) {
        self.source = source
        self.engine = engine
    }

    /// The picture with `settings`, in Display P3.
    public func frame(
        _ settings: DevelopSettings, options: RenderOptions, histogram: Bool = true, maskPreviewID: UUID? = nil,
        maskDisplay: MaskDisplay = .grayscale
    ) async -> Frame? {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: self.render(
                    settings, options: options, histogram: histogram, maskPreviewID: maskPreviewID, maskDisplay: maskDisplay))
            }
        }
    }

    private func render(
        _ settings: DevelopSettings, options: RenderOptions, histogram: Bool, maskPreviewID: UUID?, maskDisplay: MaskDisplay
    ) -> Frame? {
        let scale = DevelopPipeline.scale(source: source, settings: settings, options: options)
        let key = DevelopPipeline.DecodeKey(source: source, settings: settings, scale: scale, draft: options.draft)
        if key != decodeKey || decoded == nil {
            decodeKey = key
            decoded = DevelopPipeline.decode(source: source, settings: settings, scale: scale, draft: options.draft)
                .flatMap { engine.intermediate($0) }
        }
        guard let decoded else { return nil }
        guard let graph = try? DevelopPipeline.finish(
            decoded, source: source, settings: settings, scale: scale, options: options, maskPreviewID: maskPreviewID,
            maskDisplay: maskDisplay) else { return nil }
        guard let picture = engine.render(graph) else { return nil }
        return Frame(picture: picture, histogram: histogram ? Histogram(picture) : nil)
    }
}
