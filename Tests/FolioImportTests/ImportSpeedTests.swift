import FolioCore
import Foundation
import Synchronization
import Testing

@testable import FolioCatalog
@testable import FolioImport
@testable import FolioRender

/// Imports a folder again and again and shows photos from it at the same time. It measures
/// how fast the import is and how long the loupe and Develop take beside it, for several
/// numbers of files at once; 0 means without an import. Runs only with
/// `FOLIO_IMPORT_FIXTURE`, a folder of photos, and changes nothing in it. See the Test Manual.
private enum Setup {
    static let environment = ProcessInfo.processInfo.environment
    static let folder = environment["FOLIO_IMPORT_FIXTURE"].map { URL(filePath: $0, directoryHint: .isDirectory) }
    static let limits = (environment["FOLIO_IMPORT_LIMITS"] ?? "0,4,10").split(separator: ",").compactMap { Int($0) }
    static let rounds = Int(environment["FOLIO_IMPORT_ROUNDS"] ?? "3") ?? 3
    /// Reads the files from their volume every time, as a first import does.
    static let isCold = environment["FOLIO_IMPORT_COLD"] == "1"
}

@Suite(.enabled(if: Setup.folder != nil, "FOLIO_IMPORT_FIXTURE is not set"), .serialized)
struct ImportSpeedTests {
    @Test(.timeLimit(.minutes(30))) func importBesideTheLoupe() async throws {
        let folder = try #require(Setup.folder)
        let extra = Setup.environment["FOLIO_LOUPE_FIXTURE"].map { URL(filePath: $0, directoryHint: .isDirectory) }
        let all = try Scanner.scan(folder).map(\.url).sorted { $0.path < $1.path }
        let shown = stride(from: 0, to: all.count, by: max(1, all.count / 6)).map { all[$0] }
            + (try extra.map { try Scanner.scan($0).map(\.url).prefix(4) } ?? [])
        var speed: [Int: [Double]] = [:], times: [Int: [String: [Double]]] = [:], memory: [Int: Double] = [:]
        // The first run only fills the file cache.
        for (round, limits) in ([[14]] + Array(repeating: Setup.limits, count: Setup.rounds)).enumerated() {
            for limit in limits {
                let isDone = Mutex(false), counted = Mutex((photos: 0, seconds: 0.0)), peak = Mutex(0.0)
                async let imports: Void = {
                    while limit > 0, !isDone.withLock({ $0 }) {
                        let root = FileManager.default.temporaryDirectory.appending(path: "folio-speed-\(UUID().uuidString)")
                        defer { try? FileManager.default.removeItem(at: root) }
                        var importer = Importer(catalog: try Catalog(url: root.appending(path: "Speed.folio")))
                        importer.concurrency = limit
                        if Setup.isCold { all.forEach(Self.dropFromCache) }
                        let read = Self.usage().ri_diskio_bytesread
                        let start = ContinuousClock.now
                        let result = try await importer.addFolder(folder)
                        let seconds = (ContinuousClock.now - start) / .seconds(1)
                        #expect(result.failed == 0 && result.imported == all.count)
                        if Setup.isCold {
                            let bytes = Double(Self.usage().ri_diskio_bytesread - read)
                            print(String(format: "COLD %d: %.0f photos/s, %.1f MB per photo", limit, Double(all.count) / seconds, bytes / 1e6 / Double(all.count)))
                        }
                        counted.withLock { $0 = ($0.photos + result.imported, $0.seconds + seconds) }
                    }
                }()
                try await Task.sleep(for: .milliseconds(300))
                for url in shown {
                    let kind = url.pathExtension.lowercased()
                    let source = try #require(RenderSource(url: url))
                    var settings = DevelopSettings()
                    let session = DevelopSession(source: source)
                    let loupe = await ContinuousClock().measure {
                        _ = await PictureWork.run(qos: .userInitiated) { PreviewRenderer.render(url, level: .standard) }
                    }
                    let open = await ContinuousClock().measure {
                        _ = await session.frame(settings, options: RenderOptions(maxPixelSize: 2000))
                    }
                    var steps: [Double] = []
                    for step in 1...5 {
                        settings.tone.exposure = Double(step) / 10
                        let changed = settings
                        steps.append(await ContinuousClock().measure {
                            _ = await session.frame(changed, options: RenderOptions(maxPixelSize: 2000))
                        } / .milliseconds(1))
                    }
                    peak.withLock { $0 = max($0, Self.footprint()) }
                    guard round > 0 else { continue }
                    times[limit, default: [:]]["loupe \(kind)", default: []].append(loupe / .milliseconds(1))
                    times[limit, default: [:]]["develop", default: []].append(open / .milliseconds(1))
                    times[limit, default: [:]]["step", default: []] += steps
                }
                isDone.withLock { $0 = true }
                try await imports
                guard round > 0 else { continue }
                let (photos, seconds) = counted.withLock { $0 }
                if seconds > 0 { speed[limit, default: []].append(Double(photos) / seconds) }
                memory[limit] = max(memory[limit] ?? 0, peak.withLock { $0 })
            }
        }
        for limit in Setup.limits {
            let rates = (speed[limit] ?? []).map { String(format: "%.0f", $0) }.joined(separator: " ")
            let views = (times[limit] ?? [:]).sorted { $0.key < $1.key }.map { view, values in
                let sorted = values.sorted()
                return String(
                    format: "%@ %.0f/%.0f/%.0f", view, sorted[sorted.count / 2], sorted[sorted.count * 9 / 10], sorted.last!)
            }
            print("AT ONCE \(limit): \(rates) photos/s, ms median/90%/most: \(views.joined(separator: ", ")), "
                + String(format: "%.1f GB", memory[limit] ?? 0))
        }
    }

    private static func footprint() -> Double { Double(usage().ri_phys_footprint) / 1e9 }

    private static func usage() -> rusage_info_v4 {
        var info = rusage_info_v4()
        _ = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) }
        }
        return info
    }

    private static func dropFromCache(_ url: URL) {
        let file = open(url.path, O_RDONLY)
        guard file >= 0 else { return }
        defer { close(file) }
        let size = Int(lseek(file, 0, SEEK_END))
        guard size > 0, let map = mmap(nil, size, PROT_READ, MAP_SHARED, file, 0), map != MAP_FAILED else { return }
        msync(map, size, MS_INVALIDATE)
        munmap(map, size)
    }
}
