import FolioCatalog
import FolioCore
import FolioImport
import Foundation

/// The map, similar photos and the analysis they need.
extension AppModel {
    // MARK: Analysis

    /// Reads whether the catalog asks for the analysis, and goes on with it.
    func startInsightWork() {
        guard let catalog else { return }
        Task { [weak self] in
            let enabled = (try? await catalog.dbPool.read { try PhotoAnalysis.isEnabled($0) }) ?? false
            self?.analysisEnabled = enabled
            self?.startAnalysis()
        }
    }

    func setAnalysisEnabled(_ enabled: Bool) {
        guard let catalog else { return }
        analysisEnabled = enabled
        if !enabled {
            analysisTask?.cancel()
            if filter.hasFaces != nil { filter.hasFaces = nil }
        }
        Task { [weak self] in
            do {
                try await catalog.dbPool.write { try PhotoAnalysis.setEnabled($0, enabled) }
                if enabled { self?.startAnalysis() }
            } catch {
                self?.reportFailedWrite(error)
            }
        }
    }

    /// Looks at the photos that were not looked at yet, in the background.
    func startAnalysis() {
        guard let catalog, analysisEnabled, !isAnalysing, !isImporting, importCompletion == nil else { return }
        isAnalysing = true
        analysisTask = Task { [weak self] in
            let result = try? await PhotoAnalyzer(catalog: catalog).run { progress in
                Task { @MainActor in
                    guard let self, self.isAnalysing else { return }
                    self.analysisProgress = progress
                }
            }
            guard let self else { return }
            isAnalysing = false
            analysisProgress = nil
            refreshAnalysisState()
            loadFocusedFaces()
            if let result, result.analysed + result.failed > 0, !Task.isCancelled {
                insightNote = result.summary
            }
        }
    }

    /// Forgets what the analysis found and looks at every photo again.
    func analyseAgain() {
        guard let catalog, !isAnalysing else { return }
        Task { [weak self] in
            do {
                try await catalog.dbPool.write { try PhotoAnalysis.removeAll($0) }
                self?.startAnalysis()
            } catch {
                self?.reportFailedWrite(error)
            }
        }
    }

    /// E.g. „1.204 von 1.300 Fotos“.
    var analysisStateText: String {
        guard let counts = analysisCounts else { return "…" }
        let done = counts.analysed.formatted(.number.locale(L10n.locale))
        let total = (counts.analysed + counts.pending).formatted(.number.locale(L10n.locale))
        return L10n.text("\(done) von \(total) Fotos", en: "\(done) of \(total) photos")
    }

    func refreshAnalysisState() {
        guard let catalog else { return }
        Task { [weak self] in
            let counts = try? await catalog.dbPool.read { db in
                (analysed: try PhotoAnalysis.analysedCount(db), pending: try PhotoAnalysis.pendingCount(db))
            }
            self?.analysisCounts = counts
        }
    }

    // MARK: Similar photos

    var canShowSimilar: Bool { commandTargets.count == 1 || focusedID != nil }

    /// Shows the photos of the whole catalog that look like the photo, with the photo
    /// itself. Without the analysis it offers to switch it on.
    func showSimilar() {
        guard let catalog, let assetId = commandTargets.count == 1 ? commandTargets.first : focusedID else { return }
        guard analysisEnabled else {
            showsAnalysisOffer = true
            return
        }
        Task { [weak self] in
            do {
                let (known, similar) = try await catalog.dbPool.read { db in
                    (
                        try PhotoAnalysis.faceCount(db, assetId: assetId) != nil,
                        try PhotoAnalysis.similar(db, to: assetId).map(\.assetId)
                    )
                }
                guard let self else { return }
                guard known else {
                    self.insightNote = L10n.text(
                        "Dieses Foto ist noch nicht analysiert. Versuche es gleich noch einmal.",
                        en: "This photo is not analysed yet. Try again in a moment.")
                    self.startAnalysis()
                    return
                }
                guard !similar.isEmpty else {
                    self.insightNote = L10n.text("Kein ähnliches Foto gefunden.", en: "No similar photo found.")
                    return
                }
                // Similar photos may lie anywhere, so the search covers the catalog.
                self.selection = .all
                self.resetFilter()
                self.showInGrid { $0.assetIds = [assetId] + similar }
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    // MARK: Map

    /// Reads where the photos the filter matches were taken. The area is left out,
    /// so the map keeps showing every place.
    func loadMapPoints() {
        guard let catalog else { return }
        let filter = filter
        mapTask?.cancel()
        isLoadingMap = true
        mapTask = Task { [weak self] in
            let points = try? await catalog.dbPool.read { try GeoPoint.fetch($0, filter: filter) }
            guard !Task.isCancelled, let self else { return }
            mapPoints = points ?? []
            isLoadingMap = false
        }
    }

    /// Shows the photos of one mark on the map in the grid.
    func showPhotos(in area: GeoArea) {
        showInGrid { $0.area = area }
    }
}
