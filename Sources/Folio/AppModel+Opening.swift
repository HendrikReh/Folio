import FolioCatalog
import FolioCore
import FolioImport
import Foundation

/// Files opened with Folio, from the Finder or by another app: DxO PureRAW hands over its
/// results this way.
extension AppModel {
    /// Opens a catalog, or brings photos and folders into the open one and shows them.
    func open(_ urls: [URL]) {
        let files = urls.filter(\.isFileURL)
        if let catalog = files.first(where: { $0.pathExtension.lowercased() == "folio" || Catalog.exists(at: $0) }) {
            return open(catalogAt: catalog)
        }
        let photos = files.filter {
            SupportedFormats.isSupported($0)
                || (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
        }
        guard !photos.isEmpty else {
            let names = files.map(\.lastPathComponent).joined(separator: ", ")
            if !files.isEmpty {
                errorMessage = L10n.text("Folio kann das nicht öffnen: \(names)", en: "Folio cannot open this: \(names)")
            }
            return
        }
        openedPhotos += photos
        importOpenedPhotos()
    }

    /// At launch the photos wait for the catalog, and later for an import that is under way:
    /// the other app may hand over one after the other.
    func importOpenedPhotos() {
        guard catalog != nil, !isFinishing, !isImporting, !openedPhotos.isEmpty else { return }
        let photos = openedPhotos
        openedPhotos = []
        startImport(photos, showing: true)
    }

    /// Goes to the folder of the opened photos and selects them. While a photo is being
    /// developed the window stays where it is: the other app may have worked for minutes.
    func showImported(_ urls: [URL]) async {
        guard let catalog, viewMode != .develop else { return }
        do {
            let found = try await ImportedPhotos.find(urls, in: catalog)
            guard !found.folderIds.isEmpty else { return }
            show(found.photos, in: found.folderIds.count == 1 ? .folder(found.folderIds[0]) : .all)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
