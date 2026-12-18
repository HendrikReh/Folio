import CoreImage
import CoreImage.CIFilterBuiltins
import FolioCore
import Foundation
import ImageIO

/// How a picture is to be rendered.
public struct RenderOptions: Sendable, Equatable {
    /// The long edge of the result in pixels. Nil renders every pixel.
    public var maxPixelSize: Int?
    /// Quick and a little less exact, for a control that is being moved.
    public var draft = false
    /// Shows the whole frame and leaves the crop rectangle out: what the crop tool
    /// draws its rectangle on. Turning and straightening still apply.
    public var wholeFrame = false

    public init(maxPixelSize: Int? = nil, draft: Bool = false, wholeFrame: Bool = false) {
        self.maxPixelSize = maxPixelSize
        self.draft = draft
        self.wholeFrame = wholeFrame
    }
}

/// Builds the Core Image graph that turns a file and its develop settings into the
/// developed picture. The stages run in a fixed order: decode (with white balance,
/// exposure and noise reduction), highlights and shadows, colour table (whites,
/// blacks, contrast, curves, HSL, vibrance, saturation), local adjustments,
/// sharpening, geometry. Nothing is computed here: rendering the graph does the work.
public enum DevelopPipeline {
    /// The size of the picture `options` asks for.
    public static func outputSize(source: RenderSource, settings: DevelopSettings, options: RenderOptions) -> CGSize {
        let full = fullSize(source: source, settings: settings, options: options)
        let scale = scale(source: source, settings: settings, options: options)
        return pixelSize(full, scale: scale)
    }

    private static func pixelSize(_ size: CGSize, scale: Double) -> CGSize {
        guard scale > 0 else { return .zero }
        return CGSize(width: max(1, (size.width * scale).rounded()), height: max(1, (size.height * scale).rounded()))
    }

    static func fullSize(source: RenderSource, settings: DevelopSettings, options: RenderOptions) -> CGSize {
        guard let crop = settings.crop else { return source.size }
        return options.wholeFrame ? crop.frameSize(for: source.size) : crop.outputSize(for: source.size)
    }

    /// The share of its full size the source is decoded at.
    static func scale(source: RenderSource, settings: DevelopSettings, options: RenderOptions) -> Double {
        guard let maxPixelSize = options.maxPixelSize else { return 1 }
        let full = fullSize(source: source, settings: settings, options: options)
        let longEdge = max(full.width, full.height)
        guard longEdge > 0 else { return 1 }
        return min(1, Double(maxPixelSize) / longEdge)
    }

    /// The whole graph. Nil if the file cannot be read.
    public static func image(source: RenderSource, settings: DevelopSettings, options: RenderOptions = RenderOptions())
        -> CIImage?
    {
        let scale = scale(source: source, settings: settings, options: options)
        guard let decoded = decode(source: source, settings: settings, scale: scale, draft: options.draft) else {
            return nil
        }
        return try? finish(decoded, source: source, settings: settings, scale: scale, options: options)
    }

    // MARK: Stage 1: decoding

    /// What of the settings changes the decoded picture. A session that keeps the
    /// decoded picture decodes again only when this changes.
    struct DecodeKey: Equatable, Sendable {
        var scale: Double
        var draft: Bool
        var exposure = 0.0
        var whiteBalance: DevelopSettings.WhiteBalance?
        var noiseReduction = 0.0
        var colorNoiseReduction = 0.0

        init(source: RenderSource, settings: DevelopSettings, scale: Double, draft: Bool) {
            self.scale = scale
            self.draft = draft
            // Only a RAW takes these while it is decoded. Other files get them as
            // filters afterwards, see `adjustRaster`.
            if source.isRaw {
                exposure = settings.tone.exposure
                whiteBalance = settings.whiteBalance
                if source.decoderReducesNoise { noiseReduction = settings.detail.noiseReduction }
                if source.decoderReducesColorNoise { colorNoiseReduction = settings.detail.colorNoiseReduction }
            }
        }
    }

    /// The picture upright at `scale`, in linear light.
    static func decode(source: RenderSource, settings: DevelopSettings, scale: Double, draft: Bool) -> CIImage? {
        if source.isRaw {
            return decodeRaw(source: source, settings: settings, scale: scale, draft: draft)
        }
        if scale >= 1 {
            return CIImage(contentsOf: source.url, options: [.applyOrientationProperty: true])
        }
        // ImageIO scales while it decodes, which is much quicker than decoding every
        // pixel and scaling afterwards.
        guard let file = CGImageSourceCreateWithURL(source.url as CFURL, nil) else { return nil }
        let longEdge = Int((max(source.size.width, source.size.height) * scale).rounded(.up))
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(longEdge, 1),
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(file, 0, options as CFDictionary).map { CIImage(cgImage: $0) }
    }

    /// A fractional side from CIRAWFilter can leave a partly transparent or dark
    /// last row even on a uniform linear DNG. The scales that give two integral
    /// sides are multiples of 1 / gcd(width, height). For 3:2, decode 1026 × 684
    /// for a 1024 × 683 result. Respect the decoder's 1% minimum.
    static func linearDecodeScale(_ size: CGSize, minimum: Double) -> Double {
        guard var a = Int(exactly: size.width), var b = Int(exactly: size.height), a > 0, b > 0 else { return 1 }
        while b != 0 { (a, b) = (b, a % b) }
        // Coprime dimensions can force a full decode even for a thumbnail.
        // Bound each side to twice the request, allowing enough room for an
        // interior sample and two edge samples even on a narrow panorama.
        let exact = (minimum * Double(a)).rounded(.up) / Double(a)
        let limit = max(2 * minimum, 3 / min(size.width, size.height))
        return min(1, exact, limit)
    }

    /// Keep the grid anchored to the entire uncropped frame, including the
    /// fractional coverage on the stored image's top and right after orientation.
    private static func resizeLinearDNG(
        _ image: CIImage, source: CGSize, orientation: CGImagePropertyOrientation, decoderScale: Double, scale: Double
    ) -> CIImage {
        let target = pixelSize(source, scale: scale)
        let extent = image.extent
        // Use the decoder's precision so a side like 683.0000000000001 is integral.
        let width = CGFloat(Float(source.width * decoderScale))
        let height = CGFloat(Float(source.height * decoderScale))
        if extent.size == target && width == target.width && height == target.height { return image }

        let corner = ExifOrientation.shown(CGPoint(x: 1, y: 0), orientation: Int(orientation.rawValue))
        let x = corner.x == 1 ? extent.minX : extent.maxX - width
        let y = corner.y == 0 ? extent.minY : extent.maxY - height
        let frame = CGRect(x: x, y: y, width: width, height: height)
        // A fractional decode can darken even the first and last complete
        // samples. Extend the next ones, keeping the transform on the full frame.
        let complete = CGRect(x: ceil(x), y: ceil(y), width: floor(width), height: floor(height))
        let valid = frame == complete ? frame : complete.insetBy(dx: 1, dy: 1)
        let transform = CGAffineTransform(translationX: -x, y: -y)
            .concatenating(CGAffineTransform(scaleX: target.width / width, y: target.height / height))
        return image.clamped(to: valid.intersection(extent))
            .transformed(by: transform, highQualityDownsample: true)
            .cropped(to: CGRect(origin: .zero, size: target))
    }

    private static func decodeRaw(source: RenderSource, settings: DevelopSettings, scale: Double, draft: Bool) -> CIImage? {
        guard scale > 0, let raw = RenderSource.rawFilter(for: source.url, dng: source.dng) else { return nil }
        if let orientation = source.cameraOrientation { raw.orientation = orientation }
        let resizeLinear = source.isLinearRaw && scale < 1
        let minimum = max(scale, 0.01)
        let decoderScale = resizeLinear ? linearDecodeScale(source.size, minimum: minimum) : minimum
        raw.scaleFactor = Float(decoderScale)
        raw.isDraftModeEnabled = draft && scale < 1
        raw.exposure = Float(settings.tone.exposure)
        if source.isRendered {
            // A finished picture: no tone curve on top, and strong colours stay as they are.
            raw.boostAmount = 0
            raw.isGamutMappingEnabled = false
        }
        if let whiteBalance = settings.whiteBalance {
            raw.neutralTemperature = Float(whiteBalance.temperature)
            raw.neutralTint = Float(whiteBalance.tint)
        }
        let detail = settings.detail
        if raw.isLuminanceNoiseReductionSupported {
            if detail.noiseReduction > 0 {
                raw.luminanceNoiseReductionAmount = Float(detail.noiseReduction / 100)
            } else if source.isLinearRaw {
                // Denoised by the developer that wrote it; doing it again costs detail.
                raw.luminanceNoiseReductionAmount = 0
            }
        }
        if raw.isColorNoiseReductionSupported {
            if detail.colorNoiseReduction > 0 {
                raw.colorNoiseReductionAmount = Float(detail.colorNoiseReduction / 100)
            } else if source.isLinearRaw {
                raw.colorNoiseReductionAmount = 0
            }
        }
        guard let image = raw.outputImage else { return nil }
        if resizeLinear {
            return resizeLinearDNG(
                image, source: source.size, orientation: raw.orientation, decoderScale: decoderScale, scale: scale)
        }
        guard scale < decoderScale else { return image }
        // Below the decoder's minimum, shrink the entire frame before applying
        // masks and crop. The final rounding correction only trims excess pixels.
        let factor = scale / decoderScale
        return image.transformed(by: CGAffineTransform(scaleX: factor, y: factor), highQualityDownsample: true)
    }

    // MARK: Stages 4 to 8

    /// Everything after decoding.
    static func finish(
        _ decoded: CIImage, source: RenderSource, settings: DevelopSettings, scale: Double, options: RenderOptions,
        maskPreviewID: UUID? = nil, maskDisplay: MaskDisplay = .grayscale
    ) throws -> CIImage {
        var image = decoded
        if !source.isRaw {
            image = adjustRaster(image, source: source, settings: settings)
        } else if !source.decoderReducesNoise {
            // A linear DNG: the decoder leaves its noise alone, so the control would do nothing.
            image = denoised(image, amount: settings.detail.noiseReduction)
        }
        image = highlightsAndShadows(image, tone: settings.tone, scale: scale)
        image = graded(image, grade: ColorGrade(settings), draft: options.draft)
        let color = image
        let base = mixed(color, with: settings.monochrome, draft: options.draft)
        let preview = settings.masks.first { $0.id == maskPreviewID }
        image = base
        // Only earlier masks can be operands, so chains need one pass and cannot cycle.
        var needed = Set<UUID>()
        for mask in settings.masks.reversed() where mask.id == maskPreviewID || needed.contains(mask.id)
            || (preview == nil && !mask.isNeutral)
        {
            if let other = mask.selection.other { needed.insert(other) }
        }
        var previous: [UUID: CIImage] = [:]
        for mask in settings.masks {
            let showing = preview?.id == mask.id
            let applying = preview == nil && !mask.isNeutral
            guard showing || applying || needed.contains(mask.id) else { continue }
            if showing && maskDisplay == .sample {
                image = mask.selection.source == .hue ? color :
                    selectionInput(mask.selection, base: base, color: color, scale: scale)
                        .applyingFilter("CISRGBToneCurveToLinear")
                break
            }
            guard let weights = try maskImage(
                for: mask, base: base, color: color, source: source, scale: scale, previous: previous)
            else {
                if showing && maskDisplay != .overlay { image = CIImage(color: .black).cropped(to: base.extent) }
                continue
            }
            if needed.contains(mask.id) { previous[mask.id] = weights }
            if showing {
                if maskDisplay == .overlay {
                    let highlight = CIImage(color: CIColor(red: 1, green: 0, blue: 0.52)).cropped(to: base.extent)
                    image = blend(highlight, over: base, weights: scaledMask(weights, by: 0.65))
                } else {
                    image = weights.applyingFilter("CISRGBToneCurveToLinear")
                }
                break
            }
            if applying {
                image = local(image, mask: mask, weights: weights, color: color, draft: options.draft)
            }
        }
        if preview == nil { image = sharpened(image, detail: settings.detail, scale: scale) }
        if let crop = settings.crop {
            // The frame as the picture's size and the scale give it. The decoder rounds
            // the size of a scaled-down picture up, and a crop measured on what it
            // delivers came out a pixel larger than `outputSize` (2049 for 2048).
            let frame = crop.normalized.frameSize(for: source.size)
            image = geometry(
                image, crop: crop, wholeFrame: options.wholeFrame,
                frame: CGSize(width: frame.width * scale, height: frame.height * scale),
                clampEdges: source.isLinearRaw && scale < 1)
        }
        // Without a crop the decoder's rounding shows directly; cut it off.
        let size = outputSize(source: source, settings: settings, options: options)
        let extent = image.extent
        if extent.width > size.width || extent.height > size.height {
            image = image.cropped(
                to: CGRect(
                    origin: extent.origin,
                    size: CGSize(width: min(extent.width, size.width), height: min(extent.height, size.height))))
        }
        return image
    }

    /// White balance, exposure and noise reduction for a file the RAW decoder did not
    /// handle. The white balance is a shift from the one the file has baked in.
    private static func adjustRaster(_ input: CIImage, source: RenderSource, settings: DevelopSettings) -> CIImage {
        var image = denoised(input, amount: settings.detail.noiseReduction)
        if let whiteBalance = settings.whiteBalance {
            let daylight = DevelopSettings.WhiteBalance.daylight
            let bakedTemperature = whiteBalance.asShotTemperature ?? daylight
            let bakedTint = whiteBalance.asShotTint ?? 0
            let filter = CIFilter.temperatureAndTint()
            filter.inputImage = image
            // Calling the light bluer than it was makes the picture warmer, exactly as
            // a higher temperature does in the RAW decoder.
            filter.neutral = CIVector(
                x: daylight * whiteBalance.temperature / max(bakedTemperature, 1), y: whiteBalance.tint - bakedTint)
            filter.targetNeutral = CIVector(x: daylight, y: 0)
            image = filter.outputImage ?? image
        }
        if settings.tone.exposure != 0 {
            let filter = CIFilter.exposureAdjust()
            filter.inputImage = image
            filter.ev = Float(settings.tone.exposure)
            image = filter.outputImage ?? image
        }
        return image
    }

    /// Noise reduction for a picture the RAW decoder did not denoise, 0 to 100.
    private static func denoised(_ input: CIImage, amount: Double) -> CIImage {
        guard amount > 0 else { return input }
        let filter = CIFilter.noiseReduction()
        filter.inputImage = input
        filter.noiseLevel = Float(amount / 100 * 0.08)
        filter.sharpness = 0.4
        return filter.outputImage?.cropped(to: input.extent) ?? input
    }

    /// A local operator: it looks at the surroundings of a pixel, so lifting shadows
    /// keeps the contrast inside them. It can only darken highlights; lifting them is
    /// part of the colour table.
    private static func highlightsAndShadows(_ input: CIImage, tone: DevelopSettings.Tone, scale: Double) -> CIImage {
        let darkening = min(tone.highlights, 0)
        guard tone.shadows != 0 || darkening != 0 else { return input }
        let filter = CIFilter.highlightShadowAdjust()
        filter.inputImage = input
        filter.shadowAmount = Float(tone.shadows / 100 * 0.9)
        filter.highlightAmount = Float(1 + darkening / 100 * 0.7)
        filter.radius = Float(max(12 * scale, 1))
        return filter.outputImage?.cropped(to: input.extent) ?? input
    }

    static func graded(_ input: CIImage, grade: ColorGrade, draft: Bool) -> CIImage {
        guard !grade.isNeutral else { return input }
        let dimension = draft ? 32 : 64
        let filter = CIFilter.colorCubeWithColorSpace()
        filter.inputImage = input
        filter.cubeDimension = Float(dimension)
        filter.cubeData = CubeCache.shared.data(for: grade, dimension: dimension)
        filter.colorSpace = RenderEngine.displayP3
        return filter.outputImage ?? input
    }

    private static func sharpened(_ input: CIImage, detail: DevelopSettings.Detail, scale: Double) -> CIImage {
        guard detail.sharpenAmount > 0 else { return input }
        let filter = CIFilter.sharpenLuminance()
        filter.inputImage = input
        filter.sharpness = Float(detail.sharpenAmount / 100 * 2)
        // The radius is meant in pixels of the full picture.
        filter.radius = Float(max(detail.sharpenRadius * 1.7 * scale, 0.1))
        return filter.outputImage?.cropped(to: input.extent) ?? input
    }

    // MARK: Stage 6: local adjustments

    private static func local(
        _ input: CIImage, mask: DevelopSettings.LocalAdjustment, weights: CIImage, color: CIImage, draft: Bool
    ) -> CIImage {
        let source: CIImage
        if let fill = mask.effect.fill {
            let paint = CIColor(red: fill.red, green: fill.green, blue: fill.blue, colorSpace: RenderEngine.sRGB)
            source = CIImage(color: paint ?? .black).cropped(to: input.extent)
        } else {
            source = mask.effect.restoreColor ? color : input
        }
        var adjusted = mixed(source, with: mask.effect.mix, draft: draft)
        if mask.warmth != 0 {
            let filter = CIFilter.temperatureAndTint()
            filter.inputImage = adjusted
            filter.neutral = CIVector(x: DevelopSettings.WhiteBalance.daylight * (1 + mask.warmth / 100 * 0.5), y: 0)
            filter.targetNeutral = CIVector(x: DevelopSettings.WhiteBalance.daylight, y: 0)
            adjusted = filter.outputImage ?? adjusted
        }
        if mask.exposure != 0 {
            let filter = CIFilter.exposureAdjust()
            filter.inputImage = adjusted
            filter.ev = Float(mask.exposure)
            adjusted = filter.outputImage ?? adjusted
        }
        var grade = ColorGrade(contrast: mask.contrast, saturation: mask.saturation)
        grade.curve = mask.effect.curve
        adjusted = graded(adjusted, grade: grade, draft: draft)

        let foreground = blended(adjusted, over: input, mode: mask.effect.blend)
        let amount = max(0, min(mask.effect.opacity, 100)) / 100
        return blend(foreground, over: input, weights: amount == 1 ? weights : scaledMask(weights, by: amount))
    }

    private static func blend(_ adjusted: CIImage, over input: CIImage, weights: CIImage) -> CIImage {
        let blend = CIFilter.blendWithMask()
        blend.inputImage = adjusted
        blend.backgroundImage = input
        blend.maskImage = weights
        return blend.outputImage?.cropped(to: input.extent) ?? input
    }

    /// Rec. 709 luminance in the linear sRGB working space, mapped to a visible
    /// grey before intersection. Clamp only the mask, preserving headroom in the photo.
    static func luminosityMask(
        _ base: CIImage, tones: DevelopSettings.LocalAdjustment.Tones, level: Int
    ) -> CIImage {
        tonalSeries(greyChannel(base), tones: tones, level: level)
    }

    static func tonalSeries(
        _ lights: CIImage, tones: DevelopSettings.LocalAdjustment.Tones, level: Int
    ) -> CIImage {
        // Repeated self-intersection squares the weight at each step. One
        // power avoids growing a graph of duplicate multiply operations.
        func narrow(_ selection: CIImage) -> CIImage {
            guard level > 1 else { return selection }
            return selection.applyingFilter("CIGammaAdjust", parameters: ["inputPower": 1 << (level - 1)])
        }
        switch tones {
        case .lights: return narrow(lights)
        case .darks: return narrow(lights.applyingFilter("CIColorInvert"))
        case .midtones:
            // Subtract lights, then darks, from a full selection.
            let outsideLights = narrow(lights).applyingFilter("CIColorInvert")
            let outsideDarks = narrow(lights.applyingFilter("CIColorInvert")).applyingFilter("CIColorInvert")
            return outsideLights.applyingFilter("CIMultiplyCompositing", parameters: [
                kCIInputBackgroundImageKey: outsideDarks
            ])
        }
    }

    /// White where the adjustment applies fully, black where it does not.
    /// Missing automatic selections stay empty even when inverted.
    private static func maskImage(
        for mask: DevelopSettings.LocalAdjustment, base: CIImage, color: CIImage, source: RenderSource,
        scale: Double, previous: [UUID: CIImage]
    ) throws -> CIImage? {
        let extent = base.extent
        // The settings count from the top left, Core Image from the bottom left.
        func point(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: extent.minX + x * extent.width, y: extent.maxY - y * extent.height)
        }
        let selection = mask.selection
        func tonal() -> CIImage {
            shaped(selectionInput(selection, base: base, color: color, scale: scale), mask: mask)
        }
        var image: CIImage?
        switch mask.kind {
        case .linear:
            let filter = CIFilter.linearGradient()
            filter.point0 = point(mask.x1, mask.y1)
            filter.point1 = point(mask.x2, mask.y2)
            filter.color0 = .white
            filter.color1 = .black
            image = filter.outputImage
        case .radial:
            // A circle of radius 1, stretched to the two radii and moved to its place.
            let filter = CIFilter.radialGradient()
            filter.center = .zero
            filter.radius0 = Float(1 - min(max(mask.feather, 0), 100) / 100 * 0.99)
            filter.radius1 = 1
            filter.color0 = .white
            filter.color1 = .black
            let centre = point(mask.x1, mask.y1)
            let transform = CGAffineTransform(translationX: centre.x, y: centre.y)
                .scaledBy(x: max(mask.x2 * extent.width, 1), y: max(mask.y2 * extent.height, 1))
            image = filter.outputImage?.transformed(by: transform)
        case .subject, .sky:
            let detected = mask.kind == .sky
                ? try SkyMask.shared.mask(for: source)
                : SubjectMask.shared.mask(for: source.url)
            guard let detected, detected.extent.width > 0, detected.extent.height > 0 else { return nil }
            var scaled = detected.transformed(
                by: CGAffineTransform(
                    scaleX: extent.width / detected.extent.width, y: extent.height / detected.extent.height
                ).concatenating(CGAffineTransform(translationX: extent.minX, y: extent.minY)))
            // Keep the feather proportional to the frame at any resolution.
            let radius = min(max(mask.feather, 0), 100) / 100 * 0.003 * max(extent.width, extent.height)
            if radius >= 0.5 {
                let blur = CIFilter.gaussianBlur()
                blur.inputImage = scaled.clampedToExtent()
                blur.radius = Float(radius)
                scaled = blur.outputImage ?? scaled
            }
            image = scaled
        case .luminosity:
            image = tonal()
        case .brush:
            image = BrushMask.image(strokes: mask.strokes, feather: mask.feather, extent: extent)
                ?? CIImage(color: .black)
        }
        guard var result = image?.cropped(to: extent) else { return nil }
        if mask.kind == .linear || mask.kind == .radial {
            result = gradient(result, selection)
        }
        if mask.kind != .luminosity && selection.constrain {
            result = combined(result, tonal(), by: .intersect)
        }
        if let id = selection.other {
            guard let other = previous[id] else { return nil }
            result = combined(result, other, by: selection.combine)
        }
        if selection.gain != 1 {
            result = scaledMask(result, by: min(8, max(0, selection.gain)))
        }
        if selection.blur > 0 {
            result = result.clampedToExtent().applyingGaussianBlur(sigma: min(100, selection.blur) * scale)
                .cropped(to: extent)
        }
        if mask.invert {
            let filter = CIFilter.colorInvert()
            filter.inputImage = result
            result = filter.outputImage?.cropped(to: extent) ?? result
        }
        return result.cropped(to: extent)
    }

    // MARK: Stage 8: geometry

    /// Turns, straightens and crops. The result has its origin at zero.
    /// `frame` is the size of the whole frame after turning and straightening, as the
    /// render's scale gives it; nil measures it on `input`.
    static func geometry(
        _ input: CIImage, crop: DevelopSettings.Crop, wholeFrame: Bool, frame: CGSize? = nil, clampEdges: Bool = false
    ) -> CIImage {
        let crop = crop.normalized
        var image = input
        // Core Image counts angles counter-clockwise.
        if crop.turns != 0 {
            image = image.transformed(by: CGAffineTransform(rotationAngle: -Double(crop.turns) * .pi / 2))
        }
        let turned = image.extent
        if crop.angle != 0 {
            let centre = CGPoint(x: turned.midX, y: turned.midY)
            let rotation = CGAffineTransform(translationX: centre.x, y: centre.y)
                .rotated(by: -crop.angle * .pi / 180)
                .translatedBy(x: -centre.x, y: -centre.y)
            // Rounding the straightened crop can put a corner just outside the image.
            if clampEdges { image = image.clampedToExtent() }
            image = image.transformed(by: rotation)
        }
        // The frame keeps the picture's proportions and sits in its middle.
        var frameSize = turned.size
        if let frame {
            frameSize = frame
        } else if crop.angle != 0 {
            let unturned = crop.turns % 2 == 0 ? turned.size : CGSize(width: turned.height, height: turned.width)
            frameSize = crop.frameSize(for: unturned)
        }
        let frameRect = CGRect(
            x: turned.midX - frameSize.width / 2, y: turned.midY - frameSize.height / 2,
            width: frameSize.width, height: frameSize.height)
        var rect = frameRect
        if !wholeFrame {
            rect = CGRect(
                x: frameRect.minX + crop.x * frameRect.width,
                y: frameRect.maxY - (crop.y + crop.h) * frameRect.height,
                width: crop.w * frameRect.width, height: crop.h * frameRect.height)
        }
        rect = CGRect(
            x: rect.minX.rounded(), y: rect.minY.rounded(),
            width: max(rect.width.rounded(), 1), height: max(rect.height.rounded(), 1))
        if crop.angle == 0 {
            // A frame from outside can lie half a pixel off the picture; keep the
            // rectangle on it, or the result loses a row.
            rect.origin.x = max(min(rect.minX, turned.maxX - rect.width), turned.minX)
            rect.origin.y = max(min(rect.minY, turned.maxY - rect.height), turned.minY)
        }
        return image.cropped(to: rect).transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
    }
}

/// Keeps the colour tables made last, so a render with the same colour settings (a
/// second size of the same picture, a change of exposure) does not build its table again.
final class CubeCache: @unchecked Sendable {
    static let shared = CubeCache()

    private struct Key: Equatable {
        var grade: ColorGrade
        var dimension: Int
    }

    private let lock = NSLock()
    private var entries: [(key: Key, data: Data)] = []

    func data(for grade: ColorGrade, dimension: Int) -> Data {
        let key = Key(grade: grade, dimension: dimension)
        lock.lock()
        if let hit = entries.first(where: { $0.key == key }) {
            lock.unlock()
            return hit.data
        }
        lock.unlock()
        let data = ColorCube.data(for: grade, dimension: dimension)
        lock.lock()
        entries.insert((key, data), at: 0)
        if entries.count > 6 { entries.removeLast() }
        lock.unlock()
        return data
    }
}
