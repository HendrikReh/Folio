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
    /// The picture's size, upright.
    public let size: CGSize
    /// The white balance the camera set, for a RAW.
    public let asShot: DevelopSettings.WhiteBalance?
    /// True if the file stands in for a RAW and has the camera's white balance and
    /// tone baked in: a smart preview.
    public let isStandIn: Bool

    /// Nil if the file cannot be read as an image.
    public init?(url: URL, isStandIn: Bool = false) {
        self.url = url
        self.isStandIn = isStandIn
        if SupportedFormats.isRaw(url), let raw = CIRAWFilter(imageURL: url), let image = raw.outputImage {
            isRaw = true
            size = image.extent.size
            asShot = DevelopSettings.WhiteBalance(
                temperature: Double(raw.neutralTemperature), tint: Double(raw.neutralTint))
            isLinearRaw = RenderSource.isLinearRaw(url)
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
        asShot = nil
        size = (5...8).contains(orientation) ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }

    /// The white balance the controls show before the user changes it.
    public var startingWhiteBalance: DevelopSettings.WhiteBalance {
        asShot ?? DevelopSettings.WhiteBalance(temperature: DevelopSettings.WhiteBalance.daylight, tint: 0)
    }

    /// A DNG says in its TIFF tags how its pixels are stored: 34892 is "linear raw",
    /// a picture that needs no demosaicing any more.
    private static func isLinearRaw(_ url: URL) -> Bool {
        guard url.pathExtension.lowercased() == "dng",
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        else { return false }
        return (tiff[kCGImagePropertyTIFFPhotometricInterpretation] as? Int) == 34892
    }
}
