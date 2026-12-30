import FolioCatalog
import FolioCore
import FolioImport
import Foundation
import Observation

/// One coordinator for the lifetime of the app's single catalog, including
/// the interval while it opens and a possible failed relaunch.
@MainActor @Observable
final class CatalogJobs {
    let output = OutputJob()
    let editing = OutputJob()
    let sidecars = SidecarJob()
    private(set) var isFinishing = false
    private(set) var maintenance: Task<Void, Never>?
    private(set) var analysis: Task<Void, Never>?
    private var finishingImports = 0
    private var importing: Task<Void, Never>?
    @ObservationIgnored var importActivityChanged: (() -> Void)?
    private(set) var importProgress: ImportProgress?
    private(set) var analysisProgress: AnalysisResult?
    @ObservationIgnored private var importID = 0
    @ObservationIgnored private var analysisID = 0

    var isImporting: Bool { importing != nil }
    var busy: Bool { isImporting || finishingImports > 0 || output.running || editing.running || maintenance != nil }

    func dismissImport() { if !isImporting { importProgress = nil } }
    func cancelImport() { importing?.cancel() }

    /// Analysis reads the thumbnails this import may replace.
    func startImport(
        catalog: Catalog, previewLevel: PreviewLevel,
        work: @escaping @Sendable (Importer, @escaping @Sendable (ImportProgress) -> Void) async throws -> ImportProgress,
        finished: @escaping @MainActor (String?) async -> Void
    ) -> Task<Void, Never>? {
        guard !isFinishing, !isImporting else { return nil }
        analysis?.cancel()
        importProgress = ImportProgress()
        importID += 1
        let id = importID
        let task = Task { [self] in
            await analysis?.value
            var failure: String?
            var importer = Importer(catalog: catalog)
            importer.previewLevel = previewLevel
            do {
                let result = try await work(importer) { [weak self] progress in
                    Task { @MainActor in
                        guard let self, self.isImporting, self.importID == id else { return }
                        self.importProgress = progress
                    }
                }
                importProgress = result
                if case .failed(let reason) = result.stop {
                    failure = L10n.text("Import angehalten: \(reason)", en: "Import stopped: \(reason)")
                }
            } catch is CancellationError {
                importProgress?.isScanning = false
                importProgress?.stop = .cancelled
            } catch {
                failure = L10n.text(
                    "Import fehlgeschlagen: \(error.localizedDescription)",
                    en: "Import failed: \(error.localizedDescription)"
                )
            }
            // Showing imported photos may suspend, and a Finder handoff can
            // already start the next batch during that time.
            finishingImports += 1
            importing = nil
            importActivityChanged?()
            await finished(failure)
            finishingImports -= 1
        }
        importing = task
        importActivityChanged?()
        return task
    }

    func startAnalysis(catalog: Catalog, finished: @escaping @MainActor (AnalysisResult?) -> Void) {
        guard !isFinishing, !isImporting, analysis == nil else { return }
        analysisID += 1
        let id = analysisID
        analysis = Task { [weak self] in
            let result = try? await PhotoAnalyzer(catalog: catalog).run { progress in
                Task { @MainActor in
                    guard let self, self.analysis != nil, self.analysisID == id else { return }
                    self.analysisProgress = progress
                }
            }
            self?.analysis = nil
            self?.analysisProgress = nil
            finished(result)
        }
    }

    /// Manual backup and integrity checks are mutually exclusive. They finish
    /// normally even when a quit request arrives or the status note changes.
    func startMaintenance(_ work: @escaping @MainActor () async -> Void) {
        guard !isFinishing, maintenance == nil else { return }
        maintenance = Task { [weak self] in
            await work()
            self?.maintenance = nil
        }
    }

    func beginFinishing() {
        isFinishing = true
        output.pause()
        editing.pause()
        cancelImport()
        analysis?.cancel()
    }

    func resume() {
        isFinishing = false
        output.resume()
        editing.resume()
        sidecars.resume()
    }
}
