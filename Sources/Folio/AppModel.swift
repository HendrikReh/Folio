import AppKit
import FolioCatalog
import FolioCore
import FolioImport
import GRDB
import Observation

enum SidebarSelection: Hashable {
    case all
    case folder(Int64)
}

@MainActor
@Observable
final class AppModel {
    private(set) var catalog: Catalog?
    private(set) var folders: [FolderSummary] = []
    private(set) var items: [GridPhoto] = []
    private(set) var importProgress: ImportProgress?
    private(set) var isImporting = false
    var errorMessage: String?

    private(set) var timeline: [TimelineBucket] = []
    private(set) var facets = FilterFacets()
    var showsTimeline = true

    var selection: SidebarSelection? = .all {
        didSet {
            guard oldValue != selection else { return }
            filter.folderId =
                switch selection {
                case .folder(let id): id
                case .all, .none: nil
                }
        }
    }

    /// What the grid shows. The sidebar sets `folderId`, the filter bar and the timeline
    /// set the rest.
    var filter = PhotoFilter() {
        didSet {
            guard oldValue != filter else { return }
            observeItems()
            if oldValue.withoutCaptureRange != filter.withoutCaptureRange { observeTimeline() }
            if oldValue.folderId != filter.folderId { observeFacets() }
        }
    }

    /// The text field's content. It reaches `filter.text` after a short pause in typing,
    /// so the grid is not fetched again for every keystroke.
    var searchText = "" {
        didSet {
            guard oldValue != searchText else { return }
            searchTask?.cancel()
            let text = searchText
            searchTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                self?.filter.text = text
            }
        }
    }

    var totalCount: Int { folders.reduce(0) { $0 + $1.assetCount } }

    /// Number of photos in the selected folder, or in the whole catalog.
    var scopeCount: Int {
        guard let folderId = filter.folderId else { return totalCount }
        return folders.first { $0.id == folderId }?.assetCount ?? 0
    }

    @ObservationIgnored private var foldersTask: Task<Void, Never>?
    @ObservationIgnored private var itemsTask: Task<Void, Never>?
    @ObservationIgnored private var timelineTask: Task<Void, Never>?
    @ObservationIgnored private var facetsTask: Task<Void, Never>?
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    init() {
        do {
            catalog = try Catalog(url: Self.catalogURL)
            observeFolders()
            observeItems()
            observeTimeline()
            observeFacets()
        } catch {
            errorMessage = "Katalog konnte nicht geöffnet werden: \(error.localizedDescription)"
        }
    }

    /// The default catalog, or the one named by the `FOLIO_CATALOG` environment variable.
    /// The variable does for the app what `--catalog` does for folio-cli.
    static var catalogURL: URL {
        if let path = ProcessInfo.processInfo.environment["FOLIO_CATALOG"], !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return Catalog.defaultURL
    }

    /// Clears everything the filter bar and the timeline set. The folder stays selected.
    func resetFilter() {
        searchTask?.cancel()
        searchText = ""
        searchTask?.cancel()
        filter = PhotoFilter(folderId: filter.folderId)
    }

    func chooseFolderToImport() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Hinzufügen"
        panel.message = "Ordner mit Fotos auswählen. Die Dateien bleiben, wo sie sind."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        startImport(url)
    }

    func startImport(_ folder: URL) {
        guard let catalog, !isImporting else { return }
        isImporting = true
        importProgress = ImportProgress()

        Task { [self] in
            let importer = Importer(catalog: catalog)
            do {
                let result = try await importer.addFolder(folder) { [weak self] progress in
                    Task { @MainActor in
                        guard let self, self.isImporting else { return }
                        self.importProgress = progress
                    }
                }
                importProgress = result
            } catch {
                errorMessage = "Import fehlgeschlagen: \(error.localizedDescription)"
            }
            isImporting = false
        }
    }

    private func observeFolders() {
        guard let catalog else { return }
        foldersTask?.cancel()
        foldersTask = Task { [weak self] in
            let observation = ValueObservation.tracking(FolderSummary.fetchSummaries)
            do {
                for try await folders in observation.values(in: catalog.dbPool) {
                    self?.folders = folders
                }
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    private func observeItems() {
        guard let catalog else { return }
        let filter = filter

        itemsTask?.cancel()
        itemsTask = Task { [weak self] in
            let observation = ValueObservation
                .tracking { db in try GridPhoto.fetchGrid(db, filter: filter) }
                .removeDuplicates()
            do {
                for try await items in observation.values(in: catalog.dbPool) {
                    self?.items = items
                }
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    private func observeTimeline() {
        guard let catalog else { return }
        let filter = filter

        timelineTask?.cancel()
        timelineTask = Task { [weak self] in
            let observation = ValueObservation
                .tracking { db in try TimelineBucket.fetchTimeline(db, filter: filter) }
                .removeDuplicates()
            do {
                for try await timeline in observation.values(in: catalog.dbPool) {
                    self?.timeline = timeline
                }
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    private func observeFacets() {
        guard let catalog else { return }
        let folderId = filter.folderId

        facetsTask?.cancel()
        facetsTask = Task { [weak self] in
            let observation = ValueObservation
                .tracking { db in try FilterFacets.fetch(db, folderId: folderId) }
                .removeDuplicates()
            do {
                for try await facets in observation.values(in: catalog.dbPool) {
                    self?.facets = facets
                }
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }
}
