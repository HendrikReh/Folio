import CoreGraphics
import CoreImage
import FolioCore
import Foundation
import ImageIO

/// A file the develop pipeline reads: the original, or a smart preview standing in for
/// one that is not connected. Reading the facts kept here opens the file once.
public struct RenderSource: Sendable, Equatable {
    public let url: URL
    /// True if the file goes through the RAW decoder.
    public let isRaw: Bool
    /// A RAW that is demosaiced and denoised already, like the DNGs DxO PureRAW writes.
    public let isLinearRaw: Bool
    /// A DNG that holds a finished picture and not what a sensor saw, like the ones
    /// Folio exports. The decoder must not give it the contrast and the taming of
    /// strong colours it gives a camera's data.
    public let isRendered: Bool
    /// True if the RAW decoder takes noise out of this file's brightness. For a file it
    /// does not, the pipeline does it afterwards, as for a JPEG.
    public let decoderReducesNoise: Bool
    /// True if the RAW decoder takes colour noise out of this file.
    public let decoderReducesColorNoise: Bool
    /// The picture's size, upright.
    public let size: CGSize
    /// The white balance the camera set, for a RAW.
    public let asShot: DevelopSettings.WhiteBalance?
    /// True if the file stands in for a RAW and has the camera's white balance and
    /// tone baked in: a smart preview.
    public let isStandIn: Bool
    /// DNG fields that ImageIO may leave out of its metadata dictionaries.
    package let dng: DNGInput?
    /// Which way up the RAW decoder has to show the file if its tag does not say, see
    /// `CameraOrientation`.
    let cameraOrientation: CGImagePropertyOrientation?

    /// Nil if the file cannot be read as an image.
    public init?(url: URL, isStandIn: Bool = false) {
        do {
            try self.init(validating: url, isStandIn: isStandIn)
        } catch { return nil }
    }

    package init?(validating url: URL, isStandIn: Bool) throws {
        let dng = try DNGInput.read(url)
        self.dng = dng
        self.url = url
        self.isStandIn = isStandIn
        let cameraOrientation = CameraOrientation.read(from: url)
        self.cameraOrientation = cameraOrientation
        let raw = (dng != nil || SupportedFormats.isRaw(url)) ? Self.rawFilter(for: url, dng: dng) : nil
        if let cameraOrientation { raw?.orientation = cameraOrientation }
        if let raw, let image = raw.outputImage {
            isRaw = true
            size = image.extent.size
            asShot = DevelopSettings.WhiteBalance(
                temperature: Double(raw.neutralTemperature), tint: Double(raw.neutralTint))
            isLinearRaw = dng?.linear ?? false
            isRendered = dng?.rendered ?? false
            decoderReducesNoise = raw.isLuminanceNoiseReductionSupported
            decoderReducesColorNoise = raw.isColorNoiseReductionSupported
            return
        }
        guard dng == nil,
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        isRaw = false
        isLinearRaw = false
        isRendered = false
        decoderReducesNoise = false
        decoderReducesColorNoise = false
        asShot = nil
        size = (5...8).contains(orientation) ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }

    /// The RAW decoder for `url`, with the exposure a DNG asks for.
    static func rawFilter(for url: URL, dng: DNGInput?) -> CIRAWFilter? {
        let raw = plainRawFilter(for: url, dng: dng)
        if let raw, let exposure = missingExposure(of: dng, in: raw) { raw.baselineExposure = exposure }
        return raw
    }

    /// The `BaselineExposure` of a DNG with sensor data if macOS (27.3) gives it clearly less.
    ///
    /// For a camera it knows, macOS goes by an exposure of its own and ignores the one in the
    /// file. The two are about the same unless the camera exposed less on purpose, like a
    /// Canon with Highlight Tone Priority: the file then asks for a stop more. In the Canon's
    /// own RAW macOS sees to that itself. Up to half a stop counts as the two makers' views of
    /// the same camera. For linear DNGs macOS goes by the file.
    private static func missingExposure(of dng: DNGInput?, in raw: CIRAWFilter) -> Float? {
        guard let dng, !dng.linear, let asked = dng.baselineExposure.map(Float.init),
            asked > raw.baselineExposure + 0.5
        else { return nil }
        return asked
    }

    /// True if `url` is a DNG that asks for more exposure than macOS gives it. The pipeline
    /// sees to that; ImageIO shows such a file too dark and cannot be told.
    public static func needsMoreExposure(_ url: URL) -> Bool {
        guard let dng = try? DNGInput.read(url), let raw = plainRawFilter(for: url, dng: dng) else { return false }
        return missingExposure(of: dng, in: raw) != nil
    }

    /// Core Image dispatches by filename. For a DNG called .tif it can return
    /// IFD0's thumbnail, even though ImageIO identifies the file as a DNG.
    private static func plainRawFilter(for url: URL, dng: DNGInput?) -> CIRAWFilter? {
        if let data = dng?.paddedData {
            return CIRAWFilter(imageData: data, identifierHint: "com.adobe.raw-image")
        }
        switch url.pathExtension.lowercased() {
        case "tif", "tiff":
            guard let data = try? Data(contentsOf: url, options: .alwaysMapped) else { return nil }
            return CIRAWFilter(imageData: data, identifierHint: "com.adobe.raw-image")
        default:
            return CIRAWFilter(imageURL: url)
        }
    }

    /// The white balance the controls show before the user changes it.
    public var startingWhiteBalance: DevelopSettings.WhiteBalance {
        asShot ?? DevelopSettings.WhiteBalance(temperature: DevelopSettings.WhiteBalance.daylight, tint: 0)
    }

    /// True if `url` is a DNG that holds a finished picture, see `isRendered`.
    public static func holdsRenderedPicture(_ url: URL) -> Bool {
        (try? DNGInput.read(url))?.rendered == true
    }
}
