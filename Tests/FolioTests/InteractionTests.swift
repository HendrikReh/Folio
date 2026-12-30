import FolioCatalog
import FolioCore
import FolioImport
import Foundation
import GRDB
import Testing
@testable import Folio

struct InteractionTimes {
    private(set) var samples: [Duration] = []

    mutating func record(_ duration: Duration) {
        samples.append(duration)
    }

    /// Nearest rank. Keep the first use separate from repeated interactions.
    var repeatedP95: Duration? {
        let repeated = samples.dropFirst().sorted()
        guard !repeated.isEmpty else { return nil }
        return repeated[(95 * repeated.count + 99) / 100 - 1]
    }

    func report(_ name: String) throws {
        let first = try #require(samples.first)
        let p95 = try #require(repeatedP95)
        func ms(_ d: Duration) -> Double {
            Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
        }
        print("interaction \(name) ms first=\(ms(first)) p95=\(ms(p95)) repeated=\(samples.dropFirst().map(ms))")
    }
}

@Test func interactionPercentileExcludesFirstUse() {
    var times = InteractionTimes()
    times.record(.seconds(10))
    #expect(times.repeatedP95 == nil)
    for i in (1...20).reversed() { times.record(.milliseconds(i)) }
    #expect(times.repeatedP95 == .milliseconds(19))
    times.record(.milliseconds(21))
    #expect(times.repeatedP95 == .milliseconds(20))
}

@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["FOLIO_INTERACTION_FIXTURE"] != nil))
@MainActor struct InteractionTests {
    static let trials = 0...20

    /// A fresh copy per scenario. Use the app's import queue and observers, but
    /// skip post-import preview generation and analysis when ending the load.
    func duringImport(_ measure: (AppModel, Catalog, Double) async throws -> Void) async throws {
        let machine = AboutInfo.current
        try #require(!machine.isDebugBuild, "Use -c release -Xswiftc -enable-testing")
        let path = try #require(ProcessInfo.processInfo.environment["FOLIO_INTERACTION_FIXTURE"])
        let baseline = try await InteractionLoad.baseline()
        let root = temporaryCatalogRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let photos = root.appending(path: "Batch")
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
        let catalog = try CatalogBackup.restore(of: URL(filePath: path).appending(path: "catalog.sqlite"),
                                                catalogURL: root.appending(path: "Bench.folio"))
        let valid = try await catalog.dbPool.read { db in
            try String.fetchAll(db, sql: "SELECT uuid FROM volume") == ["SCALE-VOLUME"]
                && Int.fetchOne(db, sql: "SELECT COUNT(*) FROM asset") == 100_000
        }
        try #require(valid, "Use a fresh 100000-photo ScaleTests fixture")
        let batchSize = 4096
        try await PictureWork.run {
            let seed = photos.appending(path: "0.jpg")
            try writeImage(seed, gray: 0.6, width: 3200)
            for i in 1..<batchSize {
                try FileManager.default.copyItem(at: seed, to: photos.appending(path: "\(i).jpg"))
            }
        }
        let model = AppModel(catalog: catalog)
        model.observeCatalog()
        try await waitUntil { model.library.isCurrent && !model.items.isEmpty }
        let task = try #require(model.jobs.startImport(catalog: catalog, previewLevel: .thumbnail) { importer, report in
            try await importer.addSelection([photos], progress: report)
        } finished: { failure in
            if let failure { Issue.record(Comment(rawValue: failure)) }
        })
        func finish() async {
            model.cancelImport()
            await task.value
            await model.pendingWrite?.value
            await model.session?.observations.finish()
        }
        do {
            try await waitUntil { (model.importProgress?.imported ?? 0) > 0 || !model.isImporting }
            let start = try #require(model.importProgress?.imported)
            try #require(start > 0 && model.isImporting)
            try await measure(model, catalog, baseline)
            let end = try #require(model.importProgress?.imported)
            try #require(model.isImporting && end < batchSize, "Import ended before measurement")
            try #require(model.importProgress?.errors.count == 0 && model.errorMessage == nil)
            print("interaction Release \(machine.mac) \(machine.architecture) macOS \(machine.system) imported=\(start)...\(end)")
        } catch {
            await finish()
            throw error
        }
        await finish()
    }

    @Test(.timeLimit(.minutes(5)))
    func gridReadDuringImport() async throws {
        var times = InteractionTimes()
        try await duringImport { _, catalog, baseline in
            let load = try InteractionLoad()
            for _ in Self.trials {
                // Exclude pool wait and main-actor delivery. This is a separate
                // control query, never subtracted from window response times.
                let (count, elapsed) = try await catalog.dbPool.read { db in
                    let start = ContinuousClock.now
                    let rows = try GridPhoto.fetchGrid(db, collapsingStacks: true)
                    return (rows.count, ContinuousClock.now - start)
                }
                try #require(count > 90_000)
                times.record(elapsed)
            }
            try load.report("database.grid", baseline: baseline)
        }
        try times.report("database.grid")
    }
}
