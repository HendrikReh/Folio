import CoreImage
import FolioCore
import Foundation
import ImageIO
import UniformTypeIdentifiers

extension RenderEngine {
    /// A standalone 16-bit selection, using the same geometry as the photo.
    /// Coverage is already a scalar, so write it without a display transfer curve.
    public func writeMask(
        _ id: UUID, source: RenderSource, settings: DevelopSettings, to url: URL
    ) throws {
        try settings.requireSupportedProcess()
        guard url.resolvingSymlinksInPath() != source.url.resolvingSymlinksInPath(),
            settings.masks.contains(where: { $0.id == id }),
            let decoded = DevelopPipeline.decode(source: source, settings: settings, scale: 1, draft: false)
        else { throw MaskWriteError() }
        let graph = try DevelopPipeline.finish(
            decoded, source: source, settings: settings, scale: 1, options: RenderOptions(),
            maskPreviewID: id, maskDisplay: .grayscale)
        let weights = graph.applyingFilter("CILinearToSRGBToneCurve")
        guard let space = CGColorSpace(name: CGColorSpace.linearGray),
            let mask = context.createCGImage(weights, from: graph.extent, format: .L16, colorSpace: space, deferred: false)
        else { throw MaskWriteError() }
        let temporary = url.deletingLastPathComponent().appending(path: ".\(UUID().uuidString).tiff")
        defer { try? FileManager.default.removeItem(at: temporary) }
        guard let destination = CGImageDestinationCreateWithURL(temporary as CFURL, UTType.tiff.identifier as CFString, 1, nil)
        else { throw MaskWriteError() }
        CGImageDestinationAddImage(destination, mask, nil)
        guard CGImageDestinationFinalize(destination) else { throw MaskWriteError() }
        if FileManager.default.fileExists(atPath: url.path) {
            _ = try FileManager.default.replaceItemAt(url, withItemAt: temporary)
        } else {
            try FileManager.default.moveItem(at: temporary, to: url)
        }
    }

    private struct MaskWriteError: LocalizedError {
        var errorDescription: String? {
            L10n.text("Die Maske konnte nicht als TIFF gespeichert werden.",
                      en: "Could not save the mask as a TIFF.")
        }
    }
}
