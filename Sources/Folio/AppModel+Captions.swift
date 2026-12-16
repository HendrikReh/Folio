import FolioCatalog
import FolioCore
import Foundation

extension AppModel {
    /// Opens the sheet for title and description on the command targets.
    func openCaptionEditor() {
        let ids = commandTargets
        guard let catalog, !ids.isEmpty else { return }
        Task {
            do {
                let summary = try await catalog.dbPool.read { db in try CaptionSummary.fetch(db, assetIds: ids) }
                captionEditorTargets = ids
                captionSummary = summary
                showsCaptionEditor = true
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Saves the sheet: nil leaves a field as each photo has it, an empty text removes it.
    func saveCaptions(title: String?, caption: String?) {
        let ids = captionEditorTargets
        guard !ids.isEmpty, title != nil || caption != nil else { return }
        writeCatalog { db in
            if let title { try Asset.setTitle(db, assetIds: ids, title: title) }
            if let caption { try Asset.setCaption(db, assetIds: ids, caption: caption) }
        }
    }
}
