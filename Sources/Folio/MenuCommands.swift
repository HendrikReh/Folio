import FolioCatalog
import FolioCore
import SwiftUI

/// The menu bar: files and collections, what the window shows, the photo, and its
/// development.
///
/// The keys in brackets are no key equivalents: the grid and the loupe handle them, see
/// `PhotoCommand.keyCommand`.
struct MenuCommands: Commands {
    let model: AppModel
    /// Every menu takes it as its id. Without that SwiftUI sees the same model as before
    /// and keeps the old texts until something else in the menu changes.
    let language: AppLanguage

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button(L10n.text("Über Folio", en: "About Folio")) { AboutPanel.show() }
        }
        CommandGroup(after: .newItem) {
            CatalogMenu(model: model).id(language)
            FileMenu(model: model).id(language)
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            Button(L10n.text("Fotos suchen", en: "Find Photos")) { model.focusSearchField() }
                .keyboardShortcut("f", modifiers: .command)
        }
        CommandGroup(before: .toolbar) { ViewMenu(model: model).id(language) }
        CommandMenu(L10n.text("Foto", en: "Photo")) { PhotoMenu(model: model).id(language) }
        CommandMenu(L10n.text("Entwickeln", en: "Develop")) { DevelopMenu(model: model).id(language) }
        CommandGroup(replacing: .help) {
            Button(L10n.text("Tastaturkürzel (?)", en: "Keyboard Shortcuts (?)")) { model.perform(.showShortcuts) }
        }
    }
}

private struct FileMenu: View {
    let model: AppModel

    var body: some View {
        Button(L10n.text("Fotos oder Ordner hinzufügen …", en: "Add Photos or Folders …")) { model.choosePhotosToImport() }
            .keyboardShortcut("i", modifiers: [.command, .shift])
            .disabled(model.isImporting || model.catalog == nil)
        Button(L10n.text("Aus Apple Fotos kopieren …", en: "Copy from Apple Photos …")) { model.chooseFromApplePhotos() }
            .disabled(model.isImporting || model.catalog == nil || model.isChoosingFromLibrary || model.importPreview != nil)
        Button(L10n.text("Exportieren …", en: "Export …")) { model.beginExport() }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .disabled(model.items.isEmpty || model.isWorkingOnOutput)
        Divider()
        Button(L10n.text("Neue Sammlung …", en: "New Collection …")) {
            model.promptForNewCollection(in: model.groupForNewCollection)
        }
        Button(L10n.text("Neue Smart-Sammlung …", en: "New Smart Collection …")) {
            model.editNewSmartCollection(in: model.groupForNewCollection)
        }
        .disabled(model.catalog == nil)
        Button(L10n.text("Neue Sammlungsgruppe …", en: "New Collection Group …")) {
            model.promptForNewCollectionGroup(in: model.groupForNewCollection)
        }
        .disabled(model.catalog == nil)
        Button(L10n.text("Smart-Sammlung bearbeiten …", en: "Edit Smart Collection …")) {
            if let collection = model.selectedCollection { model.editRule(of: collection) }
        }
        .disabled(model.selectedCollection?.rule == nil)
        if let group = model.selectedCollectionGroup {
            Button(L10n.text("Sammlungsgruppe umbenennen …", en: "Rename Collection Group …")) {
                model.promptToRename(group)
            }
            Button(L10n.text("Sammlungsgruppe löschen …", en: "Delete Collection Group …")) {
                model.collectionGroupPendingDeletion = group
            }
        } else {
            Button(L10n.text("Sammlung umbenennen …", en: "Rename Collection …")) {
                if let collection = model.selectedCollection { model.promptToRename(collection) }
            }
            .disabled(model.selectedCollection == nil)
            Button(L10n.text("Sammlung löschen …", en: "Delete Collection …")) {
                model.collectionPendingDeletion = model.selectedCollection
            }
            .disabled(model.selectedCollection == nil)
        }
        Divider()
        Button(L10n.text("Neues Stichwort …", en: "New Keyword …")) {
            model.promptForNewKeyword(under: model.selectedKeyword?.id)
        }
        .disabled(model.catalog == nil)
        Button(L10n.text("Stichwort umbenennen …", en: "Rename Keyword …")) {
            if let keyword = model.selectedKeyword { model.promptToRename(keyword) }
        }
        .disabled(model.selectedKeyword == nil)
        Button(L10n.text("Stichwort löschen …", en: "Delete Keyword …")) {
            model.keywordPendingDeletion = model.selectedKeyword
        }
        .disabled(model.selectedKeyword == nil)
        Divider()
        Button(L10n.text("Abgelehnte aus dem Katalog ausschließen …", en: "Exclude Rejected Photos from the Catalog …")) {
            model.askToExcludeRejected()
        }
        .disabled(!model.canExcludeRejected)
        Button(Texts.addExcluded) { model.showsAddExcludedConfirmation = true }
            .disabled(!model.canAddExcluded)
        Button(L10n.text("Überzählige Duplikate ablehnen …", en: "Reject Surplus Duplicates …")) {
            model.showsSurplusConfirmation = true
        }
        .disabled(model.cleanup.surplusCount == 0 || model.checkingDuplicates)
    }
}

/// Everything that changes what the window shows and nothing about the photos.
private struct ViewMenu: View {
    let model: AppModel
    @AppStorage(PanelKey.library) private var showsLibrary = true
    @AppStorage(PanelKey.inspector) private var showsInspector = true
    @AppStorage(PanelKey.timeline) private var showsTimeline = false
    @AppStorage(PanelKey.filmstrip) private var showsFilmstrip = true
    @AppStorage(PanelKey.gridFilmstrip) private var showsGridFilmstrip = false
    @AppStorage(PanelKey.whiteLoupe) private var whiteLoupe = false

    var body: some View {
        ForEach(ViewMode.allCases, id: \.self) { mode in
            Toggle("\(mode.title) (\(mode.key))", isOn: Binding(
                get: { model.viewMode == mode }, set: { _ in model.setViewMode(mode) }))
                .disabled(model.items.isEmpty && (mode == .loupe || mode == .develop))
        }
        Divider()
        ForEach([PhotoZoom.zoomIn, .out, .fit], id: \.self) { action in
            Button(action.title) { model.perform(.zoom(action)) }
                .keyboardShortcut(action.shortcut, modifiers: .command)
                .disabled(model.items.isEmpty || model.viewMode == .map)
        }
        Divider()
        Toggle(L10n.text("Bibliothek", en: "Library"), isOn: $showsLibrary)
        Toggle(L10n.text("Fotodetails", en: "Photo Details"), isOn: $showsInspector)
        Toggle(L10n.text("Filmstreifen", en: "Filmstrip"),
               isOn: model.viewMode == .grid ? $showsGridFilmstrip : $showsFilmstrip)
            .disabled(model.viewMode == .map)
        Toggle(L10n.text("Zeitleiste", en: "Timeline"), isOn: $showsTimeline)
        Toggle(L10n.text("Weißer Lupenhintergrund", en: "White Loupe Background"), isOn: $whiteLoupe)
        Divider()
        Button(
            model.stacksExpanded
                ? L10n.text("Stapel einklappen (S)", en: "Collapse Stacks (S)")
                : L10n.text("Stapel ausklappen (S)", en: "Expand Stacks (S)")
        ) {
            model.perform(.toggleStacks)
        }
        Divider()
    }
}

/// The commands for the selected photos, or for the one in the loupe.
private struct PhotoMenu: View {
    let model: AppModel
    @AppStorage(PhotoCommand.autoAdvanceKey) private var autoAdvance = false

    var body: some View {
        Group {
            Menu(L10n.text("Bewertung", en: "Rating")) {
                Button(L10n.text("Keine Bewertung (0)", en: "No Rating (0)")) { model.perform(.rate(0)) }
                ForEach(1...5, id: \.self) { stars in
                    Button("\(String(repeating: "★", count: stars)) (\(stars))") { model.perform(.rate(stars)) }
                }
            }
            Menu(PhotoColor.menuTitle) {
                ForEach(PhotoColor.allCases, id: \.self) { label in
                    Button(label.title) { model.perform(.colorLabel(label)) }
                }
            }
            Button(L10n.text("Als ausgewählt markieren (P)", en: "Flag as Picked (P)")) { model.perform(.flag(.picked)) }
            Button(L10n.text("Als abgelehnt markieren (X)", en: "Flag as Rejected (X)")) { model.perform(.flag(.rejected)) }
            Button(L10n.text("Markierung entfernen (U)", en: "Remove Flag (U)")) { model.perform(.flag(.unflagged)) }
            Divider()
            Button(L10n.text("Stichwörter … (K)", en: "Keywords … (K)")) { model.perform(.editKeywords) }
            Button(L10n.text("Titel und Beschreibung … (T)", en: "Title and Description … (T)")) {
                model.perform(.editCaption)
            }
        }
        .disabled(!model.canRate)
        Divider()
        Toggle(L10n.text("Automatisch weiter", en: "Auto Advance"), isOn: $autoAdvance)
        Divider()
        ForEach(DevelopSettings.QuarterTurn.allCases, id: \.self) { turn in
            Button(turn.title) { model.perform(.rotate(turn)) }
                .keyboardShortcut(turn.shortcut, modifiers: .command)
                .disabled(!model.canRate)
        }
        Divider()
        Menu(L10n.text("Zur Sammlung hinzufügen", en: "Add to Collection")) {
            ForEach(model.collectionChoices, id: \.id) { collection in
                Button(collection.title) { model.addTargets(toCollection: collection.id) }
            }
        }
        .disabled(!model.canRate || model.manualCollections.isEmpty)
        Button(L10n.text("Aus Sammlung entfernen (⌫)", en: "Remove from Collection (⌫)")) {
            model.perform(.removeFromCollection)
        }
        .disabled(!model.canRemoveFromCollection)
        Button(L10n.text("Stapeln", en: "Stack")) { model.perform(.stack) }
            .keyboardShortcut("g", modifiers: .command)
            .disabled(!model.canStack)
        Button(L10n.text("Stapel auflösen", en: "Unstack")) { model.perform(.unstack) }
            .keyboardShortcut("g", modifiers: [.command, .shift])
            .disabled(!model.canUnstack)
        Button(L10n.text("Ähnliche Fotos zeigen", en: "Show Similar Photos")) { model.perform(.showSimilar) }
            .disabled(!model.canShowSimilar)
        Divider()
        Menu(L10n.text("Bearbeiten in", en: "Edit In")) {
            ForEach(model.developers) { developer in
                Button(developer.name) { model.sendTargets(to: developer) }
                    .disabled(!model.canSend(to: developer))
            }
            if !model.developers.isEmpty { Divider() }
            SettingsLink {
                Text(L10n.text("Externe Entwickler einrichten …", en: "Set Up External Developers …"))
            }
        }
        Button(L10n.text("Ergebnisse abholen", en: "Collect Results")) { model.collectExternalResults() }
            .disabled(model.developers.isEmpty || model.isCollecting)
        Button(L10n.text("Ältere Ergebnisse suchen", en: "Find Older Results")) {
            model.collectExternalResults(older: true)
        }
        .disabled(model.catalog == nil || model.isCollecting)
        // For the selection, or for every photo shown if nothing is selected.
        Menu(L10n.text("Vorschauen", en: "Previews")) {
            Button(L10n.text("Standard-Vorschauen erstellen", en: "Make Standard Previews")) {
                model.requestPreviews(.standard)
            }
            Button(L10n.text("1:1-Vorschauen erstellen", en: "Make 1:1 Previews")) {
                model.requestPreviews(.full)
            }
            Button(L10n.text("Smart-Vorschauen erstellen", en: "Make Smart Previews")) {
                model.requestSmartPreviews()
            }
            .disabled(model.isWorkingOnOutput)
            Button(L10n.text("Miniaturen neu erstellen", en: "Make Thumbnails Again")) {
                model.requestPreviews(.thumbnail)
            }
            .disabled(model.isWorkingOnOutput)
        }
        .disabled(!model.canMakePreviews)
        Button(L10n.text("Originale auf Schäden prüfen", en: "Check Originals for Damage")) { model.checkOriginals() }
            .disabled(model.items.isEmpty || model.isWorkingOnOutput)
    }
}

private struct DevelopMenu: View {
    let model: AppModel

    var body: some View {
        Button(L10n.text("Einstellungen kopieren", en: "Copy Settings")) { model.perform(.copySettings) }
            .keyboardShortcut("c", modifiers: [.command, .shift])
            .disabled(model.focusedID == nil)
        Button(L10n.text("Einstellungen einfügen", en: "Paste Settings")) { model.perform(.pasteSettings) }
            .keyboardShortcut("v", modifiers: [.command, .shift])
            .disabled(!model.canPasteSettings)
        Divider()
        Menu(L10n.text("Vorgabe anwenden", en: "Apply Preset")) {
            PresetButtons(model: model)
        }
        .disabled(!model.canRate || model.presets.isEmpty)
        Button(L10n.text("Als Vorgabe sichern …", en: "Save as Preset …")) { model.promptForNewPreset() }
            .disabled(model.focusedID == nil)
        Divider()
        Button(L10n.text("Entwicklung zurücksetzen", en: "Reset Develop Settings")) { model.perform(.resetSettings) }
            .disabled(!model.canRate)
    }
}
