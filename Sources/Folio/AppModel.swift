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

    var selection: SidebarSelection? = .all {
        didSet {
            if oldValue != selection { observeItems() }
        }
    }

    var totalCount: Int { folders.reduce(0) { $0 + $1.assetCount } }

    @ObservationIgnored private var foldersTask: Task<Void, Never>?
    @ObservationIgnored private var itemsTask: Task<Void, Never>?

    init() {
        do {
            catalog = try Catalog(url: Catalog.defaultURL)
            observeFolders()
            observeItems()
        } catch {
            errorMessage = "Katalog konnte nicht geöffnet werden: \(error.localizedDescription)"
        }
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
        let folderId: Int64? =
            switch selection {
            case .folder(let id): id
            case .all, .none: nil
            }

        itemsTask?.cancel()
        itemsTask = Task { [weak self] in
            let observation = ValueObservation
                .tracking { db in try GridPhoto.fetchGrid(db, folderId: folderId) }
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
}
