import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import FolioCore
@testable import FolioRender

/// The RAW files in `assets/RAW` and the DNGs of DxO PureRAW in `assets/PureRAW…`.
/// The repository does not hold them (`/assets/` is ignored), so the tests that need
/// them only run where the folders have some. `FOLIO_ASSETS` names another `assets`
/// folder, for a worktree, which has none of its own.
///
/// The same as in the import tests' `RawSampleTests`: keep the two alike.
enum RawSamples {
    static let assets: URL =
        ProcessInfo.processInfo.environment["FOLIO_ASSETS"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "assets", directoryHint: .isDirectory)

    static let folder = assets.appending(path: "RAW", directoryHint: .isDirectory)

    /// Every RAW file in `assets/RAW`.
    static let allFiles: [URL] = rawFiles(in: folder)

    /// The RAW files the tests take. `assets/RAW` may hold hundreds of files, and every
    /// test over every one of them takes hours. So the tests take a few of each kind:
    /// of every camera, file type and way the file says which side is up, the first and
    /// the last by name. `FOLIO_ALL_SAMPLES=1` makes them take every file.
    static let files: [URL] =
        ProcessInfo.processInfo.environment["FOLIO_ALL_SAMPLES"] == "1" ? allFiles : chosen(from: allFiles)

    static var isAvailable: Bool { !files.isEmpty }

    private static func chosen(from all: [URL]) -> [URL] {
        Dictionary(grouping: all, by: kind)
            .values
            .flatMap { urls in urls.count <= 2 ? urls : [urls[0], urls[urls.count - 1]] }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Camera, file type and how the file tells which side is up: by its orientation
    /// tag, only in the camera's notes (a Canon in portrait with the automatic
    /// rotation switched off, see `CameraOrientation`), or not at all because it was
    /// held level.
    private static func kind(of url: URL) -> String {
        let properties = CGImageSourceCreateWithURL(url as CFURL, nil)
            .flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] }
        let tiff = properties?[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let model = tiff?[kCGImagePropertyTIFFModel] as? String ?? "?"
        let tag = properties?[kCGImagePropertyOrientation] as? Int ?? 1
        let way = (5...8).contains(tag) ? "tag" : CameraOrientation.read(from: url) != nil ? "notes" : "level"
        return "\(model) \(url.pathExtension.lowercased()) \(way)"
    }

    /// The folders of PureRAW's DNGs, one per version: `PureRAW4` and so on.
    static let pureRawFolders: [URL] =
        ((try? FileManager.default.contentsOfDirectory(at: assets, includingPropertiesForKeys: nil)) ?? [])
        .filter { $0.lastPathComponent.hasPrefix("PureRAW") }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

    /// Linear DNGs: demosaiced and denoised by PureRAW.
    static let pureRawFiles: [URL] = pureRawFolders.flatMap { rawFiles(in: $0) }

    private static func rawFiles(in folder: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { SupportedFormats.isRaw($0) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// The size the file itself states, upright. A Canon may say only in its maker
    /// notes which way that is.
    static func uprightSize(of url: URL) throws -> CGSize {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
        let height = try #require(properties[kCGImagePropertyPixelHeight] as? Int)
        let orientation =
            CameraOrientation.read(from: url).map { Int($0.rawValue) }
            ?? properties[kCGImagePropertyOrientation] as? Int ?? 1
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
    func open(_ url: URL) async throws -> RenderSource {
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
        #expect(max(rendered.image.width, rendered.image.height) == 400)

        // The crop that came out 2049 × 1471 for an export of 2048 until 0.9.0.
        settings.crop = .init(x: 0.1815, y: 0, w: 0.8185, h: 0.8811, turns: 1)
        let options = RenderOptions(maxPixelSize: 2048)
        let exported = try await develop(source, settings, options: options)
        let expected = DevelopPipeline.outputSize(source: source, settings: settings, options: options)
        #expect(max(exported.image.width, exported.image.height) == 2048)
        #expect(CGSize(width: exported.image.width, height: exported.image.height) == expected)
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
    /// The limit only ends a run that hangs. It counts the time these renders queue behind
    /// those of the other tests as well, which on a busy Mac has been more than a minute.
    @Test(.timeLimit(.minutes(10)))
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

/// The DNGs DxO PureRAW writes: demosaiced and denoised already, which the decoder
/// treats differently from a camera's RAW.
@Suite(.enabled(if: !RawSamples.pureRawFiles.isEmpty, "no DNG from DxO PureRAW in assets/PureRAW…"))
struct PureRawSampleTests {
    func open(_ url: URL) async throws -> RenderSource {
        try #require(await PictureWork.run { RenderSource(url: url) })
    }

    private func develop(
        _ source: RenderSource, _ settings: DevelopSettings = DevelopSettings(), longEdge: Int = 600,
        colorSpace: CGColorSpace = RenderEngine.displayP3, deep: Bool = false
    ) async throws -> RenderedImage {
        try #require(
            await PictureWork.run {
                RenderEngine.shared.develop(
                    source, settings: settings, options: RenderOptions(maxPixelSize: longEdge), colorSpace: colorSpace,
                    deep: deep)
            })
    }

    /// How much neighbouring pixels differ, on average: noise and fine detail.
    private func roughness(_ pixels: Pixels) -> Double {
        var sum = 0
        var count = 0
        for row in stride(from: pixels.height / 4, to: pixels.height * 3 / 4, by: 3) {
            for column in stride(from: pixels.width / 4, to: pixels.width * 3 / 4, by: 3) {
                let here = pixels.at((Double(column) + 0.5) / Double(pixels.width), (Double(row) + 0.5) / Double(pixels.height))
                let next = pixels.at((Double(column) + 1.5) / Double(pixels.width), (Double(row) + 0.5) / Double(pixels.height))
                sum += abs(here.r - next.r) + abs(here.g - next.g) + abs(here.b - next.b)
                count += 3
            }
        }
        return Double(sum) / Double(max(count, 1))
    }

    @Test(arguments: RawSamples.pureRawFiles)
    func aPureRawDngIsALinearRawThatComesOutUpright(_ url: URL) async throws {
        let source = try await open(url)
        #expect(source.isRaw && source.isLinearRaw)
        // Its colours are the scene's, like a camera's: the decoder gives them its look.
        #expect(!source.isRendered)
        // The decoder takes no noise out of a linear DNG; the pipeline does.
        #expect(!source.decoderReducesNoise)
        let rendered = try await develop(source)
        let size = try RawSamples.uprightSize(of: url)
        #expect(max(rendered.image.width, rendered.image.height) == 600)
        let ratio = Double(rendered.image.width) / Double(rendered.image.height)
        #expect(abs(ratio / (size.width / size.height) - 1) < 0.02, "\(rendered.image.width) × \(rendered.image.height)")
    }

    @Test func noiseReductionWorksOnAPureRawDng() async throws {
        let source = try await open(try #require(RawSamples.pureRawFiles.first))
        var settings = DevelopSettings()
        settings.detail.noiseReduction = 100
        let plain = roughness(Pixels(try await develop(source, longEdge: 2000)))
        let calm = roughness(Pixels(try await develop(source, settings, longEdge: 2000)))
        #expect(calm < plain * 0.95, "\(plain) → \(calm)")
    }

    /// The way from a PureRAW DNG to a DNG of Folio's own and back changes nothing
    /// visible, also in the bright, strong colours of a sunlit yellow.
    @Test(arguments: RawSamples.pureRawFiles, [1200, 1024])
    func aDevelopedPureRawDngComesBackFromALinearDng(_ url: URL, longEdge: Int) async throws {
        let source = try await open(url)
        var settings = DevelopSettings()
        settings.tone.exposure = 0.3
        settings.tone.contrast = 20
        settings.tone.vibrance = 30
        // A 3:2 frame has an integral short side at 1200 and a fractional one at 1024.
        let linear = try await develop(source, settings, longEdge: longEdge, colorSpace: LinearDNG.colorSpace, deep: true)
        let written = FileManager.default.temporaryDirectory.appending(path: "folio-\(UUID().uuidString).dng")
        defer { try? FileManager.default.removeItem(at: written) }
        try await PictureWork.run {
            try LinearDNG.write(linear.image, originalFileName: url.lastPathComponent, to: written)
        }

        let again = try await open(written)
        #expect(again.isRendered)
        let back = Pixels(try await develop(again, longEdge: longEdge, colorSpace: RenderEngine.sRGB))
        // The picture as it went into the file, shown in sRGB.
        let before = Pixels(linear)
        #expect(back.width == before.width && back.height == before.height)
        var worst = 0
        let samples = [0.0] + Array(stride(from: 0.025, to: 1, by: 0.05)) + [1.0]
        for y in samples {
            for x in samples {
                let (a, b) = (back.at(x, y), before.at(x, y))
                worst = max(worst, abs(a.r - b.r), abs(a.g - b.g), abs(a.b - b.b))
            }
        }
        #expect(worst <= 2)
    }
}
