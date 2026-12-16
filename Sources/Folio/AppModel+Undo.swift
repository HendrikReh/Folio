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
    private func enqueueChange(name: String, next: @escaping @MainActor () async -> LibraryChange?) {
        guard let catalog else { return }
        let previous = pendingWrite
        let inverse = Task { @MainActor [weak self] () -> LibraryChange? in
            await previous?.value
            guard let change = await next() else { return nil }
            do {
                let undo = try await catalog.dbPool.write { db in try change.apply(db) }
                if change.needsRendering { self?.startEditRendering() }
                return undo
            } catch {
                self?.reportFailedWrite(error)
                return nil
            }
        }
        pendingWrite = Task { _ = await inverse.value }
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                model.enqueueChange(name: name) { await inverse.value }
            }
        }
        undoManager?.setActionName(name)
    }
}
