import FolioCatalog
import FolioCore
import FolioImport
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        NavigationSplitView {
            List(selection: $model.selection) {
                Section(L10n.text("Katalog", en: "Catalog")) {
                    Label(L10n.text("Alle Fotos", en: "All Photos"), systemImage: "photo.on.rectangle")
                        .badge(model.totalCount)
                        .tag(SidebarSelection.all)
                    CleanupRows()
                }
                Section(L10n.text("Ordner", en: "Folders")) {
                    ForEach(model.folders) { folder in
                        Label(folder.displayName, systemImage: "folder")
                            .badge(folder.assetCount)
                            .help("\(folder.volumeName): /\(folder.path)")
                            .tag(SidebarSelection.folder(folder.id))
                    }
                }
                CollectionsSection()
                KeywordsSection()
                PeopleSection()
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 240)
            .nameAlerts()
        } detail: {
            VStack(spacing: 0) {
                // The loupe gets the whole area. Filters stay in effect and decide
                // which photos the arrow keys step through.
                if model.viewMode == .grid {
                    CleanupBar()
                    FilterBar()
                    if model.showsTimeline {
                        CaptureTimeline(
                            buckets: model.timeline,
                            selection: model.filter.captureRange
                        ) { range in
                            model.filter.captureRange = range
                        }
                    }
                    Divider()
                }
                // The grid stays in place under the loupe, so it keeps its scroll position.
                ThumbnailGrid(
                    items: model.items,
                    previews: model.catalog?.previews,
                    thumbnailGeneration: model.thumbnailGeneration,
                    selection: model.selectedIDs,
                    focusedID: model.focusedID,
                    isActive: model.viewMode == .grid,
                    onSelect: { model.select($0, clicked: $1) },
                    onCommand: { model.perform($0) },
                    contextMenu: { model.makeGridContextMenu() }
                )
                .overlay {
                    if model.viewMode == .loupe, let photo = model.focusedPhoto {
                        LoupeScreen(photo: photo)
                    } else if model.viewMode == .develop, let photo = model.focusedPhoto {
                        DevelopScreen(photo: photo)
                    } else if model.viewMode == .map {
                        PhotoMap()
                    }
                }
                .overlay {
                    if model.viewMode == .map {
                        // The map says itself when it has nothing to show.
                    } else if model.items.isEmpty, model.filter.narrowsWithinScope {
                        ContentUnavailableView {
                            Label(L10n.text("Keine Treffer", en: "No Matches"), systemImage: "line.3.horizontal.decrease.circle")
                        } description: {
                            Text(
                                L10n.text(
                                    "Kein Foto passt zu den gesetzten Filtern.",
                                    en: "No photo matches the current filters."
                                )
                            )
                        } actions: {
                            Button(L10n.text("Filter zurücksetzen", en: "Reset Filters")) { model.resetFilter() }
                        }
                    } else if model.items.isEmpty, model.selection == .rejected {
                        ContentUnavailableView(
                            L10n.text("Keine abgelehnten Fotos", en: "No Rejected Photos"),
                            systemImage: "xmark.circle",
                            description: Text(
                                L10n.text(
                                    "Lehne Fotos mit X ab. Hier siehst du sie gesammelt und legst sie in den Papierkorb.",
                                    en: "Reject photos with X. Here you see them together and move them to the Trash."
                                )
                            )
                        )
                    } else if model.items.isEmpty, model.selection == .duplicates {
                        ContentUnavailableView(
                            L10n.text("Keine Duplikate", en: "No Duplicates"),
                            systemImage: "square.on.square",
                            description: Text(
                                L10n.text(
                                    "Keine Datei liegt mehrfach im Katalog.",
                                    en: "No file is in the catalog more than once."
                                )
                            )
                        )
                    } else if model.items.isEmpty, let collection = model.selectedCollection {
                        EmptyCollectionView(collection: collection)
                    } else if model.items.isEmpty, model.selectedKeyword != nil {
                        ContentUnavailableView(
                            L10n.text("Keine Fotos", en: "No Photos"),
                            systemImage: "tag",
                            description: Text(
                                L10n.text(
                                    "Kein Foto trägt dieses Stichwort. Wähle an anderer Stelle Fotos aus und drücke K, um es zuzuweisen.",
                                    en: "No photo carries this keyword. Select photos elsewhere and press K to assign it."
                                )
                            )
                        )
                    } else if model.items.isEmpty, !model.isImporting {
                        ContentUnavailableView(
                            L10n.text("Noch keine Fotos", en: "No Photos Yet"),
                            systemImage: "photo",
                            description: Text(
                                L10n.text(
                                    "Füge mit ⇧⌘I oder der Schaltfläche + einen Ordner mit Fotos hinzu.",
                                    en: "Add a folder of photos with ⇧⌘I or the + button."
                                )
                            )
                        )
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 0) {
                    CleanupStatusBar()
                    if let progress = model.importProgress {
                        ImportStatusBar(progress: progress, isRunning: model.isImporting)
                    }
                    PreviewStatusBar()
                    ExternalStatusBar()
                    EditStatusBar()
                    OutputStatusBar()
                    InsightStatusBar()
                }
            }
            .cleanupAlerts()
            .previewAlerts()
            .outputSheets()
            .insightAlerts()
            .externalAlerts()
            .toolbar {
                ToolbarItem {
                    Picker(
                        L10n.text("Ansicht", en: "View"),
                        selection: Binding(get: { model.viewMode }, set: { model.setViewMode($0) })
                    ) {
                        Label(L10n.text("Raster", en: "Grid"), systemImage: "square.grid.3x3").tag(ViewMode.grid)
                        Label(L10n.text("Lupe", en: "Loupe"), systemImage: "photo").tag(ViewMode.loupe)
                        Label(L10n.text("Karte", en: "Map"), systemImage: "map").tag(ViewMode.map)
                    }
                    .pickerStyle(.segmented)
                    .help(
                        L10n.text(
                            "Raster (G), Lupe (E, Eingabetaste, Doppelklick) oder Karte (M)",
                            en: "Grid (G), loupe (E, Return, double-click) or map (M)"
                        )
                    )
                    .disabled(model.items.isEmpty && model.viewMode != .map)
                }
                ToolbarItem {
                    Button {
                        model.chooseFolderToImport()
                    } label: {
                        Label(L10n.text("Ordner hinzufügen", en: "Add Folder"), systemImage: "plus")
                    }
                    .disabled(model.isImporting)
                }
            }
            .navigationSubtitle(
                model.filter.narrowsWithinScope
                    ? Texts.photoCount(model.items.count, of: model.scopeCount)
                    : Texts.photoCount(model.items.count)
            )
        }
        .sheet(isPresented: $model.showsKeywordEditor, onDismiss: { model.keywordEditorDidClose() }) {
            KeywordEditor()
                .environment(model)
        }
        .sheet(isPresented: $model.showsCaptionEditor) {
            CaptionEditor(summary: model.captionSummary)
                .environment(model)
        }
        .sheet(item: $model.suggestionsPerson, onDismiss: { model.suggestions = [] }) { person in
            PersonSuggestionsSheet(person: person)
                .environment(model)
        }
        .alert(
            L10n.text("Fehler", en: "Error"),
            isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )
        ) {
            Button("OK") {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

struct ImportStatusBar: View {
    let progress: ImportProgress
    let isRunning: Bool

    var body: some View {
        HStack(spacing: 12) {
            if isRunning {
                ProgressView(value: progress.fraction)
                    .frame(width: 160)
            } else {
                Image(systemName: progress.failed > 0 ? "exclamationmark.triangle" : "checkmark.circle")
            }
            Text(progress.summary)
                .font(.callout)
                .monospacedDigit()
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
    }
}
