import FolioCore
import FolioRender
import SwiftUI
import Synchronization

struct ClippingPreferences: DynamicProperty {
    @AppStorage("showShadowClipping") var shadows = false
    @AppStorage("showHighlightClipping") var highlights = false

    var warnings: ClippingWarnings { ClippingWarnings(shadows: shadows, highlights: highlights) }
}

/// Display only. Never change the source image, its histogram or the preview cache.
struct ClippingWarnings: Equatable, Sendable {
    var shadows = false
    var highlights = false
    var enabled: Bool { shadows || highlights }

    // ImageIO thumbnails can be BGRA. Use the same byte order and colour space
    // for the histogram and the two clipping indicators.
    static func pixels(_ image: CGImage) -> CGContext? {
        let bitmap = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: 0, space: RenderEngine.displayP3, bitmapInfo: bitmap
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context
    }

    private final class Cancellation: Sendable { let flag = Atomic(false) }

    func marked(_ source: RenderedImage) async -> RenderedImage {
        guard enabled, !Task.isCancelled else { return source }
        // A superseded full-size preview should stop before allocating another bitmap.
        let cancelled = Cancellation()
        return await withTaskCancellationHandler {
            await PictureWork.run(qos: .userInitiated) {
                guard !cancelled.flag.load(ordering: .relaxed), let context = Self.pixels(source.image), let data = context.data else { return source }
                for y in 0..<context.height {
                    if cancelled.flag.load(ordering: .relaxed) { return source }
                    let row = data.advanced(by: y * context.bytesPerRow).assumingMemoryBound(to: UInt8.self)
                    for x in 0..<context.width {
                        let i = x * 4
                        guard row[i + 3] == 255 else { continue }
                        // If both ends clip in different channels, show highlights first.
                        if highlights && (row[i] == 255 || row[i + 1] == 255 || row[i + 2] == 255) {
                            row[i] = 255
                            row[i + 1] = 0
                            row[i + 2] = 0
                        } else if shadows && (row[i] == 0 || row[i + 1] == 0 || row[i + 2] == 0) {
                            row[i] = 0
                            row[i + 1] = 0
                            row[i + 2] = 255
                        }
                    }
                }
                return context.makeImage().map(RenderedImage.init) ?? source
            }
        } onCancel: {
            cancelled.flag.store(true, ordering: .relaxed)
        }
    }
}

/// A marked frame is valid only for the precise preview and switches that made it.
struct DisplayPhoto: View {
    private var preferences = ClippingPreferences()
    let image: CGImage
    let showWarnings: Bool
    @State private var marked: (source: CGImage, options: ClippingWarnings, result: CGImage)?

    init(image: CGImage, showWarnings: Bool = true) {
        self.image = image
        self.showWarnings = showWarnings
    }

    private struct Key: Equatable {
        let image: ObjectIdentifier
        let warnings: ClippingWarnings
    }

    var body: some View {
        let options = showWarnings ? preferences.warnings : ClippingWarnings()
        let shown = marked.flatMap { $0.source === image && $0.options == options ? $0.result : nil }
        Image(decorative: shown ?? image, scale: 1)
            .resizable()
            .interpolation(.high)
            .task(id: Key(image: ObjectIdentifier(image), warnings: options)) {
                marked = nil
                guard options.enabled else { return }
                let frame = await options.marked(RenderedImage(image))
                if !Task.isCancelled { marked = (image, options, frame.image) }
            }
    }
}
