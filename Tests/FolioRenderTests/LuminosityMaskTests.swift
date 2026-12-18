import CoreImage
import FolioCore
import Foundation
import Testing

@testable import FolioRender

@Suite struct LuminosityMaskTests {
    typealias Mask = DevelopSettings.LocalAdjustment

    /// Read linear weights directly, without the display transfer function.
    private func weight(_ input: CIImage, _ tones: Mask.Tones, _ level: Int) -> Double {
        let mask = DevelopPipeline.luminosityMask(input, tones: tones, level: level)
        var pixel = [Float](repeating: 0, count: 4)
        RenderEngine.shared.context.render(
            mask, toBitmap: &pixel, rowBytes: 16, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBAf, colorSpace: RenderEngine.extendedLinear)
        #expect(pixel[0] == pixel[1] && pixel[1] == pixel[2] && pixel[3] == 1)
        return Double(pixel[0])
    }

    @Test func fractionalSelections() {
        for l in [0.0, 0.125, 0.5, 0.875, 1.0] {
            let linear = l == 0 ? 0 : pow((l + 0.055) / 1.055, 2.4)
            let input = CIImage(color: CIColor(red: linear, green: linear, blue: linear,
                                               colorSpace: RenderEngine.extendedLinear)!)
            var lights = l
            var darks = 1 - l
            for level in Mask.luminosityLevels {
                let midtones = (1 - lights) * (1 - darks)
                #expect(abs(weight(input, .lights, level) - lights) < 0.005)
                #expect(abs(weight(input, .darks, level) - darks) < 0.005)
                #expect(abs(weight(input, .midtones, level) - midtones) < 0.005)
                lights *= lights
                darks *= darks
            }
        }
    }

    @Test func linearLuminanceAndHeadroom() {
        for (color, expected) in [(CIColor.red, 0.498), (.green, 0.862), (.blue, 0.298)] {
            #expect(abs(weight(CIImage(color: color), .lights, 1) - expected) < 0.003)
        }
        for value in [-0.5, 2.0] {
            let color = CIColor(red: value, green: value, blue: value, colorSpace: RenderEngine.extendedLinear)!
            let input = CIImage(color: color)
            #expect(abs(weight(input, .lights, 1) - (value > 1 ? 1 : 0)) < 0.002)
            #expect(abs(weight(input, .midtones, 5)) < 0.005)
        }
    }

    @Test func localExposureBlendsWithTheOriginalWeights() throws {
        let picture = try TestPicture()
        defer { picture.remove() }
        let source = try #require(RenderSource(url: picture.url))
        var mask = Mask(kind: .luminosity)
        mask.exposure = -1
        var settings = DevelopSettings()
        func render(_ settings: DevelopSettings) throws -> Pixels {
            let frame = try #require(RenderEngine.shared.develop(source, settings: settings, deep: true))
            #expect(frame.image.bitsPerComponent == 16)
            return Pixels(frame)
        }
        settings.masks = [mask]
        let lights = try render(settings)
        // 128 sRGB is 0.216 in linear light. Half coverage of -1 EV gives 0.162.
        #expect(abs(lights.grey.r - 112) <= 2)
        #expect(abs(lights.dark.r - 30) <= 2)
        #expect(lights.bright.r < 180)
        mask.invert = true
        settings.masks = [mask]
        let inverse = try render(settings)
        #expect(inverse.dark.r < 25)
        #expect(inverse.bright.r > 215)
        var second = mask
        second.id = UUID()
        settings.masks.append(second)
        // Reusing the global grade gives 0.216 × 0.75 × 0.75.
        #expect(abs(try render(settings).grey.r - 98) <= 2)
    }

    @Test func previewFollowsGlobalToneCropAndTurnAndNeverChangesOutput() async throws {
        let picture = try TestPicture()
        defer { picture.remove() }
        let source = try #require(RenderSource(url: picture.url))
        let session = DevelopSession(source: source)
        let options = RenderOptions(maxPixelSize: 240)
        var settings = DevelopSettings()
        var mask = Mask(kind: .luminosity)
        mask.tones = .midtones
        settings.masks = [mask]
        let first = await session.frame(settings, options: options, maskPreviewID: mask.id)
        let preview = Pixels(try #require(first).picture)
        #expect(isClose(preview.grey, (64, 64, 64), within: 2))
        #expect(preview.red.r == preview.red.g && preview.red.g == preview.red.b)
        settings.masks[0].tones = .lights
        settings.masks[0].invert = true
        settings.masks[0].exposure = -2
        settings.tone.exposure = 1
        settings.crop = .init(x: 0, y: 0, w: 1, h: 0.5, turns: 1)
        let next = await session.frame(settings, options: options, maskPreviewID: mask.id)
        let turned = Pixels(try #require(next).picture)
        #expect(turned.width == 240 && turned.height == 180)
        #expect(abs(turned.at(0.5, 0.6).r - 80) <= 3)
        #expect(turned.at(0.25, 0.08).r > 200)
        #expect(turned.at(0.75, 0.08).r < 3)
        let frame = await session.frame(settings, options: options)
        let photo = Pixels(try #require(frame).picture)
        let output = Pixels(try #require(RenderEngine.shared.develop(source, settings: settings, options: options)))
        #expect(isClose(photo.grey, output.grey))
        #expect(photo.grey.r > 140)
    }
}
