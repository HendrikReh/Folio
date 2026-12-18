import CoreImage
import FolioCore
import Foundation
import ImageIO
import Testing

@testable import FolioRender

@Suite struct TonalToolsTests {
    typealias Mask = DevelopSettings.LocalAdjustment

    private func render(_ settings: DevelopSettings) throws -> Pixels {
        let picture = try TestPicture()
        defer { picture.remove() }
        let source = try #require(RenderSource(url: picture.url))
        let frame = try #require(RenderEngine.shared.develop(source, settings: settings, deep: true))
        #expect(frame.image.bitsPerComponent == 16)
        return Pixels(frame)
    }

    private func weight(_ mask: CIImage, x: Int = 0, y: Int = 0) -> Double {
        var pixel = [Float](repeating: 0, count: 4)
        RenderEngine.shared.context.render(
            mask, toBitmap: &pixel, rowBytes: 16, bounds: CGRect(x: x, y: y, width: 1, height: 1),
            format: .RGBAf, colorSpace: RenderEngine.extendedLinear)
        return Double(pixel[0])
    }

    private func solid(_ value: Double) -> CIImage {
        CIImage(color: CIColor(red: value, green: value, blue: value, colorSpace: RenderEngine.extendedLinear)!)
    }

    @Test func channelFiltersRetainGreysAndSplitTheColorPatches() throws {
        var settings = DevelopSettings()
        settings.monochrome.mode = .monochrome
        for filter in DevelopSettings.ChannelFilter.allCases {
            settings.monochrome.use(filter)
            let result = try render(settings)
            #expect(isClose(result.grey, (128, 128, 128), within: 2))
            #expect(abs(result.red.r - result.red.g) <= 1 && abs(result.red.g - result.red.b) <= 1)
            if filter == .red { #expect(result.red.r > 195 && result.blue.r < 45) }
            if filter == .blue { #expect(result.blue.r > 195 && result.red.r < 45) }
            if filter == .cyan { #expect(result.red.r < 45 && result.blue.r > 145) }
        }
        settings.monochrome.use(.neutral)
        let plain = try render(settings)
        settings.monochrome.colors[.red].luminance = 50
        let lifted = try render(settings)
        #expect(lifted.red.r > plain.red.r + 10)
        #expect(isClose(lifted.blue, plain.blue))
        settings.monochrome.shadowHue = 230
        settings.monochrome.highlightHue = 35
        settings.monochrome.shadowTint = 85
        settings.monochrome.highlightTint = 85
        let toned = try render(settings)
        #expect(toned.grey.b > toned.grey.r)
        #expect(toned.bright.r > toned.bright.b)
    }

    @Test func luminosityBlendAndLocalColorRestore() throws {
        var settings = DevelopSettings()
        settings.monochrome.mode = .luminosity
        settings.monochrome.use(.red)
        let color = try render(settings)
        #expect(color.red.r > color.red.b + 50)
        #expect(color.red.g > 50)
        settings.monochrome.mode = .monochrome
        var mask = Mask(kind: .luminosity)
        mask.selection.source = .hue
        mask.selection.hue = 0
        mask.selection.tolerance = 50
        mask.effect.restoreColor = true
        settings.masks = [mask]
        let red = try render(settings)
        #expect(isClose(red.red, TestPicture.red, within: 7))
        #expect(abs(red.blue.r - red.blue.b) <= 2)
        #expect(isClose(red.grey, TestPicture.grey))
        settings.masks[0].effect.enabled = false
        let disabled = try render(settings)
        #expect(abs(disabled.red.r - disabled.red.b) <= 1)
    }

    @Test func zonesRangesAndCombinationWeights() {
        var mask = Mask(kind: .luminosity)
        mask.selection.shape = .zone
        mask.selection.center = 40
        mask.selection.width = 20
        func amount(_ value: Double) -> Double { weight(DevelopPipeline.shaped(solid(value), mask: mask)) }
        #expect(abs(amount(0.4) - 1) < 0.01)
        #expect(abs(amount(0.3) - 0.5) < 0.01)
        #expect(amount(0.7) < 0.01)
        mask.selection.shape = .range
        mask.selection.low = 30
        mask.selection.high = 70
        mask.selection.softness = 10
        #expect(amount(0.5) > 0.99)
        #expect(abs(amount(0.25) - 0.5) < 0.01)
        #expect(abs(amount(0.75) - 0.5) < 0.01)
        #expect(amount(0.9) < 0.01)
        for (op, expected) in [(DevelopSettings.Combine.intersect, 0.15), (.add, 0.65), (.subtract, 0.35), (.difference, 0.2)] {
            let result = DevelopPipeline.combined(solid(0.5), solid(0.3), by: op)
            #expect(abs(weight(result) - expected) < 0.005)
        }
    }

    @Test func overlayAndPickerAreDisplayOnlyAndSeeOriginalColor() async throws {
        let picture = try TestPicture()
        defer { picture.remove() }
        let source = try #require(RenderSource(url: picture.url))
        let session = DevelopSession(source: source)
        var settings = DevelopSettings()
        settings.monochrome.mode = .monochrome
        var gradient = Mask(kind: .linear)
        gradient.y2 = 1
        gradient.selection.gradient = .smooth
        var mask = Mask(kind: .luminosity)
        mask.selection.source = .hue
        mask.selection.hue = 0
        mask.selection.other = gradient.id
        settings.masks = [gradient, mask]
        let options = RenderOptions(maxPixelSize: 300)
        func preview(_ mode: MaskDisplay) async throws -> Pixels {
            let frame = await session.frame(settings, options: options, maskPreviewID: mask.id, maskDisplay: mode)
            return Pixels(try #require(frame).picture)
        }
        let sample = try await preview(.sample)
        #expect(isClose(sample.red, TestPicture.red))
        let overlay = try await preview(.overlay)
        #expect(overlay.red.r > overlay.red.g + 70)
        let grey = try await preview(.grayscale)
        #expect((205...226).contains(grey.red.g))
        #expect(grey.blue.g < 3)
        let normal = await session.frame(settings, options: options)
        let result = Pixels(try #require(normal).picture)
        #expect(abs(result.red.g - result.red.r) < 2)
    }

    @Test func everySampleAndMaskIsFiniteAtCanvasSize() async throws {
        let picture = try TestPicture()
        defer { picture.remove() }
        let source = try #require(RenderSource(url: picture.url))
        let session = DevelopSession(source: source)
        var settings = DevelopSettings()
        settings.monochrome.mode = .monochrome
        var mask = Mask(kind: .luminosity)
        let options = RenderOptions(maxPixelSize: 300)
        for channel in DevelopSettings.SelectionSource.allCases {
            mask.selection.source = channel
            settings.masks = [mask]
            for display in [MaskDisplay.sample, .grayscale] {
                let frame = await session.frame(settings, options: options, maskPreviewID: mask.id, maskDisplay: display)
                #expect(frame?.picture.image.width == 300, "\(channel) \(display)")
                #expect(frame?.picture.image.height == 200)
            }
        }
    }

    @Test func constrainedBrushAndPartialDabs() throws {
        var stroke = DevelopSettings.BrushStroke(points: [CGPoint(x: 0.5, y: 0.5)], size: 0.5)
        func painted(_ strokes: [DevelopSettings.BrushStroke], at x: Int = 100) throws -> Double {
            let image = try #require(BrushMask.image(strokes: strokes, feather: 0,
                                                       extent: CGRect(x: 0, y: 0, width: 200, height: 200)))
            return weight(image, x: x, y: 100)
        }
        stroke.tip.opacity = 50
        #expect(abs(try painted([stroke]) - 0.5) < 0.02)
        #expect(abs(try painted([stroke, stroke]) - 0.75) < 0.02)
        stroke.tip.hardness = 20
        stroke.tip.flow = 50
        #expect(abs(try painted([stroke]) - 0.25) < 0.02)
        #expect(try painted([stroke], at: 139) < 0.13)
        stroke.points.append(CGPoint(x: 0.9, y: 0.5))
        let built = try painted([stroke], at: 130)
        #expect(built > 0.3 && built <= 0.51)
        var mask = Mask(kind: .brush)
        mask.strokes = [.init(points: [.init(x: 0.75, y: 0.15), .init(x: 0.75, y: 0.85)], size: 0.25)]
        mask.selection.constrain = true
        mask.selection.source = .red
        mask.selection.shape = .range
        mask.selection.low = 50
        mask.selection.high = 100
        mask.exposure = -1
        var settings = DevelopSettings()
        settings.masks = [mask]
        let result = try render(settings)
        #expect(result.red.r < 152)
        #expect(isClose(result.blue, TestPicture.blue))
    }

    @Test func selectionTIFFContainsWeightsNotThePhoto() throws {
        let picture = try TestPicture()
        defer { picture.remove() }
        let source = try #require(RenderSource(url: picture.url))
        var settings = DevelopSettings()
        let mask = Mask(kind: .luminosity)
        settings.masks = [mask]
        settings.crop = .init(x: 0, y: 0, w: 1, h: 0.5, turns: 1)
        let url = picture.directory.appending(path: "Mask.tif")
        try RenderEngine.shared.writeMask(mask.id, source: source, settings: settings, to: url)
        let file = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(file, 0, nil))
        #expect(image.width == 400 && image.height == 300)
        #expect(image.bitsPerComponent == 16)
        #expect(image.colorSpace?.model == .monochrome)
        let value = try #require(image.cropping(to: CGRect(x: 180, y: 150, width: 1, height: 1)))
        let context = try #require(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1,
                                             space: CGColorSpace(name: CGColorSpace.linearGray)!, bitmapInfo: 0))
        context.draw(value, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let byte = try #require(context.data?.load(as: UInt8.self))
        #expect(abs(Int(byte) - 128) < 3)
        #expect(throws: (any Error).self) {
            try RenderEngine.shared.writeMask(mask.id, source: source, settings: settings, to: source.url)
        }
    }

    @Test func localMixerAndGradientFillRespectOpacity() throws {
        var mask = Mask(kind: .linear)
        mask.y1 = 0.4
        mask.y2 = 0.6
        mask.effect.mix.mode = .monochrome
        mask.effect.mix.use(.red)
        var settings = DevelopSettings()
        settings.masks = [mask]
        let converted = try render(settings)
        #expect(isClose(converted.red, (200, 200, 200)))
        #expect(isClose(converted.blue, TestPicture.blue))
        mask.effect.mix = .init()
        mask.effect.curve.luma = [.init(x: 0, y: 0), .init(x: 0.75, y: 0.3), .init(x: 1, y: 1)]
        settings.masks = [mask]
        let curved = try render(settings)
        #expect(curved.red.r < 135)
        #expect(isClose(curved.blue, TestPicture.blue))
        mask.effect.curve = .init()
        mask.effect.fill = .init(red: 0, green: 0, blue: 0)
        mask.effect.opacity = 50
        settings.masks = [mask]
        let shaded = try render(settings)
        #expect((143...150).contains(shaded.red.r))
        #expect(isClose(shaded.blue, TestPicture.blue))
    }

    @Test func allBlendsAndGradientShapesRender() throws {
        let picture = try TestPicture()
        defer { picture.remove() }
        let source = try #require(RenderSource(url: picture.url))
        var settings = DevelopSettings()
        var mask = Mask(kind: .linear)
        mask.exposure = -1
        mask.effect.opacity = 50
        for blend in DevelopSettings.Blend.allCases {
            mask.effect.blend = blend
            settings.masks = [mask]
            let result = try #require(RenderEngine.shared.develop(source, settings: settings))
            #expect(isClose(Pixels(result).blue, TestPicture.blue))
        }
        for shape in DevelopSettings.GradientShape.allCases {
            mask.selection.gradient = shape
            let value = weight(DevelopPipeline.gradient(solid(0.5), mask.selection))
            #expect((0...1).contains(value))
            if shape == .band { #expect(value > 0.99) }
            if shape == .reflected { #expect(value < 0.01) }
        }
    }
}
