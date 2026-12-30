import CoreGraphics
import CoreImage
import Foundation
import Testing

@testable import FolioCore
@testable import FolioRender

@Suite struct LinearDNGResizeTests {
    @Test func rawBoundaryUsesOnlyDecodeInputsAndSkipsStandIns() async throws {
        struct Probe: RawDecoding {
            func decode(_ source: RenderSource, key: DevelopPipeline.DecodeKey) -> CIImage? {
                #expect(source.isLinearRaw && source.isRendered)
                #expect(key.process == .v1 && key.scale == 0.5 && key.draft)
                #expect(key.exposure == 1.25)
                return CIImage.empty()
            }
        }
        let picture = try TestPicture()
        defer { picture.remove() }
        try await PictureWork.run {
            let url = picture.directory.appending(path: "linear.dng")
            try grey(600, 400, at: url)
            let raw = try #require(RenderSource(url: url))
            let preview = try #require(RenderSource(url: picture.url, isStandIn: true))
            var recipe = DevelopSettings()
            recipe.tone.exposure = 1.25
            func decode(_ source: RenderSource) -> CIImage? {
                DevelopPipeline.decode(source: source, settings: recipe, scale: 0.5, draft: true, rawDecoder: Probe())
            }
            #expect(decode(raw)?.extent.isEmpty == true)
            #expect(decode(preview)?.extent.size == CGSize(width: 300, height: 200))
            recipe.processVersion = 999
            #expect(decode(raw) == nil)
        }
    }

    /// An opaque edge can already have lost light in the RAW decoder. Check it
    /// against a known constant field, including the corners, before encoding.
    private func grey(_ width: Int, _ height: Int, at url: URL) throws {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 16, bytesPerRow: width * 8,
            space: LinearDNG.colorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue))
        let grey = try #require(CGColor(colorSpace: LinearDNG.colorSpace, components: [0.5, 0.5, 0.5, 1]))
        context.setFillColor(grey)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        try LinearDNG.write(try #require(context.makeImage()), to: url)
    }

    private func develop(
        _ source: RenderSource, _ settings: DevelopSettings = .init(), options: RenderOptions
    ) async throws -> RenderedImage {
        try #require(await PictureWork.run {
            RenderEngine.shared.develop(
                source, settings: settings, options: options, colorSpace: LinearDNG.colorSpace, deep: true)
        })
    }

    /// Compare premultiplied 16-bit samples before an opaque drawing surface
    /// can hide a partly transparent edge.
    private func checkPerimeter(
        _ image: RenderedImage, expectedGreen: ClosedRange<UInt16> = 32_000...33_500
    ) throws {
        let w = image.image.width, h = image.image.height
        var rgba = [UInt16](repeating: 0, count: w * h * 4)
        try rgba.withUnsafeMutableBytes { bytes in
            let context = try #require(CGContext(
                data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 16, bytesPerRow: w * 8,
                space: LinearDNG.colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue))
            context.draw(image.image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        let centre = (h / 2 * w + w / 2) * 4
        #expect(expectedGreen.contains(rgba[centre + 1]))
        var alpha = UInt16.max
        var worst = 0
        func sample(_ x: Int, _ y: Int) {
            let index = (y * w + x) * 4
            alpha = min(alpha, rgba[index + 3])
            for c in 0..<3 {
                worst = max(worst, abs(Int(rgba[index + c]) - Int(rgba[centre + c])))
            }
        }
        for x in 0..<w {
            sample(x, 0)
            sample(x, h - 1)
        }
        for y in 0..<h {
            sample(0, y)
            sample(w - 1, y)
        }
        #expect(alpha == UInt16.max, "\(w) × \(h)")
        #expect(worst <= 64, "\(w) × \(h)")
    }

    @Test(arguments: [
        (1536, 1024, 1024, 683), (1536, 1024, 1025, 683), (1536, 1024, 1023, 682),
        (1301, 237, 320, 58), (237, 1301, 58, 320), (1301, 237, 60, 11), (301, 203, 151, 102),
        (1536, 1024, 8, 5), (1301, 237, 2, 1), (1301, 237, 13, 2),
    ])
    func aUniformDNGStaysUniformAtTheEdges(_ w: Int, _ h: Int, _ width: Int, _ height: Int) async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).dng")
        defer { try? FileManager.default.removeItem(at: url) }
        try await PictureWork.run { try grey(w, h, at: url) }
        let source = try #require(await PictureWork.run { RenderSource(url: url) })
        let options = RenderOptions(maxPixelSize: max(width, height))
        let expected = CGSize(width: width, height: height)
        #expect(DevelopPipeline.outputSize(source: source, settings: .init(), options: options) == expected)
        let result = try await develop(source, options: options)
        #expect(result.image.width == width && result.image.height == height)
        try checkPerimeter(result)
    }

    @Test func aCropAtTheEdgeKeepsItsBrightnessAfterEditingAndTurning() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).dng")
        defer { try? FileManager.default.removeItem(at: url) }
        try await PictureWork.run { try grey(1536, 1024, at: url) }
        let source = try #require(await PictureWork.run { RenderSource(url: url) })
        var settings = DevelopSettings()
        settings.tone.exposure = -0.5
        settings.tone.contrast = 15
        settings.detail.sharpenAmount = 20
        settings.crop = .init(x: 0.25, y: 0, w: 0.75, h: 0.75, turns: 1)
        for whole in [false, true] {
            let options = RenderOptions(maxPixelSize: 769, wholeFrame: whole)
            let result = try await develop(source, settings, options: options)
            #expect(result.image.width == 513 && result.image.height == 769)
            // Half a stop less exposure plus contrast should darken the entire field.
            try checkPerimeter(result, expectedGreen: 19_000...28_000)
        }
    }

    @Test func aCoprimeFrameDoesNotForceANativeThumbnailDecode() {
        let minimum = 320.0 / 6001
        let scale = CoreImageRawDecoder.linearDecodeScale(CGSize(width: 6001, height: 4001), minimum: minimum)
        #expect(scale >= minimum && scale <= 2 * minimum)
        let regular = CoreImageRawDecoder.linearDecodeScale(CGSize(width: 5760, height: 3840), minimum: 1024.0 / 5760)
        #expect(regular == 1026.0 / 5760)
    }

    @Test func straighteningDoesNotExposeACornerOfTheResizedFrame() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).dng")
        defer { try? FileManager.default.removeItem(at: url) }
        try await PictureWork.run { try grey(1536, 1024, at: url) }
        let source = try #require(await PictureWork.run { RenderSource(url: url) })
        var settings = DevelopSettings()
        settings.crop = .init(x: 0, y: 0, w: 1, h: 1, angle: 7.5, turns: 3)
        let options = RenderOptions(maxPixelSize: 515)
        let result = try await develop(source, settings, options: options)
        #expect(result.image.width == 343 && result.image.height == 515)
        try checkPerimeter(result)
    }

    @Test func aLocalEditStaysOnItsSubjectAcrossACropAndTurn() async throws {
        let picture = try TestPicture(width: 1301, height: 877)
        defer { picture.remove() }
        let url = picture.directory.appending(path: "patches.dng")
        let original = try #require(await PictureWork.run { RenderSource(url: picture.url) })
        let input = try await develop(original, options: RenderOptions())
        try await PictureWork.run { try LinearDNG.write(input.image, to: url) }
        let source = try #require(await PictureWork.run { RenderSource(url: url) })
        var settings = DevelopSettings()
        // The original top right turns into the bottom right. Desaturate only its centre.
        var mask = DevelopSettings.LocalAdjustment(kind: .radial)
        (mask.x1, mask.y1, mask.x2, mask.y2) = (0.75, 0.25, 0.1, 0.1)
        mask.saturation = -100
        settings.masks = [mask]
        settings.crop = .init(x: 0, y: 0.5, w: 1, h: 0.5, turns: 1)
        // Exercise both the native intermediate and the bounded fractional decode.
        for (width, height) in [(517, 383), (257, 191)] {
            let result = try await develop(source, settings, options: RenderOptions(maxPixelSize: width))
            let pixels = Pixels(result)
            #expect(pixels.width == width && pixels.height == height)
            #expect(isClose(pixels.at(0.25, 0.5), TestPicture.blue))
            #expect(isClose(pixels.at(0.95, 0.5), TestPicture.red))
            let adjusted = pixels.at(0.75, 0.5)
            #expect(abs(adjusted.r - adjusted.b) < 6)
        }
    }
}
