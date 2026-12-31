import FolioCore
import FolioCatalog
import Foundation
import GRDB

extension AppModel {
    func performChange(_ change: LibraryChange, name: String) {
        enqueueChange(name: name) { change }
    }

    /// Register synchronously while UndoManager is grouping the command. The inverse
    /// itself arrives asynchronously and always refers to the original selection.
    private func enqueueChange(name: String, next: @escaping @MainActor () -> LibraryChange?) {
        guard let catalog else { return }
        let inverse = CatalogWrites.Inverse()
        enqueueWrite { [weak self] in
            guard let change = next() else { return }
            let record = InteractionStage.record
            inverse.change = try await catalog.dbPool.write { db in
                record?(.writing)
                defer { record?(.changed) }
                return try change.apply(db)
            }
            record?(.committed)
            self?.library.show(change)
            if change.needsRendering { self?.startEditRendering() }
        }
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                model.enqueueChange(name: name) { inverse.change }
            }
        }
        undoManager?.setActionName(name)
    }
}
