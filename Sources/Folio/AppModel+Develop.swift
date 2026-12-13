import FolioCatalog
import FolioCore
import FolioImport
import Foundation
import GRDB

/// Developing: opening the develop view, copying and pasting settings, presets, and
/// making the previews of developed photos again.
extension AppModel {
    /// Called when the develop view opens and whenever the focused photo's detail
    /// has loaded: the develop view follows the focus.
    func developFocusChanged() {
        guard viewMode == .develop else { return }
        guard let detail = focusedDetail, detail.id == focusedID else {
            if focusedID == nil { setViewMode(.grid) }
            return
        }
        let wasOpen = develop.assetId != nil && develop.assetId != detail.id
        develop.open(detail, previews: catalog?.previews)
        // The photo left behind gets its thumbnail made.
        if wasOpen { startEditRendering() }
    }

    /// Called when the develop view closes.
    func leaveDevelop() {
        develop.close()
        // The loupe and the grid show what was developed.
        loadFocusedDetail()
        startEditRendering()
    }

    // MARK: Copying, pasting, resetting

    var canDevelop: Bool { !items.isEmpty }
    var canPasteSettings: Bool { copiedSettings != nil && canRate }

    /// Copies the settings of the photo in the develop view or the loupe, or of the
    /// photo focused in the grid.
    func copySettings() {
        if viewMode == .develop {
            copiedSettings = develop.settings
            return
        }
        guard let catalog, let id = focusedID else { return }
        Task { [weak self] in
            let settings = try? await catalog.dbPool.read { db in try Edit.settings(db, assetId: id) }
            self?.copiedSettings = settings ?? DevelopSettings()
        }
    }

    func pasteSettings() {
        guard let copiedSettings else { return }
        give(copiedSettings, name: L10n.text("Einstellungen einfügen", en: "Paste Settings"))
    }

    func applyPreset(_ preset: DevelopPreset) {
        give(preset.settings, name: L10n.text("Vorgabe „\(preset.name)“", en: "Preset “\(preset.name)”"))
    }

    /// Gives the command targets these settings. Each photo keeps its own crop.
    private func give(_ settings: DevelopSettings, name: String) {
        if viewMode == .develop {
            let own = develop.settings
            develop.apply(name) { $0 = settings.keepingGeometry(of: own) }
            return
        }
        let ids = commandTargets
        guard let catalog, !ids.isEmpty else { return }
        Task { [weak self] in
            do {
                try await catalog.dbPool.write { db in _ = try Edit.paste(db, assetIds: ids, settings: settings) }
                self?.loadFocusedDetail()
                self?.startEditRendering()
            } catch {
                self?.reportFailedWrite(error)
            }
        }
    }

    /// Sets the command targets back to how they came, crop included.
    func resetSettings() {
        if viewMode == .develop {
            develop.apply(L10n.text("Entwicklung zurücksetzen", en: "Reset Develop Settings")) { $0 = DevelopSettings() }
            return
        }
        let ids = commandTargets
        guard let catalog, !ids.isEmpty else { return }
        Task { [weak self] in
            do {
                try await catalog.dbPool.write { db in _ = try Edit.reset(db, assetIds: ids) }
                self?.loadFocusedDetail()
                self?.startEditRendering()
            } catch {
                self?.reportFailedWrite(error)
            }
        }
    }

    // MARK: Presets

    func promptForNewPreset() {
        nameDraft = ""
        namePrompt = .newPreset
    }

    /// Saves the settings of the photo in the develop view, or of the focused photo,
    /// under a name.
    func savePreset(named name: String) {
        if viewMode == .develop {
            let settings = develop.settings
            writeCatalog { db in try DevelopPreset.save(db, name: name, settings: settings) }
            return
        }
        guard let id = focusedID else { return }
        writeCatalog { db in
            let settings = try Edit.settings(db, assetId: id) ?? DevelopSettings()
            try DevelopPreset.save(db, name: name, settings: settings)
        }
    }

    func deletePreset(_ preset: DevelopPreset) {
        guard let id = preset.id else { return }
        writeCatalog { db in try DevelopPreset.remove(db, id: id) }
    }

    // MARK: Previews of developed photos

    /// Makes the thumbnails and previews of developed photos again, in the
    /// background. The grid picks the new thumbnails up through its observation.
    func startEditRendering() {
        guard let catalog else { return }
        guard editRenderTask == nil else {
            editRenderWasAsked = true
            return
        }
        editRenderTask = Task { [weak self] in
            var result = EditRenderResult()
            repeat {
                self?.editRenderWasAsked = false
                // A save that was just sent off must have reached the catalog.
                try? await Task.sleep(for: .milliseconds(150))
                guard let run = try? await EditRenderer(catalog: catalog).run() else { break }
                result.rendered += run.rendered
                result.offline = run.offline
                result.failed += run.failed
                result.failures += run.failures
            } while self?.editRenderWasAsked == true
            guard let self else { return }
            self.editRenderTask = nil
            if result.rendered > 0 { self.loadFocusedDetail() }
            if result.offline > 0 || result.failed > 0 {
                self.editNote = ExternalNote(text: result.summary, isProblem: result.failed > 0, details: result.failures)
            }
        }
    }
}
