import FolioCatalog
import FolioCore
import FolioImport
import Foundation
import GRDB
import Testing

@testable import Folio

/// Which catalog Folio starts with, and switching to another one. Nothing here quits or
/// starts an app, and the settings are in a domain of their own.
@MainActor
@Suite struct CatalogHistoryTests {
    let root: URL
    let domain = "folio-tests-\(UUID().uuidString)"
    let history: CatalogHistory

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: domain, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        history = CatalogHistory(
            environment: ["FOLIO_SHARED": root.appending(path: "Shared.sqlite").path],
            defaults: try #require(UserDefaults(suiteName: domain)),
            defaultURL: root.appending(path: "Folio.folio", directoryHint: .isDirectory),
            trust: CatalogTrust(directory: root.appending(path: "Trust")))
    }

    private func clean() {
        history.defaults.removePersistentDomain(forName: domain)
        try? FileManager.default.removeItem(at: root)
    }

    private func place(_ name: String) -> URL { root.appending(path: "\(name).folio", directoryHint: .isDirectory) }

    private func makeCatalog(_ name: String) throws -> URL {
        try Catalog.create(at: place(name))
        return place(name)
    }

    private func names(_ urls: [URL]) -> [String] { urls.map(Catalog.name) }

    /// A model that notes quitting and restarting instead of doing it.
    private func model(_ log: Log = Log(), _ history: CatalogHistory? = nil) -> AppModel {
        let model = AppModel(history: history ?? self.history)
        model.quit = { log.quits += 1 }
        model.relaunch = { log.starts.append($0) }
        return model
    }

    @MainActor final class Log {
        var quits = 0
        var starts: [[String: String]] = []
    }

    @Test func onlyTheVeryFirstStartMakesACatalog() throws {
        defer { clean() }
        #expect(history.start == .create(history.defaultURL))
        // Someone who updates has the catalog but no list yet.
        try Catalog.create(at: history.defaultURL)
        #expect(history.start == .open(history.defaultURL))
        history.note(place("Family"))
        #expect(CatalogHistory.isSame(history.start.url, place("Family")))
        #expect(history.start != .create(history.start.url))
    }

    @Test func theListHasEachCatalogOnceAndTheLatestFirst() throws {
        defer { clean() }
        let first = try makeCatalog("First")
        history.note(first)
        history.note(place("Second"))
        let link = root.appending(path: "Link.folio")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: first)
        history.note(link)
        #expect(names(history.recent) == ["Link", "Second"])
        for number in 1...20 { history.note(place("\(number)")) }
        #expect(history.recent.count == CatalogHistory.limit)
        #expect(names(history.recent).first == "20")
        history.clear(keeping: first)
        #expect(names(history.recent) == ["First"])
    }

    @Test func aTrialRemembersNothing() throws {
        defer { clean() }
        history.note(place("Real"))
        var trial = history
        trial.environment = ["FOLIO_CATALOG": place("Demo").path, "FOLIO_LANGUAGE": "de", "HOME": "/tmp"]
        #expect(trial.recent.isEmpty)
        #expect(CatalogHistory.isSame(trial.start.url, place("Demo")))
        trial.note(place("Demo"))
        trial.clear(keeping: nil)
        #expect(names(history.recent) == ["Real"])

        // The next instance stays a trial, and a normal one stays normal.
        let passed = trial.environment(for: place("Next"))
        #expect(passed.keys.sorted() == ["FOLIO_CATALOG", "FOLIO_LANGUAGE"])
        #expect(CatalogHistory.isSame(URL(filePath: passed["FOLIO_CATALOG"] ?? ""), place("Next")))
        #expect(history.environment(for: place("Next")).keys.sorted() == ["FOLIO_SHARED"])
    }

    @Test func aMissingCatalogIsAskedAboutAndNotMade() async throws {
        defer { clean() }
        let lost = place("Lost")
        history.note(lost)
        let log = Log()
        let model = model(log)
        await model.openCatalog()
        #expect(model.catalog == nil && model.catalogProblem?.isMissing == true)
        #expect(model.scopeTitle == AppInfo.name)
        #expect(!FileManager.default.fileExists(atPath: lost.path))
        #expect(names(history.recent) == ["Lost"])

        // Its volume is back. Without an open catalog no restart is needed.
        try Catalog.create(at: lost)
        model.retryCatalog()
        try await waitUntil { model.catalog != nil }
        #expect(model.catalogProblem == nil && model.errorMessage == nil)
        #expect(log.quits == 0 && log.starts.isEmpty)
        #expect(model.scopeSubtitle.hasSuffix("· Lost"))
        await model.pendingWrite?.value
    }

    @Test func aDamagedCatalogIsNamedAndAnotherCanBeOpened() async throws {
        defer { clean() }
        let damaged = place("Damaged")
        try FileManager.default.createDirectory(at: damaged, withIntermediateDirectories: false)
        let content = Data(repeating: 7, count: 8192)
        try content.write(to: damaged.appending(path: "catalog.sqlite"))
        history.note(damaged)
        let good = try makeCatalog("Good")
        let model = model()
        await model.openCatalog()
        #expect(model.catalogProblem?.isMissing == false)
        #expect(model.catalogProblem?.message == CatalogError.damagedCatalog(damaged).localizedDescription)
        #expect(try Data(contentsOf: damaged.appending(path: "catalog.sqlite")) == content)

        model.open(catalogAt: good)
        try await waitUntil { model.catalog != nil }
        #expect(names(history.recent) == ["Good", "Damaged"])
        await model.pendingWrite?.value
    }

    @Test func aCatalogFromTheFinderIsOpenedAtLaunch() async throws {
        defer { clean() }
        history.note(try makeCatalog("Last"))
        let log = Log()
        let model = model(log)
        model.open(catalogAt: try makeCatalog("Clicked"))
        await model.openCatalog()
        #expect(model.catalog.map { Catalog.name(of: $0.url) } == "Clicked")
        let unknown = try #require(model.catalog?.url)
        #expect(try history.trust.mode(for: Catalog.inspect(at: unknown)) == .inspect)
        #expect(model.catalogAccess == .restricted && model.shared == nil)
        #expect(model.sidecars.run == nil)
        model.setWritesSidecars(true)
        #expect(model.errorMessage != nil)
        await model.trustCurrentCatalog()
        #expect(model.permitsExternalWork && model.shared != nil && model.sidecars.run != nil)
        #expect(history.trust.mode(for: unknown) == .trusted)
        // A shared-only change proves that trust replaced the local observation.
        let shared = try #require(model.shared)
        try await shared.database.write { db in
            _ = try DevelopPreset.save(db, name: "Shared", settings: DevelopSettings())
        }
        try await waitUntil { model.presets.map(\.name) == ["Shared"] }
        #expect(log.quits == 0)
        await model.pendingWrite?.value
    }

    @Test func switchingStartsFolioAgainWithTheOtherCatalog() async throws {
        defer { clean() }
        let other = try makeCatalog("Other")
        history.note(other)
        history.note(try makeCatalog("Open"))
        let log = Log()
        let model = model(log)
        await model.openCatalog()
        #expect(names(model.otherCatalogs) == ["Other"])

        model.open(catalogAt: place("Open"))
        #expect(log.quits == 0)
        model.open(catalogAt: place("Nowhere"))
        #expect(log.quits == 0 && model.errorMessage != nil)

        model.errorMessage = nil
        model.isCollecting = true
        #expect(model.preventsSwitching)
        model.isCollecting = false
        model.activeHandoffs = 1
        #expect(model.preventsSwitching)
        model.activeHandoffs = 0
        model.refreshingCopies = true
        #expect(model.preventsSwitching)
        model.refreshingCopies = false
        let (backup, release) = AsyncStream.makeStream(of: Void.self)
        model.jobs.startMaintenance { for await _ in backup {} }
        #expect(model.preventsSwitching)
        release.finish()
        await model.jobs.maintenance?.value
        // An export that goes on until it is cancelled.
        model.output.start("Exporting", cancelled: OutputNote(text: "Cancelled")) { _ in
            try await Task.sleep(for: .seconds(60))
            return OutputNote(text: "Done")
        }
        #expect(model.preventsSwitching)
        model.open(catalogAt: other)
        #expect(log.quits == 0 && model.nextCatalog == nil && model.errorMessage != nil)

        model.errorMessage = nil
        model.output.cancel()
        try await waitUntil { !model.preventsSwitching }
        model.open(catalogAt: other)
        await model.switching?.value
        #expect(log.quits == 1)
        model.skipsBackupOnQuit = true
        weak let reader = model.catalog?.dbPool
        #expect(reader != nil)
        #expect(await model.finishForTermination())
        #expect(model.session == nil && model.sidecars.run == nil)
        try await waitUntil { reader == nil }
        #expect(log.starts.count == 1 && CatalogHistory.isSame(history.start.url, other))
        #expect(model.errorMessage == nil)
        await model.pendingWrite?.value
    }

    @Test func aDamagedCatalogDoesNotReplaceTheOpenOne() async throws {
        defer { clean() }
        history.note(try makeCatalog("Open"))
        let damaged = place("Damaged")
        try FileManager.default.createDirectory(at: damaged, withIntermediateDirectories: false)
        try Data(repeating: 7, count: 8192).write(to: damaged.appending(path: "catalog.sqlite"))
        let log = Log()
        let model = model(log)
        await model.openCatalog()
        model.open(catalogAt: damaged)
        await model.switching?.value
        #expect(log.quits == 0 && model.nextCatalog == nil && model.catalog != nil)
        #expect(model.errorMessage == CatalogError.damagedCatalog(damaged).localizedDescription)
        #expect(names(history.recent) == ["Open"])

        // Of two catalogs chosen in a row the second one counts, also without an error.
        model.errorMessage = nil
        model.open(catalogAt: damaged)
        let first = model.switching
        model.open(catalogAt: try makeCatalog("Other"))
        await first?.value
        await model.switching?.value
        #expect(log.quits == 1 && model.errorMessage == nil)
        #expect(model.nextCatalog.map(Catalog.name) == "Other")
        await model.pendingWrite?.value
    }

    @Test func quittingCancelsBatchesButWaitsForMaintenance() async throws {
        defer { clean() }
        let model = model()
        model.skipsBackupOnQuit = true
        await model.openCatalog()
        await model.importCompletion?.value
        let jobs = model.jobs
        let catalog = try #require(model.catalog)
        let (backup, release) = AsyncStream.makeStream(of: Void.self)
        defer { release.finish() }
        jobs.startMaintenance { for await _ in backup {} }
        jobs.startMaintenance { Issue.record("Overlapping maintenance") }
        let stopped = OutputNote(text: "Cancelled")
        for job in [jobs.output, jobs.editing] {
            job.start("Working", cancelled: stopped) { _ in
                try await Task.sleep(for: .seconds(60))
                return OutputNote(text: "Done")
            }
        }
        let batch = jobs.startImport(catalog: catalog, previewLevel: .thumbnail, work: { _, _ in
            try await Task.sleep(for: .seconds(60))
            return ImportProgress()
        }) { _ in }
        #expect(batch != nil && jobs.busy && jobs.isImporting)
        jobs.startAnalysis(catalog: catalog) { _ in Issue.record("Analysis overlapped import") }
        #expect(jobs.analysis == nil)
        let finish = Task { await model.finishForTermination() }
        try await waitUntil { jobs.isFinishing && !jobs.output.running && !jobs.editing.running && !jobs.isImporting }
        #expect(jobs.importProgress?.stop == .cancelled)
        #expect(jobs.output.note == stopped && jobs.editing.note == stopped)
        #expect(jobs.busy && model.session != nil)
        jobs.output.start("Late", cancelled: stopped) { _ in OutputNote(text: "Unexpected") }
        #expect(!jobs.output.running)
        release.finish()
        #expect(await finish.value)
        #expect(!jobs.busy && model.session == nil)
    }

    @Test func aFailedRestartKeepsTheOpenCatalog() async throws {
        defer { clean() }
        let open = try makeCatalog("Open")
        history.note(open)
        let model = model()
        model.relaunch = { _ in throw CocoaError(.fileNoSuchFile) }
        await model.openCatalog()
        let originalSession = try #require(model.session)
        model.create(catalogAt: place("New"))
        await model.switching?.value
        #expect(model.nextCatalog != nil && Catalog.exists(at: place("New")))
        model.editing.start("TIFF", cancelled: OutputNote(text: "Stopped")) { _ in
            try await Task.sleep(for: .seconds(60))
            return OutputNote(text: "Done")
        }
        #expect(model.preventsSwitching)
        model.skipsBackupOnQuit = true
        let flushed = root.appending(path: "flushed")
        model.sidecars.run = {
            try Data().write(to: flushed)
            return SidecarWriteResult()
        }
        model.isCollecting = true
        let finish = Task { await model.finishForTermination() }
        try await waitUntil { model.isFinishing && !model.editing.running }
        #expect(model.nextCatalog != nil)
        model.isCollecting = false
        #expect(await finish.value == false)
        #expect(model.session === originalSession)
        #expect(FileManager.default.fileExists(atPath: flushed.path))
        #expect(!model.isFinishing && !model.preventsSwitching)
        #expect(model.editing.note?.text == "Stopped")
        model.editing.start("Again", cancelled: OutputNote(text: "Cancelled")) { _ in OutputNote(text: "Resumed") }
        try await waitUntil { model.editing.note?.text == "Resumed" }
        let marker = root.appending(path: "still-open")
        model.enqueueWrite { try Data().write(to: marker) }
        await model.pendingWrite?.value
        #expect(FileManager.default.fileExists(atPath: marker.path))
        #expect(model.nextCatalog == nil && model.errorMessage != nil)
        #expect(CatalogHistory.isSame(history.start.url, open))
        await model.pendingWrite?.value
    }

    @Test func aSnapshotKeepsTheCatalogLockedAfterItsSessionEnds() throws {
        defer { clean() }
        let url = place("Snapshot")
        var session: CatalogSession? = try CatalogSession(catalog: Catalog(url: url), access: .restricted)
        let backup = try CatalogBackup.create(#require(session?.catalog))
        let snapshot = try #require(session?.catalog).dbPool.makeSnapshot()
        weak let pool = session?.catalog.dbPool
        session = nil
        #expect(pool == nil)
        do {
            _ = try CatalogBackup.restore(of: backup, catalogURL: url)
            Issue.record("Restore succeeded while a snapshot was open")
        } catch CatalogError.catalogInUse {}
        try snapshot.close()
        _ = try CatalogBackup.restore(of: backup, catalogURL: url)
    }

    @Test func catalogsOfOneNameShowTheirFolder() throws {
        defer { clean() }
        let model = model()
        model.recentCatalogs = [place("A"), place("B"), root.appending(path: "Sub/A.folio")]
        #expect(model.menuTitle(of: place("B")) == "B")
        #expect(model.menuTitle(of: place("A")) != model.menuTitle(of: root.appending(path: "Sub/A.folio")))
        #expect(model.menuTitle(of: place("A")).hasPrefix("A – "))
    }
}
