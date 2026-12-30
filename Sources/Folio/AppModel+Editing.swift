import FolioCatalog
import FolioCore
import FolioImport
import Foundation
import GRDB

/// Image editors: opening photos as developed, and following what the editor saves.
extension AppModel {
    /// Opens the photos in an image editor, each as a TIFF of its own that takes the
    /// photo's place in the grid.
    func openInEditor(_ order: HandoffOrder) {
        guard requireTrust() else { return }
        guard let catalog, let developerId = order.developer.id, !editing.running else { return }
        // A slider that is still held, and changes that are still being saved, belong on the copy.
        develop.commit()
        let saving = pendingWrite
        var sender = makeSender(catalog)
        sender.previewLevel = importPreviewLevel
        let ids = inGridOrder(order.assetIds)
        let name = order.developer.name

        editing.start(
            L10n.text(
                "Bereite \(Texts.photoCount(ids.count)) für \(name) vor …",
                en: "Preparing \(Texts.photoCount(ids.count)) for \(name) …"),
            cancelled: OutputNote(
                text: L10n.text(
                    "Öffnen in \(name) abgebrochen. Fertige Kopien bleiben.",
                    en: "Opening in \(name) cancelled. Copies that are done stay."))
        ) { [weak self, sender] report in
            // The editor covers Folio as soon as the first photo opens.
            let pause = AppNapPause("Preparing photos for an image editor")
            defer { withExtendedLifetime(pause) {} }
            await saving?.value
            let result = try await sender.send(assetIds: ids, developerId: developerId) { [weak self] progress in
                await self?.replaceInSelection(progress.copies)
                guard progress.total > 1 else { return }
                let position = Texts.position(progress.done, of: progress.total)
                report(L10n.text("Bereite Fotos für \(name) vor: \(position) …", en: "Preparing photos for \(name): \(position) …"))
            }
            if !result.copies.isEmpty { await self?.finishImport() }
            return OutputNote(
                text: result.summary, isProblem: !result.unreachable.isEmpty || result.failed > 0,
                details: result.unreachable + result.failures)
        }
    }

    /// Watches the folders of the edited copies whose volumes are connected.
    func followEditedCopies() {
        guard permitsExternalWork else { return }
        guard let catalog else { return }
        copyFollower.look = { [weak self] in await self?.readSavedCopies() ?? 0 }
        followTask?.cancel()
        followTask = Task { [weak self] in
            let folders = await Task.detached { (try? await EditedCopyTracker(catalog: catalog).folders()) ?? [] }.value
            guard !Task.isCancelled else { return }
            self?.copyFollower.watch(folders)
        }
    }

    /// Reads the copies again that an editor has saved. Returns how many were still being
    /// written.
    private func readSavedCopies() async -> Int {
        guard !isFinishing, let catalog else { return 0 }
        refreshingCopies = true
        defer { refreshingCopies = false }
        var tracker = EditedCopyTracker(catalog: catalog)
        tracker.previewLevel = importPreviewLevel
        do {
            let result = try await tracker.refresh()
            if result.updated + result.failed > 0, !editing.running {
                editing.note = OutputNote(text: result.summary, isProblem: result.failed > 0, details: result.failures)
            }
            if result.updated > 0 { finishImport() }
            if let id = develop.assetId, result.assetIds.contains(id),
                let detail = try await catalog.dbPool.read({ db in try PhotoDetail.fetch(db, assetId: id) })
            {
                develop.reload(detail, previews: catalog.previews)
            }
            return result.young
        } catch {
            errorMessage = L10n.text(
                "Bearbeitete Kopien konnten nicht gelesen werden: \(error.localizedDescription)",
                en: "Could not read the edited copies: \(error.localizedDescription)")
            return 0
        }
    }
}
