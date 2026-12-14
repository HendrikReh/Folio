import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import FolioCore
@testable import FolioRender

/// The RAW files in `assets/RAW`. The repository does not hold them (`/assets/` is
/// ignored), so the tests that need them only run where the folder has some.
enum RawSamples {
    static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "assets/RAW", directoryHint: .isDirectory)

    static let files: [URL] =
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
        .filter { SupportedFormats.isRaw($0) }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

    static var isAvailable: Bool { !files.isEmpty }

    /// The size the file itself states, upright.
    static func uprightSize(of url: URL) throws -> CGSize {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
        let height = try #require(properties[kCGImagePropertyPixelHeight] as? Int)
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        return (5...8).contains(orientation)
            ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }
}

/// Developing real RAW files: what the generated JPEGs and PNGs of the other tests
/// cannot show, because only a RAW goes through `CIRAWFilter`.
///
/// Every render goes through `PictureWork`, as in the app: the test cases run side by
/// side on Swift's task pool, and RAW renders that block all of its threads never finish.
@Suite(.enabled(if: RawSamples.isAvailable, "no RAW files in assets/RAW"))
struct RawSampleTests {
    private func open(_ url: URL) async throws -> RenderSource {
        try #require(await PictureWork.run { RenderSource(url: url) })
    }

    private func develop(
        _ source: RenderSource, _ settings: DevelopSettings, options: RenderOptions = RenderOptions(maxPixelSize: 600),
        deep: Bool = false
    ) async throws -> RenderedImage {
        try #require(
            await PictureWork.run { RenderEngine.shared.develop(source, settings: settings, options: options, deep: deep) })
    }

    private func develop(
        _ url: URL, _ change: (inout DevelopSettings) -> Void = { _ in }
    ) async throws -> RenderedImage {
        var settings = DevelopSettings()
        change(&settings)
        return try await develop(try await open(url), settings)
    }

    /// The mean of each channel, 0 … 255.
    private func mean(_ rendered: RenderedImage) throws -> (r: Double, g: Double, b: Double) {
        let histogram = try #require(Histogram(rendered))
        func mean(_ counts: [Int]) -> Double {
            Double(counts.enumerated().reduce(0) { $0 + $1.offset * $1.element }) / Double(max(counts.reduce(0, +), 1))
        }
        return (mean(histogram.red), mean(histogram.green), mean(histogram.blue))
    }

    @Test(arguments: RawSamples.files)
    func aRawIsReadUprightWithTheCamerasWhiteBalance(_ url: URL) async throws {
        let source = try await open(url)
        #expect(source.isRaw)
        #expect(!source.isLinearRaw)
        #expect(source.size == (try RawSamples.uprightSize(of: url)))
        let asShot = try #require(source.asShot)
        #expect(DevelopSettings.WhiteBalance.temperatureRange.contains(asShot.temperature))
        #expect(DevelopSettings.WhiteBalance.tintRange.contains(asShot.tint))
    }

    @Test(arguments: RawSamples.files)
    func aRawDevelopsToAPictureOfTheSizeAskedFor(_ url: URL) async throws {
        let source = try await open(url)
        let rendered = try await develop(url)
        let image = rendered.image
        #expect(max(image.width, image.height) == 600)
        let expected = 600 * min(source.size.width, source.size.height) / max(source.size.width, source.size.height)
        #expect(abs(Double(min(image.width, image.height)) - expected) <= 1)
        #expect((image.width > image.height) == (source.size.width > source.size.height))
        // A picture, not a black or a white frame.
        let histogram = try #require(Histogram(rendered))
        #expect((0.05...0.95).contains(histogram.meanLuma))
        #expect(histogram.clipping.shadows < 0.5 && histogram.clipping.highlights < 0.5)
    }

    @Test(arguments: RawSamples.files)
    func exposureAndWhiteBalanceReachTheRawDecoder(_ url: URL) async throws {
        let source = try await open(url)
        let neutral = try #require(Histogram(try await develop(url))).meanLuma
        let brighter = try #require(Histogram(try await develop(url) { $0.tone.exposure = 1 })).meanLuma
        let darker = try #require(Histogram(try await develop(url) { $0.tone.exposure = -1 })).meanLuma
        #expect(brighter > neutral + 0.05)
        #expect(darker < neutral - 0.05)

        // The camera's white balance is what no setting gives.
        let start = source.startingWhiteBalance
        let asShot = try mean(try await develop(url) { $0.whiteBalance = start })
        let plain = try mean(try await develop(url))
        #expect(abs(asShot.r - plain.r) < 1.5 && abs(asShot.b - plain.b) < 1.5)

        let warm = try mean(try await develop(url) { $0.whiteBalance = .init(temperature: start.temperature * 1.4, tint: start.tint) })
        let cool = try mean(try await develop(url) { $0.whiteBalance = .init(temperature: start.temperature / 1.4, tint: start.tint) })
        #expect(warm.r / warm.b > plain.r / plain.b * 1.1)
        #expect(cool.r / cool.b < plain.r / plain.b / 1.1)
    }

    @Test(arguments: RawSamples.files)
    func toneAndColourSettingsApplyToARaw(_ url: URL) async throws {
        let plain = try mean(try await develop(url))
        let grey = try mean(try await develop(url) { $0.tone.saturation = -100 })
        #expect(abs(grey.r - grey.g) < 2 && abs(grey.g - grey.b) < 2)
        #expect(abs(plain.r - plain.b) > 2 || abs(plain.r - plain.g) > 2)

        let lifted = try #require(Histogram(try await develop(url) { $0.tone.shadows = 80 })).meanLuma
        #expect(lifted > (try #require(Histogram(try await develop(url))).meanLuma))

        // Noise reduction and sharpening change detail, not size or tone.
        let detailed = try await develop(url) {
            $0.detail.noiseReduction = 80
            $0.detail.colorNoiseReduction = 80
            $0.detail.sharpenAmount = 60
        }
        let detail = try mean(detailed)
        #expect(max(detailed.image.width, detailed.image.height) == 600)
        #expect(abs(detail.g - plain.g) < 6)
    }

    @Test(arguments: RawSamples.files)
    func cropAndTurnWorkOnTheUprightRaw(_ url: URL) async throws {
        let source = try await open(url)
        var settings = DevelopSettings()
        settings.crop = .init(x: 0.25, y: 0.25, w: 0.5, h: 0.5, turns: 1)
        // A quarter turn swaps the sides of the half-size crop.
        #expect(
            DevelopPipeline.outputSize(source: source, settings: settings, options: RenderOptions())
                == CGSize(width: (source.size.height / 2).rounded(), height: (source.size.width / 2).rounded()))
        let rendered = try await develop(source, settings, options: RenderOptions(maxPixelSize: 400))
        #expect((rendered.image.width > rendered.image.height) == (source.size.height > source.size.width))
    }

    @Test(arguments: RawSamples.files)
    func everyPixelComesOutAtFullSize(_ url: URL) async throws {
        let source = try await open(url)
        let rendered = try await develop(source, DevelopSettings(), options: RenderOptions(), deep: true)
        #expect(rendered.image.width == Int(source.size.width))
        #expect(rendered.image.height == Int(source.size.height))
        #expect(rendered.image.bitsPerComponent == 16)
    }

    @Test(arguments: RawSamples.files)
    func aSessionGivesTheSamePictureAsOneRender(_ url: URL) async throws {
        let source = try await open(url)
        var settings = DevelopSettings()
        settings.tone.exposure = 0.5
        settings.tone.contrast = 30
        let options = RenderOptions(maxPixelSize: 600)
        let once = Pixels(try await develop(source, settings, options: options))

        let session = DevelopSession(source: source)
        // A first frame with other settings, so the second one starts from the kept decode.
        _ = await session.frame(DevelopSettings(), options: options)
        var first = DevelopSettings()
        first.tone.exposure = 0.5
        _ = await session.frame(first, options: options)
        let frame = try #require(await session.frame(settings, options: options))
        let kept = Pixels(frame.picture)

        #expect(kept.width == once.width && kept.height == once.height)
        for (x, y) in [(0.2, 0.2), (0.5, 0.5), (0.8, 0.3), (0.3, 0.8), (0.7, 0.7)] {
            #expect(isClose(kept.at(x, y), once.at(x, y), within: 6))
        }
    }

    /// What `PictureWork` is for: more RAW renders at once than the task pool has threads.
    @Test(.timeLimit(.minutes(2)))
    func manyRawRendersAtOnceAllFinish() async throws {
        let files = RawSamples.files
        let sizes = await withTaskGroup(of: Int?.self) { group in
            for index in 0..<32 {
                group.addTask {
                    await PictureWork.run {
                        RenderSource(url: files[index % files.count])
                            .flatMap { RenderEngine.shared.develop($0, settings: DevelopSettings(), options: RenderOptions(maxPixelSize: 300)) }
                            .map { max($0.image.width, $0.image.height) }
                    }
                }
            }
            var sizes: [Int?] = []
            for await size in group { sizes.append(size) }
            return sizes
        }
        #expect(sizes.count == 32)
        #expect(sizes.allSatisfy { $0 == 300 })
    }
}
