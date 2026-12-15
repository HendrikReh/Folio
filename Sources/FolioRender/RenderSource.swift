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
    /// Which way up the RAW decoder has to show the file if its tag does not say, see
    /// `CameraOrientation`.
    let cameraOrientation: CGImagePropertyOrientation?

    /// Nil if the file cannot be read as an image.
    public init?(url: URL, isStandIn: Bool = false) {
        self.url = url
        self.isStandIn = isStandIn
        let cameraOrientation = CameraOrientation.read(from: url)
        self.cameraOrientation = cameraOrientation
        let raw = SupportedFormats.isRaw(url) ? CIRAWFilter(imageURL: url) : nil
        if let cameraOrientation { raw?.orientation = cameraOrientation }
        if let raw, let image = raw.outputImage {
            isRaw = true
            size = image.extent.size
            asShot = DevelopSettings.WhiteBalance(
                temperature: Double(raw.neutralTemperature), tint: Double(raw.neutralTint))
            let kind = RenderSource.dngKind(url)
            isLinearRaw = kind.linear
            isRendered = kind.rendered
            decoderReducesNoise = raw.isLuminanceNoiseReductionSupported
            decoderReducesColorNoise = raw.isColorNoiseReductionSupported
            return
        }
        guard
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

    /// The white balance the controls show before the user changes it.
    public var startingWhiteBalance: DevelopSettings.WhiteBalance {
        asShot ?? DevelopSettings.WhiteBalance(temperature: DevelopSettings.WhiteBalance.daylight, tint: 0)
    }

    /// True if `url` is a DNG that holds a finished picture, see `isRendered`.
    public static func holdsRenderedPicture(_ url: URL) -> Bool {
        dngKind(url).rendered
    }

    /// A DNG says in its tags what its pixels are. TIFF tag 34892 as the photometric
    /// interpretation is "linear raw", a picture that needs no demosaicing any more.
    /// The DNG tag ColorimetricReference is 1 when the colours are those of a
    /// finished picture ("output-referred") and not of the scene the camera saw.
    private static func dngKind(_ url: URL) -> (linear: Bool, rendered: Bool) {
        guard url.pathExtension.lowercased() == "dng",
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return (false, false) }
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let dng = properties[kCGImagePropertyDNGDictionary] as? [CFString: Any]
        let linear = (tiff?[kCGImagePropertyTIFFPhotometricInterpretation] as? Int) == 34892
        let reference = (dng?[kCGImagePropertyDNGColorimetricReference] as? NSNumber)?.intValue
        return (linear, linear && reference == 1)
    }
}
