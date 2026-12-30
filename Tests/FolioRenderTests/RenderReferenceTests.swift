import CryptoKit
import FolioCore
import Foundation
import Metal
import Testing

@testable import FolioRender

/// Input chart and recipes are public. Only the optional camera case uses private data.
@Suite struct RenderReferenceTests {
    private static let platform = ProcessInfo.processInfo.operatingSystemVersionString
        + " / " + (MTLCreateSystemDefaultDevice()?.name ?? "no Metal device")

    private func samples(_ image: RenderedImage) -> [Int] {
        let p = Pixels(image)
        return [p.dark, p.bright, p.at(0.12, 0.5), p.grey, p.red, p.blue].flatMap { [$0.r, $0.g, $0.b] }
    }

    @Test func processOneChart() async throws {
        let picture = try TestPicture()
        defer { picture.remove() }
        try await PictureWork.run {
            let chart = try #require(RenderSource(url: picture.url))
            let engine = RenderEngine.shared
            var neutral = DevelopSettings()
            neutral.processVersion = 1
            let linear = try #require(engine.develop(chart, settings: neutral, colorSpace: LinearDNG.colorSpace, deep: true))
            let url = picture.directory.appending(path: "chart.dng")
            try LinearDNG.write(linear.image, to: url)
            let raw = try #require(RenderSource(url: url))
            #expect(raw.isRaw && raw.isLinearRaw && raw.isRendered)

            var color = neutral
            color.tone.contrast = 18
            color.tone.saturation = 25
            var masked = neutral
            var mask = DevelopSettings.LocalAdjustment(kind: .linear)
            (mask.x1, mask.y1, mask.x2, mask.y2) = (0.1, 0.5, 0.4, 0.5)
            mask.exposure = 1
            masked.masks = [mask]
            var mono = neutral
            mono.monochrome.mode = .monochrome
            mono.monochrome.use(.red)

            // Measured on 27.3 (26C62), Apple M4 Pro. Use the same
            // conversion allowance as isClose in the other render tests.
            func check(_ name: String, _ source: RenderSource, _ settings: DevelopSettings, _ expected: [Int]) throws {
                let image = try #require(engine.develop(source, settings: settings))
                #expect(image.image.width == 600 && image.image.height == 400)
                try compare(samples(image), expected, tolerance: 4, name: name,
                            sameSystem: Self.platform.contains("26C62") && Self.platform.hasSuffix("/ Apple M4 Pro"))
            }
            try check("linear DNG", raw, neutral, [
                30, 30, 30, 225, 225, 225, 128, 128, 128, 128, 128, 128, 200, 40, 40, 40, 59, 200])
            try check("color", chart, color, [
                27, 28, 28, 228, 227, 227, 128, 128, 128, 128, 128, 128, 222, 0, 0, 36, 25, 233])
            try check("gradient", chart, masked, [
                45, 45, 45, 255, 255, 255, 173, 173, 173, 146, 146, 146, 200, 40, 40, 40, 59, 200])
            try check("monochrome", chart, mono, [
                30, 30, 30, 225, 225, 225, 128, 128, 128, 128, 128, 128, 200, 200, 200, 40, 40, 40])
        }
    }

    private func compare(
        _ actual: [Int], _ expected: [Int], tolerance: Int, name: String, sameSystem: Bool
    ) throws {
        try #require(!expected.isEmpty && actual.count == expected.count)
        let deltas = zip(actual, expected).map { abs($0 - $1) }
        let peak = deltas.max() ?? 0
        let mean = Double(deltas.reduce(0, +)) / Double(deltas.count)
        let context = sameSystem ? "same platform" : "different platform, repeat on reference system"
        let report = "v1 \(Self.platform) \(name) \(context) max=\(peak) mean=\(mean) limit=\(tolerance)"
        print(report)
        #expect(peak <= tolerance, "\(report)")
    }

    private struct CameraReference: Codable {
        let version: Int
        let platform: String
        let samples: [String: [Int]]
    }

    /// Keep reference measurements local. Match inputs by content, so changing
    /// the sample set or replacing a file cannot masquerade as decoder drift.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["FOLIO_RAW_REFERENCE"] != nil))
    func cameraReference() async throws {
        let env = ProcessInfo.processInfo.environment
        let path = try #require(env["FOLIO_RAW_REFERENCE"])
        try #require(path.hasPrefix("/"))
        let file = URL(fileURLWithPath: path)
        let urls = RawSamples.files
        try #require(!urls.isEmpty)
        var values: [String: [Int]] = [:]
        for url in urls {
            let (id, grid) = try await PictureWork.run {
                let input = try Data(contentsOf: url, options: .mappedIfSafe)
                let id = Data(SHA256.hash(data: input)).base64EncodedString()
                let source = try #require(RenderSource(url: url))
                try #require(source.isRaw)
                var settings = DevelopSettings()
                settings.processVersion = 1
                let image = try #require(RenderEngine.shared.develop(
                    source, settings: settings, options: RenderOptions(maxPixelSize: 600)))
                let pixels = Pixels(image)
                var grid = [pixels.width, pixels.height]
                for y in 0..<4 {
                    for x in 0..<4 {
                        let p = pixels.at((Double(x) + 0.5) / 4, (Double(y) + 0.5) / 4)
                        grid += [p.r, p.g, p.b]
                    }
                }
                return (id, grid)
            }
            values[id] = grid
        }
        let current = CameraReference(version: 1, platform: Self.platform, samples: values)
        if env["FOLIO_RECORD_REFERENCE"] == "1" {
            let temporary = file.deletingLastPathComponent().appending(path: UUID().uuidString)
            try JSONEncoder().encode(current).write(to: temporary, options: .withoutOverwriting)
            defer { try? FileManager.default.removeItem(at: temporary) }
            try FileManager.default.moveItem(at: temporary, to: file)
            return
        }
        let baseline = try JSONDecoder().decode(CameraReference.self, from: Data(contentsOf: file))
        try #require(baseline.version == current.version)
        try #require(baseline.samples.keys == values.keys, "Different RAW fixtures")
        let sameSystem = baseline.platform == current.platform
        for (id, grid) in values {
            let expected = try #require(baseline.samples[id])
            try #require(grid.prefix(2) == expected.prefix(2))
            try compare(Array(grid.dropFirst(2)), Array(expected.dropFirst(2)), tolerance: 4,
                        name: "camera \(id.prefix(8))", sameSystem: sameSystem)
        }
    }
}
