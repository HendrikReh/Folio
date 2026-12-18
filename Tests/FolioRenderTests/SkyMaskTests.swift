import CoreImage
import FolioCore
import Foundation
import ImageIO
import Testing

@testable import FolioRender

@Suite struct SkyMaskTests {
    /// A blue sky fading toward the horizon, with a dark ridge and green foreground.
    /// Draw at test time so the real model runs without a camera fixture.
    private func landscape(at url: URL) throws -> RenderSource {
        let space = RenderEngine.sRGB
        let context = try #require(CGContext(
            data: nil, width: 720, height: 480, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let sky = try #require(CGGradient(colorSpace: space,
            colorComponents: [0.14, 0.43, 0.82, 1, 0.91, 0.94, 1, 1], locations: nil, count: 2))
        context.drawLinearGradient(sky, start: CGPoint(x: 0, y: 480), end: CGPoint(x: 0, y: 180), options: [])
        context.setFillColor(red: 0.17, green: 0.25, blue: 0.28, alpha: 1)
        context.move(to: .zero)
        for x in 0...720 {
            let y = 225 + 60 * sin(Double(x) / 81) + 10 * sin(Double(x) / 17)
            context.addLine(to: CGPoint(x: Double(x), y: y))
        }
        context.addLine(to: CGPoint(x: 720, y: 0))
        context.fillPath()
        context.setFillColor(red: 0.35, green: 0.5, blue: 0.14, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 720, height: 120))
        let image = try #require(context.makeImage())
        try RenderEngine.shared.context.writePNGRepresentation(
            of: CIImage(cgImage: image), to: url, format: .RGBA8, colorSpace: space)
        return try #require(RenderSource(url: url))
    }

    @Test func selectsTheSkyAboveAnUnevenHorizon() throws {
        let picture = try TestPicture()
        defer { picture.remove() }
        let source = try landscape(at: picture.url)
        var mask = DevelopSettings.LocalAdjustment(kind: .sky)
        mask.exposure = -2
        var settings = DevelopSettings()
        settings.masks = [mask]
        #expect(DevelopSettings(json: settings.json) == settings)

        func render(_ settings: DevelopSettings) throws -> Pixels {
            let frame = try #require(RenderEngine.shared.develop(source, settings: settings))
            return Pixels(frame)
        }
        let original = try render(DevelopSettings())
        let edited = try render(settings)
        // The ridge at x=0.15 and the open sky at x=0.5 have the same height.
        #expect(isClose(edited.at(0.15, 0.5), original.at(0.15, 0.5)))
        #expect(edited.at(0.5, 0.5).b < original.at(0.5, 0.5).b - 50)
        #expect(edited.at(0.4, 0.1).b < original.at(0.4, 0.1).b - 50)
        #expect(isClose(edited.at(0.4, 0.9), original.at(0.4, 0.9)))

        settings.masks[0].invert = true
        let inverse = try render(settings)
        #expect(isClose(inverse.at(0.4, 0.1), original.at(0.4, 0.1)))
        #expect(inverse.at(0.4, 0.9).g < original.at(0.4, 0.9).g - 35)
    }

    @Test func croppedAndRotatedPreviewMatchesMaskTIFF() async throws {
        let picture = try TestPicture()
        defer { picture.remove() }
        let source = try landscape(at: picture.url)
        let session = DevelopSession(source: source)
        let options = RenderOptions(maxPixelSize: 360)
        let mask = DevelopSettings.LocalAdjustment(kind: .sky)
        var settings = DevelopSettings()
        settings.crop = .init(x: 0.1, y: 0, w: 0.8, h: 1, turns: 1)
        let original = await session.frame(settings, options: options)
        let photo = Pixels(try #require(original).picture)
        settings.masks = [mask]
        let preview = await session.frame(settings, options: options, maskPreviewID: mask.id)
        let weights = Pixels(try #require(preview).picture)
        #expect(weights.width == 192 && weights.height == 360)
        #expect(weights.at(0.9, 0.5).r > 245)
        #expect(weights.at(0.1, 0.5).r < 10)
        let overlay = await session.frame(settings, options: options, maskPreviewID: mask.id, maskDisplay: .overlay)
        let highlighted = Pixels(try #require(overlay).picture)
        #expect(highlighted.at(0.9, 0.5).r > photo.at(0.9, 0.5).r + 25)
        #expect(isClose(highlighted.at(0.1, 0.5), photo.at(0.1, 0.5)))
        let neutral = await session.frame(settings, options: options)
        #expect(isClose(Pixels(try #require(neutral).picture).at(0.9, 0.5), photo.at(0.9, 0.5)))

        let url = picture.directory.appending(path: "Sky.tif")
        try await PictureWork.run { [settings] in
            try RenderEngine.shared.writeMask(mask.id, source: source, settings: settings, to: url)
        }
        let file = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(file, 0, nil))
        #expect(image.width == 384 && image.height == 720)
        #expect(image.bitsPerComponent == 16 && image.colorSpace?.model == .monochrome)
        let exported = Pixels(RenderedImage(image))
        #expect(exported.at(0.9, 0.5).r > 245)
        #expect(exported.at(0.1, 0.5).r < 10)
    }

    @Test func missingSkyNeverBecomesAGlobalEdit() throws {
        let picture = try TestPicture()
        defer { picture.remove() }
        let source = try #require(RenderSource(url: picture.url))
        #expect(try !SkyMask.shared.hasSky(in: source))
        var settings = DevelopSettings()
        var mask = DevelopSettings.LocalAdjustment(kind: .sky)
        mask.exposure = -2
        for invert in [false, true] {
            mask.invert = invert
            settings.masks = [mask]
            let frame = try #require(RenderEngine.shared.develop(source, settings: settings))
            #expect(isClose(Pixels(frame).grey, TestPicture.grey))
            #expect(isClose(Pixels(frame).blue, TestPicture.blue))
        }
        // Replacing a file at the same path must invalidate a cached miss.
        let changed = try landscape(at: picture.url)
        #expect(try SkyMask.shared.hasSky(in: changed))
    }
}
