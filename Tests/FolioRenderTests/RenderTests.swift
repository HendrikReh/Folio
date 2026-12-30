import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FolioCore
@testable import FolioRender

/// A test picture: 600 × 400, the left half middle grey, the right half split into a
/// red patch at the top and a blue one at the bottom, with a dark and a bright strip
/// at the very left.
struct TestPicture {
    static let grey = (r: 128, g: 128, b: 128)
    static let red = (r: 200, g: 40, b: 40)
    static let blue = (r: 40, g: 60, b: 200)

    let directory: URL
    let url: URL

    init(width: Int = 600, height: Int = 400) throws {
        directory = FileManager.default.temporaryDirectory.appending(path: "folio-render-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        url = directory.appending(path: "bild.png")
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        func fill(_ color: (r: Int, g: Int, b: Int), _ rect: CGRect) {
            context.setFillColor(
                red: Double(color.r) / 255, green: Double(color.g) / 255, blue: Double(color.b) / 255, alpha: 1)
            context.fill(rect)
        }
        let w = Double(width)
        let h = Double(height)
        // Core Graphics counts from the bottom left.
        fill(Self.grey, CGRect(x: 0, y: 0, width: w / 2, height: h))
        fill((30, 30, 30), CGRect(x: 0, y: 0, width: w / 12, height: h / 2))
        fill((225, 225, 225), CGRect(x: 0, y: h / 2, width: w / 12, height: h / 2))
        fill(Self.red, CGRect(x: w / 2, y: h / 2, width: w / 2, height: h / 2))
        fill(Self.blue, CGRect(x: w / 2, y: 0, width: w / 2, height: h / 2))
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        #expect(CGImageDestinationFinalize(destination))
    }

    func remove() {
        try? FileManager.default.removeItem(at: directory)
    }
}

/// Reads pixels of a rendered picture as sRGB, measured from the top left in shares
/// of its size.
struct Pixels {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    init(_ rendered: RenderedImage) {
        let image = rendered.image
        let (w, h) = (image.width, image.height)
        var buffer = [UInt8](repeating: 0, count: w * h * 4)
        buffer.withUnsafeMutableBytes { raw in
            let context = CGContext(
                data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        width = w
        height = h
        bytes = buffer
    }

    func at(_ x: Double, _ y: Double) -> (r: Int, g: Int, b: Int) {
        let column = min(Int(x * Double(width)), width - 1)
        let row = min(Int(y * Double(height)), height - 1)
        let offset = (row * width + column) * 4
        return (Int(bytes[offset]), Int(bytes[offset + 1]), Int(bytes[offset + 2]))
    }

    var grey: (r: Int, g: Int, b: Int) { at(0.3, 0.5) }
    var red: (r: Int, g: Int, b: Int) { at(0.75, 0.25) }
    var blue: (r: Int, g: Int, b: Int) { at(0.75, 0.75) }
    var dark: (r: Int, g: Int, b: Int) { at(0.04, 0.75) }
    var bright: (r: Int, g: Int, b: Int) { at(0.04, 0.25) }
}

func isClose(_ a: (r: Int, g: Int, b: Int), _ b: (r: Int, g: Int, b: Int), within tolerance: Int = 4) -> Bool {
    abs(a.r - b.r) <= tolerance && abs(a.g - b.g) <= tolerance && abs(a.b - b.b) <= tolerance
}

@Suite struct RenderTests {
    let picture: TestPicture
    let source: RenderSource

    init() throws {
        picture = try TestPicture()
        source = try #require(RenderSource(url: picture.url))
    }

    private func develop(_ change: (inout DevelopSettings) -> Void, options: RenderOptions = RenderOptions()) throws -> Pixels {
        var settings = DevelopSettings()
        change(&settings)
        let rendered = try #require(RenderEngine.shared.develop(source, settings: settings, options: options))
        return Pixels(rendered)
    }

    @Test func withoutSettingsThePictureComesOutAsItWentIn() throws {
        defer { picture.remove() }
        #expect(source.size == CGSize(width: 600, height: 400))
        #expect(!source.isRaw)
        let pixels = try develop { _ in }
        #expect(pixels.width == 600 && pixels.height == 400)
        #expect(isClose(pixels.grey, TestPicture.grey))
        #expect(isClose(pixels.red, TestPicture.red))
        #expect(isClose(pixels.blue, TestPicture.blue))
    }

    @Test func exposureBrightensAndDarkens() throws {
        defer { picture.remove() }
        let brighter = try develop { $0.tone.exposure = 1 }
        let darker = try develop { $0.tone.exposure = -1 }
        #expect(brighter.grey.g > 165)
        #expect(darker.grey.g < 100)
        // One stop is a doubling of light: middle grey 128 holds 21.6 % and becomes
        // 43.2 %, which is 174 in sRGB.
        #expect(abs(brighter.grey.g - 174) <= 4)
    }

    @Test func contrastPullsDarkAndBrightApart() throws {
        defer { picture.remove() }
        let plain = try develop { _ in }
        let more = try develop { $0.tone.contrast = 80 }
        let less = try develop { $0.tone.contrast = -80 }
        #expect(more.dark.g < plain.dark.g - 5)
        #expect(more.bright.g > plain.bright.g + 3)
        #expect(less.dark.g > plain.dark.g + 5)
        #expect(less.bright.g < plain.bright.g - 5)
        #expect(abs(more.grey.g - plain.grey.g) <= 4)
    }

    @Test func whitesAndBlacksMoveTheEndsOnly() throws {
        defer { picture.remove() }
        let plain = try develop { _ in }
        let crushed = try develop { $0.tone.blacks = -100 }
        #expect(crushed.dark.g < plain.dark.g - 8)
        #expect(abs(crushed.bright.g - plain.bright.g) <= 2)
        let lifted = try develop { $0.tone.whites = 100 }
        #expect(lifted.bright.g > plain.bright.g + 8)
        #expect(abs(lifted.dark.g - plain.dark.g) <= 2)
    }

    @Test func shadowsAndHighlightsMoveTheirHalf() throws {
        defer { picture.remove() }
        let plain = try develop { _ in }
        let opened = try develop { $0.tone.shadows = 100 }
        #expect(opened.dark.g > plain.dark.g + 8)
        let recovered = try develop { $0.tone.highlights = -100 }
        #expect(recovered.bright.g < plain.bright.g - 8)
        let lifted = try develop { $0.tone.highlights = 100 }
        #expect(lifted.bright.g > plain.bright.g)
    }

    @Test func theCurveMovesTheToneItIsPulledAt() throws {
        defer { picture.remove() }
        // Pull the middle down to a quarter: 128 becomes about 64.
        let pixels = try develop {
            $0.curve[.luma] = [.init(x: 0, y: 0), .init(x: 0.5, y: 0.25), .init(x: 1, y: 1)]
        }
        #expect(abs(pixels.grey.g - 64) <= 5)
        // A channel curve tints: lifting blue alone makes grey bluish.
        let tinted = try develop {
            $0.curve[.blue] = [.init(x: 0, y: 0), .init(x: 0.5, y: 0.7), .init(x: 1, y: 1)]
        }
        #expect(tinted.grey.b > tinted.grey.r + 30)
        #expect(abs(tinted.grey.r - 128) <= 4)
    }

    @Test func saturationTakesTheColourOutAndVibranceSparesStrongColours() throws {
        defer { picture.remove() }
        let grey = try develop { $0.tone.saturation = -100 }
        #expect(abs(grey.red.r - grey.red.g) <= 3 && abs(grey.red.g - grey.red.b) <= 3)
        #expect(isClose(grey.grey, TestPicture.grey))

        let plain = try develop { _ in }
        let saturated = try develop { $0.tone.saturation = 60 }
        #expect(saturated.red.r - saturated.red.g > plain.red.r - plain.red.g)
        // The red patch is a strong colour already: vibrance changes it less than
        // saturation does.
        let vibrant = try develop { $0.tone.vibrance = 60 }
        #expect(vibrant.red.r - vibrant.red.g < saturated.red.r - saturated.red.g)
    }

    @Test func hslChangesOneColourAndLeavesTheOthers() throws {
        defer { picture.remove() }
        let pixels = try develop { $0.hsl[.blue] = .init(saturation: -100) }
        #expect(abs(pixels.blue.r - pixels.blue.b) <= 12)
        #expect(isClose(pixels.red, TestPicture.red))
        #expect(isClose(pixels.grey, TestPicture.grey))

        let darker = try develop { $0.hsl[.red] = .init(luminance: -100) }
        #expect(darker.red.r < TestPicture.red.r - 25)
        #expect(isClose(darker.blue, TestPicture.blue))
    }

    @Test func aHigherTemperatureIsWarmer() throws {
        defer { picture.remove() }
        let warm = try develop { $0.whiteBalance = .init(temperature: 9000, tint: 0) }
        let cool = try develop { $0.whiteBalance = .init(temperature: 4500, tint: 0) }
        #expect(warm.grey.r > warm.grey.b + 15)
        #expect(cool.grey.b > cool.grey.r + 15)
        // A stand-in for a RAW has the camera's white balance baked in: setting the
        // camera's own value changes nothing.
        let same = try develop {
            $0.whiteBalance = .init(temperature: 5200, tint: 3, asShotTemperature: 5200, asShotTint: 3)
        }
        #expect(isClose(same.grey, TestPicture.grey))
    }

    @Test func cropTurnAndStraightenGiveTheRightPart() throws {
        defer { picture.remove() }
        // The top right quarter is the red patch.
        let quarter = try develop { $0.crop = .init(x: 0.5, y: 0, w: 0.5, h: 0.5) }
        #expect(quarter.width == 300 && quarter.height == 200)
        #expect(isClose(quarter.at(0.5, 0.5), TestPicture.red))

        // A quarter turn clockwise: the top right (red) moves to the bottom right.
        let turned = try develop { $0.crop = .init(x: 0, y: 0, w: 1, h: 1, turns: 1) }
        #expect(turned.width == 400 && turned.height == 600)
        #expect(isClose(turned.at(0.75, 0.75), TestPicture.red))
        #expect(isClose(turned.at(0.25, 0.75), TestPicture.blue))

        let straightened = try develop { $0.crop = .init(x: 0, y: 0, w: 1, h: 1, angle: 5) }
        #expect(straightened.width < 600)
        #expect(abs(Double(straightened.width) / Double(straightened.height) - 1.5) < 0.02)
        // No empty corner: every corner shows the picture, none is black.
        for corner in [(0.01, 0.01), (0.99, 0.01), (0.01, 0.99), (0.99, 0.99)] {
            let pixel = straightened.at(corner.0, corner.1)
            #expect(pixel.r + pixel.g + pixel.b > 60)
        }

        // The crop tool sees the whole frame.
        let frame = try develop({ $0.crop = .init(x: 0.5, y: 0, w: 0.5, h: 0.5) }, options: RenderOptions(wholeFrame: true))
        #expect(frame.width == 600 && frame.height == 400)
    }

    @Test func theLongEdgeIsWhatWasAskedFor() throws {
        defer { picture.remove() }
        let small = try develop({ _ in }, options: RenderOptions(maxPixelSize: 300))
        #expect(small.width == 300 && small.height == 200)
        #expect(isClose(small.red, TestPicture.red))
        // The size asked for is that of the result, also when it is cropped.
        let cropped = try develop({ $0.crop = .init(x: 0, y: 0, w: 0.5, h: 1) }, options: RenderOptions(maxPixelSize: 200))
        #expect(cropped.height == 200 && cropped.width == 150)
        // Never larger than the picture.
        let large = try develop({ _ in }, options: RenderOptions(maxPixelSize: 5000))
        #expect(large.width == 600)
        var settings = DevelopSettings()
        settings.crop = .init(x: 0, y: 0, w: 0.5, h: 1)
        #expect(
            DevelopPipeline.outputSize(source: source, settings: settings, options: RenderOptions(maxPixelSize: 200))
                == CGSize(width: 150, height: 200))
    }

    /// The decoder rounds the size of a scaled-down picture up, so a crop measured on
    /// what it delivers came out a pixel too large: 2049 instead of 2048 for a Canon
    /// portrait turned and cropped (until 0.9.0).
    @Test func aCroppedPictureHasTheLongEdgeThatWasAskedFor() throws {
        defer { picture.remove() }
        var settings = DevelopSettings()
        settings.crop = .init(x: 0.1815, y: 0, w: 0.8185, h: 0.8811, turns: 1)
        let straightened = DevelopSettings.Crop(x: 0.05, y: 0.1, w: 0.7, h: 0.6, angle: 3)
        var wrong: [String] = []
        for crop in [settings.crop!, straightened] {
            settings.crop = crop
            let natural = DevelopPipeline.outputSize(source: source, settings: settings, options: RenderOptions())
            for edge in stride(from: 101, to: Int(max(natural.width, natural.height)), by: 7) {
                let options = RenderOptions(maxPixelSize: edge)
                let rendered = try #require(RenderEngine.shared.develop(source, settings: settings, options: options))
                let size = CGSize(width: rendered.image.width, height: rendered.image.height)
                let expected = DevelopPipeline.outputSize(source: source, settings: settings, options: options)
                if Int(max(size.width, size.height)) != edge || size != expected {
                    wrong.append("\(edge): \(Int(size.width)) × \(Int(size.height)), expected \(expected)")
                }
            }
        }
        #expect(wrong.isEmpty, "\(wrong)")
    }

    @Test func aGradientChangesOneEndOfThePicture() throws {
        defer { picture.remove() }
        // Brighter from the left edge, fading out at 40 % of the width.
        let pixels = try develop {
            var mask = DevelopSettings.LocalAdjustment(kind: .linear)
            (mask.x1, mask.y1, mask.x2, mask.y2) = (0.1, 0.5, 0.4, 0.5)
            mask.exposure = 1
            $0.masks = [mask]
        }
        #expect(pixels.at(0.12, 0.5).g > 165)
        #expect(isClose(pixels.at(0.45, 0.5), TestPicture.grey))
        #expect(isClose(pixels.red, TestPicture.red))

        let radial = try develop {
            var mask = DevelopSettings.LocalAdjustment(kind: .radial)
            (mask.x1, mask.y1, mask.x2, mask.y2) = (0.75, 0.25, 0.1, 0.1)
            mask.saturation = -100
            mask.invert = true
            $0.masks = [mask]
        }
        // Inverted: the colour stays inside the circle and goes everywhere else.
        #expect(isClose(radial.red, TestPicture.red))
        #expect(abs(radial.blue.r - radial.blue.b) <= 6)
    }

    @Test func aSubjectMaskChangesTheSubjectOnly() throws {
        defer { picture.remove() }
        // The detector's part is played by a mask that calls the right half the subject.
        let half = CIImage(color: .white).cropped(to: CGRect(x: 50, y: 0, width: 50, height: 60))
            .composited(over: CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: 100, height: 60)))
        SubjectMask.shared.set(half, for: picture.url)

        let pixels = try develop {
            var mask = DevelopSettings.LocalAdjustment(kind: .subject)
            mask.saturation = -100
            mask.feather = 0
            $0.masks = [mask]
        }
        #expect(abs(pixels.red.r - pixels.red.g) <= 6)
        #expect(abs(pixels.blue.r - pixels.blue.b) <= 6)
        #expect(isClose(pixels.grey, TestPicture.grey))
        #expect(isClose(pixels.bright, (225, 225, 225)))

        // Inverted, the mask spares the subject.
        let inverted = try develop {
            var mask = DevelopSettings.LocalAdjustment(kind: .subject)
            mask.exposure = -2
            mask.feather = 0
            mask.invert = true
            $0.masks = [mask]
        }
        #expect(isClose(inverted.red, TestPicture.red))
        #expect(inverted.grey.g < 90)

        // A picture without a subject stays as it is.
        SubjectMask.shared.set(nil, for: picture.url)
        let untouched = try develop {
            var mask = DevelopSettings.LocalAdjustment(kind: .subject)
            mask.exposure = -2
            $0.masks = [mask]
        }
        #expect(isClose(untouched.grey, TestPicture.grey))
        #expect(isClose(untouched.red, TestPicture.red))
    }

    @Test func aBrushChangesWhereItPaintedOnly() throws {
        defer { picture.remove() }
        func brush(_ strokes: [DevelopSettings.BrushStroke]) throws -> Pixels {
            try develop {
                var mask = DevelopSettings.LocalAdjustment(kind: .brush)
                mask.exposure = 1
                mask.feather = 0
                mask.strokes = strokes
                $0.masks = [mask]
            }
        }
        // A stroke 30 pixels wide across the grey half.
        let line = DevelopSettings.BrushStroke(points: [CGPoint(x: 0.2, y: 0.3), CGPoint(x: 0.4, y: 0.3)], size: 0.05)
        let painted = try brush([line])
        #expect(painted.at(0.3, 0.3).g > 165)
        #expect(isClose(painted.at(0.3, 0.6), TestPicture.grey))
        #expect(isClose(painted.red, TestPicture.red))

        // Erasing takes the end away again and leaves the rest.
        let erased = try brush([line, .init(points: [CGPoint(x: 0.4, y: 0.3)], size: 0.1, erases: true)])
        #expect(isClose(erased.at(0.38, 0.3), TestPicture.grey))
        #expect(erased.at(0.25, 0.3).g > 165)
    }

    @Test func aStrokeLandsWhereItWasPaintedOnATurnedAndCroppedPicture() throws {
        defer { picture.remove() }
        let crop = DevelopSettings.Crop(x: 0.1, y: 0.15, w: 0.8, h: 0.7, angle: 7, turns: 1)
        let size = source.size
        // What the develop view does with a click at 40 % across, 30 % down.
        let clicked = CGPoint(x: 0.4, y: 0.3)
        let stroke = DevelopSettings.BrushStroke(points: [crop.sourcePoint(of: clicked, size: size)], size: 0.04)
        let plain = try develop { $0.crop = crop }
        let painted = try develop {
            $0.crop = crop
            var mask = DevelopSettings.LocalAdjustment(kind: .brush)
            mask.exposure = 2
            mask.feather = 0
            mask.strokes = [stroke]
            $0.masks = [mask]
        }
        let before = plain.at(clicked.x, clicked.y)
        let after = painted.at(clicked.x, clicked.y)
        let gain = (after.r - before.r) + (after.g - before.g) + (after.b - before.b)
        #expect(gain > 60)
        #expect(isClose(painted.at(0.6, 0.7), plain.at(0.6, 0.7)))
        #expect(isClose(painted.at(0.4, 0.6), plain.at(0.4, 0.6)))
    }

    @Test func aCachedDecodeDoesNotBypassTheProcessVersion() async throws {
        defer { picture.remove() }
        let session = DevelopSession(source: source)
        let options = RenderOptions(maxPixelSize: 300)
        let legacy = try #require(DevelopSettings(json: #"{"tone":{"contrast":30}}"#))
        let first = try #require(await session.frame(legacy, options: options))
        let future = try #require(DevelopSettings(json: #"{"process_version":9,"tone":{"contrast":30}}"#))
        let rejected = await session.frame(future, options: options)
        #expect(rejected == nil)
        let rendered = await PictureWork.run { [source] in
            RenderEngine.shared.develop(source, settings: future, options: options)
        }
        #expect(rendered == nil)
        let explicit = try #require(DevelopSettings(json: legacy.json))
        let last = try #require(await session.frame(explicit, options: options))
        #expect(isClose(Pixels(first.picture).grey, Pixels(last.picture).grey, within: 0))
    }

    @Test func aSessionGivesTheSamePictureAsOneRender() async throws {
        defer { picture.remove() }
        var settings = DevelopSettings()
        settings.tone.contrast = 30
        settings.tone.exposure = 0.5
        let session = DevelopSession(source: source)
        let first = try #require(await session.frame(settings, options: RenderOptions(maxPixelSize: 300)))
        settings.tone.saturation = -100
        let second = try #require(await session.frame(settings, options: RenderOptions(maxPixelSize: 300)))
        let direct = try #require(
            RenderEngine.shared.develop(source, settings: settings, options: RenderOptions(maxPixelSize: 300)))

        #expect(isClose(Pixels(second.picture).red, Pixels(direct).red, within: 2))
        #expect(isClose(Pixels(second.picture).grey, Pixels(direct).grey, within: 2))
        #expect(Pixels(first.picture).red.r > Pixels(second.picture).red.r)

        let histogram = try #require(second.histogram)
        #expect(histogram.luma.reduce(0, +) > 50_000)
        #expect(histogram.meanLuma > 0.3 && histogram.meanLuma < 0.8)
    }

    @Test func sharpeningAndNoiseReductionKeepSizeAndTone() throws {
        defer { picture.remove() }
        let pixels = try develop {
            $0.detail.sharpenAmount = 80
            $0.detail.noiseReduction = 60
        }
        #expect(pixels.width == 600 && pixels.height == 400)
        #expect(isClose(pixels.grey, TestPicture.grey))
        #expect(isClose(pixels.at(0.99, 0.01), TestPicture.red, within: 8))
    }
}

@Suite struct ColorGradeTests {
    @Test func aNeutralGradeChangesNoColour() {
        let grade = ColorGrade()
        #expect(grade.isNeutral)
        for color in [(0.0, 0.0, 0.0), (1.0, 1.0, 1.0), (0.5, 0.2, 0.9), (0.1, 0.8, 0.3)] {
            let result = ColorCube.apply(grade, r: color.0, g: color.1, b: color.2)
            #expect(abs(result.r - color.0) < 0.002 && abs(result.g - color.1) < 0.002 && abs(result.b - color.2) < 0.002)
        }
    }

    @Test func oklabGoesThereAndBack() {
        for color in [(0.2, 0.5, 0.9), (1.0, 1.0, 1.0), (0.0, 0.0, 0.0), (0.9, 0.1, 0.1)] {
            let back = ColorSpaceMath.linearP3(ColorSpaceMath.oklab(r: color.0, g: color.1, b: color.2))
            #expect(abs(back.r - color.0) < 0.0005 && abs(back.g - color.1) < 0.0005 && abs(back.b - color.2) < 0.0005)
        }
        // White has the lightness 1 and no colour.
        let white = ColorSpaceMath.oklab(r: 1, g: 1, b: 1)
        #expect(abs(white.l - 1) < 0.001 && abs(white.a) < 0.001 && abs(white.b) < 0.001)
    }

    @Test func aCurveRunsThroughItsPointsAndNeverTurnsBack() {
        let spline = Spline(points: [.init(x: 0, y: 0), .init(x: 0.25, y: 0.5), .init(x: 0.3, y: 0.52), .init(x: 1, y: 1)])
        #expect(abs(spline.value(at: 0.25) - 0.5) < 0.0001)
        #expect(abs(spline.value(at: 0.3) - 0.52) < 0.0001)
        var last = -1.0
        for step in 0...200 {
            let value = spline.value(at: Double(step) / 200)
            #expect(value >= last - 1e-9)
            last = value
        }
        // Left of the first and right of the last point the curve is flat.
        let clipped = Spline(points: [.init(x: 0.2, y: 0.1), .init(x: 0.8, y: 0.9)])
        #expect(clipped.value(at: 0) == 0.1)
        #expect(clipped.value(at: 1) == 0.9)
        // Fewer than two points are the straight line.
        #expect(abs(Spline(points: []).value(at: 0.37) - 0.37) < 0.0001)
    }

    @Test func toneNeverRunsBackwards() {
        for (contrast, whites, blacks, highlights) in [(100.0, 100.0, 100.0, 100.0), (-100, -100, -100, 0), (100, -100, 100, 100)] {
            var settings = DevelopSettings()
            settings.tone.contrast = contrast
            settings.tone.whites = whites
            settings.tone.blacks = blacks
            settings.tone.highlights = highlights
            let table = ColorGrade(settings).channelTables()[0]
            #expect(zip(table, table.dropFirst()).allSatisfy { $0 <= $1 })
            #expect(table.allSatisfy { $0 >= 0 && $0 <= 1 })
        }
    }

    @Test func theTableHasOneColourPerGridPoint() {
        var settings = DevelopSettings()
        settings.tone.saturation = -100
        let data = ColorCube.data(for: ColorGrade(settings), dimension: 8)
        #expect(data.count == 8 * 8 * 8 * 4 * MemoryLayout<Float>.size)
        let values = data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        // The last entry is white, and it stays white without saturation.
        #expect(abs(values[values.count - 4] - 1) < 0.01 && abs(values[values.count - 2] - 1) < 0.01)
        #expect(values[values.count - 1] == 1)
        // Pure red (the second entry of the first row at full red) has become grey.
        let red = Array(values[(7 * 4)..<(7 * 4 + 3)])
        #expect(abs(red[0] - red[1]) < 0.02 && abs(red[1] - red[2]) < 0.02)
    }
}
