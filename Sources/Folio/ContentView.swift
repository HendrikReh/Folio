import FolioCatalog
import FolioCore
import FolioImport
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undoManager

    @AppStorage(PanelKey.timeline) private var showsTimeline = false
    @AppStorage(PanelKey.library) private var showsLibrary = true
    @AppStorage(PanelKey.inspector) private var showsInspector = true
    @AppStorage(PanelKey.filmstrip) private var showsFilmstrip = true
    @AppStorage(PanelKey.gridFilmstrip) private var showsGridFilmstrip = false
    @AppStorage("gridSize") private var gridSize = 140.0
    @State private var gridWidth: CGFloat = 0
    @State private var confirmsTrust = false

    private var browsing: Bool { model.viewMode == .grid || model.viewMode == .loupe }

    private var showsStrip: Bool {
        switch model.viewMode {
        case .grid: showsGridFilmstrip
        case .loupe, .develop: showsFilmstrip
        case .map: false
        }
    }

    var body: some View {
        @Bindable var model = model

        VStack(spacing: 0) {
            if let problem = model.catalogProblem {
                CatalogProblemView(problem: problem)
            } else {
                if model.catalog != nil, !model.permitsExternalWork {
                    HStack {
                        Text(L10n.text("Eingeschränkter Katalog", en: "Restricted catalog"))
                        Button(L10n.text("Katalog vertrauen …", en: "Trust Catalog…")) { confirmsTrust = true }
                    }
                    .padding(6)
                    .alert(L10n.text("Diesem Katalog vertrauen?", en: "Trust this catalog?"),
                           isPresented: $confirmsTrust) {
                        Button(L10n.text("Vertrauen", en: "Trust")) { Task { await model.trustCurrentCatalog() } }
                        Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
                    } message: {
                        Text(L10n.text(
                            "Damit erlaubst du Sidecars, Kopien, Exporte, externe Programme und gemeinsame Einstellungen auf diesem Mac.",
                            en: "This allows sidecars, copies, exports, external apps and shared settings on this Mac."))
                    }
                }
                library
            }
            ActivityBar()
        }
        .background(Color(white: 0.1))
        .navigationTitle(model.scopeTitle)
        .navigationSubtitle(model.scopeSubtitle)
        .toolbar { LibraryToolbar(model: model, showsLibrary: $showsLibrary, showsInspector: $showsInspector) }
        .preferredColorScheme(.dark)
        .nameAlerts()
        .cleanupAlerts()
        .previewAlerts()
        .outputSheets()
        .insightAlerts()
        .externalAlerts()
        .overlay {
            if model.isOpeningCatalog {
                ProgressView(L10n.text("Öffne Katalog …", en: "Opening catalog …")).padding().background(.regularMaterial)
            }
        }
        .task { await model.openCatalog() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)) { _ in
            model.sidecars.schedule(after: .zero)
            model.followEditedCopies()
            // The volume may be the one with the missing catalog.
            if let problem = model.catalogProblem, Catalog.exists(at: problem.url) { model.retryCatalog() }
        }
        .onChange(of: undoManager, initial: true) { _, manager in model.undoManager = manager }
        .sheet(isPresented: $model.showsKeywordEditor, onDismiss: { model.keywordEditorDidClose() }) {
            KeywordEditor()
                .environment(model)
        }
        .sheet(isPresented: $model.showsShortcuts) { ShortcutsSheet() }
        .sheet(item: $model.ruleDraft) { draft in
            RuleEditor(draft: draft)
                .environment(model)
        }
        .sheet(item: $model.importPreview) { preview in
            ImportPreviewSheet(preview: preview)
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
            isPresented: $model.errorMessage.isPresent()
        ) {
            Button("OK") {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private var library: some View {
        GeometryReader { area in
            let width = area.size.width
            let right = browsing && showsInspector
            // Leave space for the picture even with both panels at their limits.
            let sideLimit = right && showsLibrary ? (width - 372) / 2 : width - 366
            let leftLimit = model.viewMode == .develop ? width - 654 : sideLimit
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    if showsLibrary {
                        ResizablePanel(.left, key: "libraryWidth", label: L10n.text("Bibliothek", en: "Library"),
                                       initial: min(280, max(205, width * 0.19)),
                                       limits: 190...max(190, min(500, leftLimit))) {
                            LibrarySidebar()
                        }
                    }
                    // Keep the grid mounted behind other modes to preserve its scroll position.
                    workspace
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                    if right {
                        ResizablePanel(.right, key: "inspectorWidth", label: L10n.text("Fotodetails", en: "Photo details"),
                                       initial: min(300, max(215, width * 0.19)),
                                       limits: 205...max(205, min(500, sideLimit))) {
                            PhotoInspector()
                        }
                    }
                }
                if model.viewMode == .grid { LibraryFooter(gridSize: $gridSize, gridWidth: gridWidth) }
                // One view for all modes, so the strip keeps its position.
                if showsStrip {
                    ResizablePanel(.bottom, key: "filmstripHeight", label: L10n.text("Filmstreifen", en: "Filmstrip"),
                                   initial: 94, limits: 76...max(76, min(300, area.size.height * 0.4))) {
                        thumbnails(filmstrip: true)
                    }
                }
            }
        }
    }

    private func thumbnails(filmstrip: Bool) -> ThumbnailGrid {
        ThumbnailGrid(
            snapshot: model.library.grid,
            previews: model.catalog?.previews,
            thumbnailGeneration: model.thumbnailGeneration,
            selection: model.selectedIDs,
            focusedID: model.focusedID,
            isActive: model.viewMode == .grid,
            onSelect: { model.select($0, clicked: $1) },
            onCommand: { model.perform($0) },
            contextMenu: { model.makeGridContextMenu() },
            filmstrip: filmstrip,
            gridSize: gridSize,
            makePreview: { await model.makeGridPreview(of: $0, level: $1) }
        )
    }

    private var workspace: some View {
        VStack(spacing: 0) {
            // The map shows what the filters let through as well.
            if model.viewMode == .grid || model.viewMode == .map {
                if model.viewMode == .grid { CleanupBar() }
                FilterBar().disabled(model.totalCount == 0)
                if showsTimeline {
                    CaptureTimeline(buckets: model.timeline, selection: model.filter.captureRange) { range in
                        model.filter.captureRange = range
                    }
                }
            }
            thumbnails(filmstrip: false)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { gridWidth = $0 }
                // VoiceOver must not find the photos behind the loupe, Develop and the map.
                .accessibilityHidden(model.viewMode != .grid)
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
                                    "Lehne Fotos mit X ab. Hier siehst du sie gesammelt und schließt sie aus dem Katalog aus. Die Dateien bleiben erhalten.",
                                    en: "Reject photos with X. Here you see them together and exclude them from the catalog. The files are kept."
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
                    } else if model.items.isEmpty, model.selection == .damaged {
                        ContentUnavailableView(
                            L10n.text("Keine beschädigten Dateien", en: "No Damaged Files"),
                            systemImage: "checkmark.circle",
                            description: Text(
                                L10n.text(
                                    "Von keiner Datei im Katalog ist ein Schaden bekannt. „Foto › Originale auf Schäden prüfen“ liest sie ganz.",
                                    en: "No file in the catalog is known to be damaged. “Photo › Check Originals for Damage” reads them in full."
                                )
                            )
                        )
                    } else if model.items.isEmpty, let collection = model.selectedCollection {
                        EmptyCollectionView(collection: collection)
                    } else if model.items.isEmpty, model.selectedCollectionGroup != nil {
                        EmptyCollectionGroupView()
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
                        ContentUnavailableView {
                            Label(L10n.text("Noch keine Fotos", en: "No Photos Yet"), systemImage: "photo")
                        } description: {
                            Text(
                                L10n.text(
                                    "Folio liest die Fotos dort, wo sie liegen. Die Originale bleiben unverändert.",
                                    en: "Folio reads photos where they are. The originals stay untouched."
                                )
                            )
                        } actions: {
                            Button(L10n.text("Fotos oder Ordner hinzufügen …", en: "Add Photos or Folders …")) {
                                model.choosePhotosToImport()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
        }
    }
}
