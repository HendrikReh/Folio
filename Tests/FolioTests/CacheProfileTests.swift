import AppKit
import Darwin
import FolioCore
import FolioImport
import Testing
@testable import Folio

/// Replay the grid's loader requests in scroll order. Weak references tell
/// whether the cache returned the same image without keeping any entry alive.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["FOLIO_CACHE_PROFILE"] == "1"))
@MainActor struct CacheProfileTests {
    private final class Entry {
        weak var image: NSImage?
    }

    private static func memory() throws -> rusage_info_v4 {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) }
        }
        try #require(result == 0)
        return info
    }

    @Test(.timeLimit(.minutes(5)))
    func scrollingAndSwitchingTileSizes() async throws {
        let machine = AboutInfo.current
        try #require(!machine.isDebugBuild, "Use a Release build")
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PreviewStore(root: root.appending(path: "previews"))
        let source = root.appending(path: "seed.jpg")
        let ids = (0..<128).map { String(format: "%08x", $0) }
        try await PictureWork.run {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try writeImage(source, gray: 0.6, width: 3200)
            for level in [PreviewLevel.thumbnail, .standard] {
                let frame = try #require(PreviewRenderer.render(source, level: level))
                let seed = try PreviewRenderer.store(frame, as: level, for: ids[0], in: store)
                for id in ids.dropFirst() {
                    let url = store.url(for: id, level: level)
                    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try FileManager.default.copyItem(at: seed, to: url)
                }
            }
        }
        let loader = ThumbnailLoader()
        var entries: [Int: [String: Entry]] = [:]
        let baseline = try Self.memory().ri_phys_footprint
        print("cache \(machine.mac) macOS \(machine.system) initialBytes=\(baseline)")
        for pixels in [320, 1024, 320, 1024] {
            var hits = 0
            var repeated = 0
            var sampled = baseline
            let start = ContinuousClock.now
            for id in ids + Array(ids.reversed()) {
                let image: NSImage?
                if pixels == 320 {
                    image = await loader.image(for: store.thumbnailURL(for: id))
                } else {
                    image = await loader.standardImage(for: id, in: store, pixels: pixels, stamp: nil)
                }
                let loaded = try #require(image)
                if let entry = entries[pixels]?[id] {
                    if entry.image === loaded { hits += 1 } else { repeated += 1 }
                    entry.image = loaded
                } else {
                    let entry = Entry()
                    entry.image = loaded
                    entries[pixels, default: [:]][id] = entry
                }
                sampled = max(sampled, try Self.memory().ri_phys_footprint)
            }
            let ms = (ContinuousClock.now - start) / .milliseconds(1)
            let requests = 2 * ids.count
            #expect(entries[pixels]?.count == ids.count)
            print("cache pixels=\(pixels) ms=\(ms) hits=\(hits)/\(requests) redecodes=\(repeated) sampledBytes=\(sampled)")
        }
        var render = InteractionTimes()
        for i in 0...20 {
            let duration = try await PictureWork.run {
                var settings = DevelopSettings()
                settings.tone.exposure = i.isMultiple(of: 2) ? 1 : -1
                let start = ContinuousClock.now
                let frame = try #require(PreviewRenderer.render(source, level: .standard, settings: settings))
                let elapsed = ContinuousClock.now - start
                try #require(frame.image.width == PreviewStore.standardPixelSize)
                return elapsed
            }
            render.record(duration)
        }
        try render.report("cache.render")
        print("cache processPeakBytes=\(try Self.memory().ri_lifetime_max_phys_footprint)")
    }
}
