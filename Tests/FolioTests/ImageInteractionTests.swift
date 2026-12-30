import AppKit
import FolioCatalog
import FolioCore
import Testing
@testable import Folio

extension InteractionTests {
    @Test(.timeLimit(.minutes(5)))
    func loupeResponseDuringImport() async throws {
        var cold = InteractionTimes()
        var warm = InteractionTimes()
        try await inWindowDuringImport { model, catalog, content, baseline in
            // The scale catalog has offline RAWs. Only the newly imported
            // JPEGs have originals. Leave gaps for neighbour prefetch.
            try await waitUntil { model.items.suffix(64).allSatisfy { $0.fileName.hasSuffix(".jpg") } }
            let batch = Array(model.items.suffix(64))
            let targets = Self.trials.map { batch[$0 * 3] }
            model.select([batch[63].id], clicked: batch[63].id)
            model.setViewMode(.loupe)
            @MainActor func loupe(_ view: NSView) -> LoupeNSView? {
                if let view = view as? LoupeNSView { return view }
                for child in view.subviews {
                    if let found = loupe(child) { return found }
                }
                return nil
            }
            @MainActor func picture() -> CGImage? {
                content.layoutSubtreeIfNeeded()
                let scroll = loupe(content)?.subviews.compactMap { $0 as? NSScrollView }.first
                guard let contents = scroll?.documentView?.layer?.contents,
                    CFGetTypeID(contents as CFTypeRef) == CGImage.typeID else { return nil }
                return (contents as! CGImage)
            }
            try await waitUntil { picture()?.width == PreviewStore.standardPixelSize }
            let view = try #require(loupe(content))
            defer { view.recordLoad = nil }
            for cached in [false, true] {
                let load = try InteractionLoad()
                for (i, target) in targets.enumerated() {
                    try #require(catalog.previews.has(.standard, for: target.uuid) == cached)
                    let previous = try #require(picture())
                    let trace = InteractionTrace()
                    view.recordLoad = trace.mark
                    let start = ContinuousClock.now
                    trace.measure { model.select([target.id], clicked: target.id) }
                    try await waitUntil(interval: .milliseconds(1), state: "loupe \(target.fileName)") {
                        guard model.focusedDetail?.id == target.id, let image = picture() else { return false }
                        return image !== previous && image.width == PreviewStore.standardPixelSize
                    }
                    let end = ContinuousClock.now
                    try trace.report(cached ? "window.loupe.hit" : "window.loupe.miss",
                                     trial: i, from: start, to: end,
                                     through: cached ? InteractionTrace.hit : InteractionTrace.miss)
                    let elapsed = end - start
                    if cached { warm.record(elapsed) } else { cold.record(elapsed) }
                }
                try load.report(cached ? "window.loupe.hit" : "window.loupe.miss", baseline: baseline)
                // The loupe writes a missing preview after showing it.
                try await waitUntil { targets.allSatisfy { catalog.previews.has(.standard, for: $0.uuid) } }
            }
        }
        try cold.report("window.loupe.miss")
        try warm.report("window.loupe.hit")
    }

    @Test(.timeLimit(.minutes(5)))
    func developResponseDuringImport() async throws {
        var times = InteractionTimes()
        try await inWindowDuringImport { model, _, content, baseline in
            try await waitUntil { model.items.last?.fileName.hasSuffix(".jpg") == true }
            let photo = try #require(model.items.last)
            model.select([photo.id], clicked: photo.id)
            model.setViewMode(.develop)
            let develop = model.develop
            content.layoutSubtreeIfNeeded()
            let patch = NSRect(x: content.bounds.midX - 1, y: content.bounds.midY - 1, width: 2, height: 2)
            let bitmap = try #require(content.bitmapImageRepForCachingDisplay(in: patch))
            @MainActor func red() -> CGFloat? {
                content.layoutSubtreeIfNeeded()
                content.cacheDisplay(in: patch, to: bitmap)
                return bitmap.colorAt(x: 0, y: 0)?.usingColorSpace(.sRGB)?.redComponent
            }
            try await waitUntil { develop.assetId == photo.id && develop.picture != nil && (red() ?? 0) > 0.4 }
            let load = try InteractionLoad()
            for i in Self.trials {
                let darker = i.isMultiple(of: 2)
                let previous = try #require(develop.picture)
                let trace = InteractionTrace()
                let start = ContinuousClock.now
                develop.change { $0.tone.exposure = darker ? -3 : 1 }
                trace.mark(.requested)
                try await waitUntil(interval: .milliseconds(1), state: "develop red \(String(describing: red()))") {
                    guard let frame = develop.picture, frame !== previous else { return false }
                    trace.mark(.frame)
                    guard let value = red() else { return false }
                    return darker ? value < 0.4 : value > 0.6
                }
                let end = ContinuousClock.now
                times.record(end - start)
                try trace.report("window.develop", trial: i, from: start, to: end, through: [.requested, .frame])
            }
            try load.report("window.develop", baseline: baseline)
        }
        try times.report("window.develop")
    }
}
