import CoreImage
import CoreImage.CIFilterBuiltins
import FolioCore
import Foundation
import ImageIO

/// Return the upright, uncropped linear frame. The session can reuse it
/// until the key changes. Post-decode adjustments never enter this contract.
protocol RawDecoding: Sendable {
    func decode(_ source: RenderSource, key: DevelopPipeline.DecodeKey) -> CIImage?
}

struct CoreImageRawDecoder: RawDecoding {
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
        let target = DevelopPipeline.pixelSize(source, scale: scale)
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

    func decode(_ source: RenderSource, key: DevelopPipeline.DecodeKey) -> CIImage? {
        let scale = key.scale
        guard scale > 0, let raw = RenderSource.rawFilter(for: source.url, dng: source.dng) else { return nil }
        if let orientation = source.cameraOrientation { raw.orientation = orientation }
        let resizeLinear = source.isLinearRaw && scale < 1
        let minimum = max(scale, 0.01)
        let decoderScale = resizeLinear ? Self.linearDecodeScale(source.size, minimum: minimum) : minimum
        raw.scaleFactor = Float(decoderScale)
        raw.isDraftModeEnabled = key.draft && scale < 1
        raw.exposure = Float(key.exposure)
        if source.isRendered {
            // A finished picture: no tone curve on top, and strong colours stay as they are.
            raw.boostAmount = 0
            raw.isGamutMappingEnabled = false
        }
        if let whiteBalance = key.whiteBalance {
            raw.neutralTemperature = Float(whiteBalance.temperature)
            raw.neutralTint = Float(whiteBalance.tint)
        }
        if raw.isLuminanceNoiseReductionSupported {
            if key.noiseReduction > 0 {
                raw.luminanceNoiseReductionAmount = Float(key.noiseReduction / 100)
            } else if source.isLinearRaw {
                // Denoised by the developer that wrote it; doing it again costs detail.
                raw.luminanceNoiseReductionAmount = 0
            }
        }
        if raw.isColorNoiseReductionSupported {
            if key.colorNoiseReduction > 0 {
                raw.colorNoiseReductionAmount = Float(key.colorNoiseReduction / 100)
            } else if source.isLinearRaw {
                raw.colorNoiseReductionAmount = 0
            }
        }
        guard let image = raw.outputImage else { return nil }
        if resizeLinear {
            return Self.resizeLinearDNG(
                image, source: source.size, orientation: raw.orientation, decoderScale: decoderScale, scale: scale)
        }
        guard scale < decoderScale else { return image }
        // Below the decoder's minimum, shrink the entire frame before applying
        // masks and crop. The final rounding correction only trims excess pixels.
        let factor = scale / decoderScale
        return image.transformed(by: CGAffineTransform(scaleX: factor, y: factor), highQualityDownsample: true)
    }
}
