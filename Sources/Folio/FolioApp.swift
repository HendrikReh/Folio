import AppKit
import FolioCatalog
import FolioCore
import SwiftUI

@main
struct FolioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        // Texts are read when a view is built. Reading the language here rebuilds the
        // menus when it changes, and the id below does the same for the window's views.
        let language = model.language

        Window("Folio", id: "library") {
            ContentView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 600)
                .id(language)
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(L10n.text("Über Folio", en: "About Folio")) { AboutPanel.show() }
            }
            CommandGroup(after: .newItem) {
                Button(L10n.text("Fotos oder Ordner hinzufügen …", en: "Add Photos or Folders …")) { model.choosePhotosToImport() }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                    .disabled(model.isImporting)
                Button(L10n.text("Exportieren …", en: "Export …")) { model.beginExport() }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(model.items.isEmpty || model.isWorkingOnOutput)
                Divider()
                Button(L10n.text("Neue Sammlung …", en: "New Collection …")) {
                    model.promptForNewCollection()
                }
                Button(L10n.text("Neue Smart-Sammlung aus Filter …", en: "New Smart Collection from Filter …")) {
                    model.promptForNewSmartCollection()
                }
                .disabled(!model.canCreateSmartCollection)
                Button(L10n.text("Sammlung umbenennen …", en: "Rename Collection …")) {
                    if let collection = model.selectedCollection { model.promptToRename(collection) }
                }
                .disabled(model.selectedCollection == nil)
                Button(L10n.text("Sammlung löschen …", en: "Delete Collection …")) {
                    model.collectionPendingDeletion = model.selectedCollection
                }
                .disabled(model.selectedCollection == nil)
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
                Button(L10n.text("Abgelehnte in den Papierkorb legen …", en: "Move Rejected Photos to the Trash …")) {
                    model.askToTrashRejected()
                }
                .disabled(!model.canTrashRejected)
                Button(L10n.text("Überzählige Duplikate ablehnen …", en: "Reject Surplus Duplicates …")) {
                    model.showsSurplusConfirmation = true
                }
                .disabled(model.cleanup.surplusCount == 0 || model.checkingDuplicates)
            }
            CommandGroup(after: .pasteboard) {
                Divider()
                Button(L10n.text("Fotos suchen", en: "Find Photos")) { model.focusSearchField() }
                    .keyboardShortcut("f", modifiers: .command)
            }
            // No key equivalents here: the keys in brackets are handled by the grid
            // and the loupe, see PhotoCommand.keyCommand.
            CommandMenu(L10n.text("Foto", en: "Photo")) {
                Button(L10n.text("Lupe (E)", en: "Loupe (E)")) { model.perform(.showLoupe) }
                    .disabled(model.items.isEmpty || model.viewMode == .loupe)
                Button(L10n.text("Raster (G)", en: "Grid (G)")) { model.perform(.showGrid) }
                    .disabled(model.viewMode == .grid)
                Button(L10n.text("Entwickeln (D)", en: "Develop (D)")) { model.perform(.showDevelop) }
                    .disabled(!model.canDevelop || model.viewMode == .develop)
                Button(L10n.text("Karte (M)", en: "Map (M)")) { model.perform(.showMap) }
                    .disabled(model.viewMode == .map)
                ForEach(DevelopSettings.QuarterTurn.allCases, id: \.self) { turn in
                    Button(turn.title) { model.perform(.rotate(turn)) }
                        .disabled(!model.canRate)
                }
                Button(L10n.text("Ähnliche Fotos zeigen", en: "Show Similar Photos")) { model.perform(.showSimilar) }
                    .disabled(!model.canShowSimilar)
                Divider()
                Group {
                    Button(L10n.text("Keine Bewertung (0)", en: "No Rating (0)")) { model.perform(.rate(0)) }
                    ForEach(1...5, id: \.self) { stars in
                        Button("\(String(repeating: "★", count: stars)) (\(stars))") {
                            model.perform(.rate(stars))
                        }
                    }
                    Divider()
                    Button(L10n.text("Als ausgewählt markieren (P)", en: "Flag as Picked (P)")) { model.perform(.flag(.picked)) }
                    Button(L10n.text("Als abgelehnt markieren (X)", en: "Flag as Rejected (X)")) { model.perform(.flag(.rejected)) }
                    Button(L10n.text("Markierung entfernen (U)", en: "Remove Flag (U)")) { model.perform(.flag(.unflagged)) }
                }
                .disabled(!model.canRate)
                Divider()
                Menu(PhotoColor.menuTitle) {
                    ForEach(PhotoColor.allCases, id: \.self) { label in
                        Button(label.title) { model.perform(.colorLabel(label)) }
                    }
                }
                .disabled(!model.canRate)
                Button(L10n.text("Stichwörter … (K)", en: "Keywords … (K)")) { model.perform(.editKeywords) }
                    .disabled(!model.canRate)
                Button(L10n.text("Titel und Beschreibung … (T)", en: "Title and Description … (T)")) {
                    model.perform(.editCaption)
                }
                .disabled(!model.canRate)
                Divider()
                Menu(L10n.text("Bearbeiten in", en: "Edit In")) {
                    ForEach(model.developers) { developer in
                        Button(developer.name) { model.sendTargets(to: developer) }
                            .disabled(!model.canRate)
                    }
                    if !model.developers.isEmpty { Divider() }
                    SettingsLink {
                        Text(L10n.text("Externe Entwickler einrichten …", en: "Set Up External Developers …"))
                    }
                }
                Button(L10n.text("Ergebnisse abholen", en: "Collect Results")) { model.collectExternalResults() }
                    .disabled(model.developers.isEmpty || model.isCollecting)
                Divider()
                Button(L10n.text("Einstellungen kopieren", en: "Copy Settings")) { model.perform(.copySettings) }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                    .disabled(model.focusedID == nil)
                Button(L10n.text("Einstellungen einfügen", en: "Paste Settings")) { model.perform(.pasteSettings) }
                    .keyboardShortcut("v", modifiers: [.command, .shift])
                    .disabled(!model.canPasteSettings)
                Menu(L10n.text("Vorgabe anwenden", en: "Apply Preset")) {
                    ForEach(model.presets) { preset in
                        Button(preset.name) { model.applyPreset(preset) }
                    }
                }
                .disabled(!model.canRate || model.presets.isEmpty)
                Button(L10n.text("Als Vorgabe sichern …", en: "Save as Preset …")) { model.promptForNewPreset() }
                    .disabled(model.focusedID == nil)
                Button(L10n.text("Entwicklung zurücksetzen", en: "Reset Develop Settings")) { model.perform(.resetSettings) }
                    .disabled(!model.canRate)
                Divider()
                Button(L10n.text("Stapeln", en: "Stack")) { model.perform(.stack) }
                    .keyboardShortcut("g", modifiers: .command)
                    .disabled(!model.canStack)
                Button(L10n.text("Stapel auflösen", en: "Unstack")) { model.perform(.unstack) }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
                    .disabled(!model.canUnstack)
                Button(
                    model.stacksExpanded
                        ? L10n.text("Stapel einklappen (S)", en: "Collapse Stacks (S)")
                        : L10n.text("Stapel ausklappen (S)", en: "Expand Stacks (S)")
                ) {
                    model.perform(.toggleStacks)
                }
                Divider()
                // For the selection, or for every photo shown if nothing is selected.
                Button(L10n.text("Standard-Vorschauen erstellen", en: "Make Standard Previews")) {
                    model.requestPreviews(.standard)
                }
                .disabled(!model.canMakePreviews)
                Button(L10n.text("1:1-Vorschauen erstellen", en: "Make 1:1 Previews")) {
                    model.requestPreviews(.full)
                }
                .disabled(!model.canMakePreviews)
                Button(L10n.text("Smart-Vorschauen erstellen", en: "Make Smart Previews")) {
                    model.requestSmartPreviews()
                }
                .disabled(!model.canMakePreviews || model.isWorkingOnOutput)
                Button(L10n.text("Miniaturen neu erstellen", en: "Make Thumbnails Again")) {
                    model.requestThumbnails()
                }
                .disabled(!model.canMakePreviews || model.isWorkingOnOutput)
                Divider()
                Menu(L10n.text("Zur Sammlung hinzufügen", en: "Add to Collection")) {
                    ForEach(model.manualCollections) { collection in
                        Button(collection.name) { model.addTargets(toCollection: collection.id) }
                    }
                }
                .disabled(!model.canRate || model.manualCollections.isEmpty)
                Button(L10n.text("Aus Sammlung entfernen (⌫)", en: "Remove from Collection (⌫)")) {
                    model.perform(.removeFromCollection)
                }
                .disabled(!model.canRemoveFromCollection)
            }
        }

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

/// Makes the app a regular foreground app when started via `swift run` or Xcode.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    /// Quitting waits for the backup that is due, if the settings ask for one.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model = AppModel.current else { return .terminateNow }
        guard !model.isPreparingRestore else { return .terminateCancel }
        model.develop.commit()
        guard model.pendingWrite != nil || model.isBackupDue else { return .terminateNow }
        Task { @MainActor in
            await model.pendingWrite?.value
            if model.isBackupDue { await model.backUpBeforeQuitting() }
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
