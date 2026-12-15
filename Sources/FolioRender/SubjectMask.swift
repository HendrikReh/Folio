import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import Vision

/// Finds the subject in the foreground of a picture, for the mask kind "subject".
/// Looking for it takes a moment, so the last results are kept.
public final class SubjectMask: @unchecked Sendable {
    public static let shared = SubjectMask()

    /// The long edge the picture is looked at with. The mask is scaled to the picture.
    static let analysisSize = 1536
    private static let capacity = 12

    private let lock = NSLock()
    private var masks: [String: CIImage?] = [:]
    private var order: [String] = []

    public init() {}

    /// White on the subject, black around it, upright like the picture and with its
    /// origin at zero. Nil if the picture has no subject that stands out.
    public func mask(for url: URL) -> CIImage? {
        let key = Self.key(for: url)
        lock.lock()
        if let known = masks[key] {
            lock.unlock()
            return known
        }
        lock.unlock()
        // Two renders may look at the same picture at once; the second result wins.
        let found = Self.find(in: url)
        remember(found, key: key)
        return found
    }

    /// Sets the mask of a file by hand. Tests use it instead of the detector.
    public func set(_ mask: CIImage?, for url: URL) {
        remember(mask, key: Self.key(for: url))
    }

    private func remember(_ mask: CIImage?, key: String) {
        lock.lock()
        defer { lock.unlock() }
        if masks.updateValue(mask, forKey: key) == nil { order.append(key) }
        while order.count > Self.capacity {
            masks.removeValue(forKey: order.removeFirst())
        }
    }

    /// A file that changed is looked at again.
    private static func key(for url: URL) -> String {
        let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        return "\(url.path)|\(modified?.timeIntervalSinceReferenceDate ?? 0)"
    }

    static func find(in url: URL) -> CIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: analysisSize,
        ]
        guard let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return find(in: CameraOrientation.upright(picture, from: url))
    }

    static func find(in picture: CGImage) -> CIImage? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: picture)
        guard (try? handler.perform([request])) != nil,
            let observation = request.results?.first, !observation.allInstances.isEmpty,
            let buffer = try? observation.generateScaledMaskForImage(
                forInstances: observation.allInstances, from: handler)
        else { return nil }
        // The buffer has one channel, which Core Image reads as red.
        let red = CIImage(cvPixelBuffer: buffer)
        let grey = CIFilter.colorMatrix()
        grey.inputImage = red
        grey.rVector = CIVector(x: 1, y: 0, z: 0, w: 0)
        grey.gVector = CIVector(x: 1, y: 0, z: 0, w: 0)
        grey.bVector = CIVector(x: 1, y: 0, z: 0, w: 0)
        grey.aVector = CIVector(x: 0, y: 0, z: 0, w: 0)
        grey.biasVector = CIVector(x: 0, y: 0, z: 0, w: 1)
        // A bitmap of its own, so the mask does not hold on to Vision's buffer.
        // The bias makes the picture endless, so it is cut back to its size.
        guard let image = grey.outputImage?.cropped(to: red.extent),
            let bitmap = CIContext().createCGImage(
                image, from: image.extent, format: .L8, colorSpace: CGColorSpace(name: CGColorSpace.linearGray),
                deferred: false)
        else { return nil }
        return CIImage(cgImage: bitmap)
    }
}
