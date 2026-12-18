import CoreImage
import CoreImage.CIFilterBuiltins
import CoreML
import FolioCore
import Foundation
import Vision

/// A sky selection belongs to the upright source. Reuse it across adjustments,
/// crops, previews and exports, but never across a change to the original.
package final class SkyMask: @unchecked Sendable {
    package static let shared = SkyMask()

    private enum Failure: LocalizedError {
        case unavailable
        var errorDescription: String? {
            L10n.text("Himmelsauswahl nicht verfügbar.", en: "Sky selection unavailable.")
        }
    }

    private final class Entry {
        let image: CIImage?
        init(_ image: CIImage?) { self.image = image }
    }

    private let cache = NSCache<NSString, Entry>()
    private let lock = NSLock()
    private var model: MLModel?

    private init() {
        cache.countLimit = 12
    }

    /// Check before creating an edit. A miss is a normal result, not a model failure.
    package func hasSky(in source: RenderSource) throws -> Bool {
        try mask(for: source) != nil
    }

    func mask(for source: RenderSource) throws -> CIImage? {
        let url = URL(fileURLWithPath: source.url.path)
        let values = try url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let key = "\(url.path)|\(values.fileSize ?? 0)|\(values.contentModificationDate?.timeIntervalSinceReferenceDate ?? 0)" as NSString
        if let hit = cache.object(forKey: key) { return hit.image }
        // Keep a single inference in flight even during a parallel export.
        return try lock.withLock {
            if let hit = cache.object(forKey: key) { return hit.image }
            let image = try autoreleasepool { try find(in: source) }
            cache.setObject(Entry(image), forKey: key)
            return image
        }
    }

    private func loadModel() throws -> MLModel {
        if let model { return model }
        // SwiftPM's Bundle.module traps when the resource bundle was left out
        // of a manually packaged app or CLI. Report an ordinary render failure.
        let roots = [Bundle.main.resourceURL, Bundle(for: SkyMask.self).resourceURL, Bundle.main.bundleURL]
        let bundle = roots.compactMap { $0 }.lazy.compactMap {
            Bundle(url: $0.appending(path: "Folio_FolioRender.bundle"))
        }.first
        guard let url = bundle?.url(forResource: "Sky", withExtension: "mlmodel", subdirectory: "SkyModel")
        else { throw Failure.unavailable }
        let compiled = try MLModel.compileModel(at: url)
        defer { try? FileManager.default.removeItem(at: compiled) }
        let loaded = try MLModel(contentsOf: compiled, configuration: MLModelConfiguration())
        model = loaded
        return loaded
    }

    private func find(in source: RenderSource) throws -> CIImage? {
        // Use the ordinary neutral decode for RAW orientation, small DNG handling
        // and smart previews. A user's exposure or monochrome mix must not move the mask.
        let scale = min(1, 1536 / max(source.size.width, source.size.height))
        guard let image = DevelopPipeline.decode(source: source, settings: DevelopSettings(), scale: scale, draft: false),
              let photo = RenderEngine.shared.render(image, colorSpace: RenderEngine.sRGB)?.image
        else { throw Failure.unavailable }

        // The small segmenter can mistake a plain indoor wall for overcast sky.
        // Veto only strong negatives when the scene classifier has an outdoor label.
        let scene = VNClassifyImageRequest()
        if (try? VNImageRequestHandler(cgImage: photo).perform([scene])) != nil,
           let labels = scene.results,
           let outdoor = labels.first(where: { $0.identifier == "outdoor" }), outdoor.confidence < 0.05,
           !labels.contains(where: { $0.identifier == "sky" && $0.confidence >= 0.02 }) {
            return nil
        }

        let model = try loadModel()
        guard let constraint = model.modelDescription.inputDescriptionsByName["photo"]?.imageConstraint
        else { throw Failure.unavailable }
        let input = try MLFeatureValue(cgImage: photo, constraint: constraint, options: [
            .cropAndScale: VNImageCropAndScaleOption.scaleFill.rawValue
        ])
        let features = try MLDictionaryFeatureProvider(dictionary: ["photo": input])
        guard let pixels = try model.prediction(from: features).featureValue(for: "sky")?.imageBufferValue
        else { throw Failure.unavailable }
        guard try hasCoverage(pixels) else { return nil }

        // The model's monochrome output is coverage, not display-encoded luminance.
        let small = CIImage(cvPixelBuffer: pixels, options: [.colorSpace: NSNull()])
        let guide = CIImage(cgImage: photo)
        let upsample = CIFilter.edgePreserveUpsample()
        upsample.inputImage = guide
        upsample.smallImage = small
        guard let aligned = upsample.outputImage else { throw Failure.unavailable }
        let weights = DevelopPipeline.scaledMask(aligned, by: 1.25, offset: -0.125)
        guard let bitmap = RenderEngine.shared.context.createCGImage(
            weights, from: guide.extent, format: .L8, colorSpace: CGColorSpace(name: CGColorSpace.linearGray),
            deferred: false)
        else { throw Failure.unavailable }
        return CIImage(cgImage: bitmap)
    }

    /// Ignore isolated uncertain responses. Inverting an absent sky must never
    /// turn an adjustment pasted onto an indoor photo into a global adjustment.
    private func hasCoverage(_ mask: CVPixelBuffer) throws -> Bool {
        guard CVPixelBufferGetPixelFormatType(mask) == kCVPixelFormatType_OneComponent8,
              CVPixelBufferLockBaseAddress(mask, .readOnly) == kCVReturnSuccess
        else { throw Failure.unavailable }
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(mask) else { throw Failure.unavailable }
        let width = CVPixelBufferGetWidth(mask), height = CVPixelBufferGetHeight(mask)
        var remaining = width * height / 1000
        for y in 0..<height {
            let row = base.advanced(by: y * CVPixelBufferGetBytesPerRow(mask)).assumingMemoryBound(to: UInt8.self)
            for x in 0..<width where row[x] >= 153 {
                remaining -= 1
                if remaining <= 0 { return true }
            }
        }
        return false
    }
}
