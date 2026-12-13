import FolioCatalog
import FolioImport
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        NavigationSplitView {
            List(selection: $model.selection) {
                Section("Katalog") {
                    Label("Alle Fotos", systemImage: "photo.on.rectangle")
                        .badge(model.totalCount)
                        .tag(SidebarSelection.all)
                }
                Section("Ordner") {
                    ForEach(model.folders) { folder in
                        Label(folder.displayName, systemImage: "folder")
                            .badge(folder.assetCount)
                            .help("\(folder.volumeName): /\(folder.path)")
                            .tag(SidebarSelection.folder(folder.id))
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 240)
        } detail: {
            VStack(spacing: 0) {
                // The loupe gets the whole area. Filters stay in effect and decide
                // which photos the arrow keys step through.
                if model.viewMode == .grid {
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
                    selection: model.selectedIDs,
                    focusedID: model.focusedID,
                    isActive: model.viewMode == .grid,
                    onSelect: { model.select($0, clicked: $1) },
                    onCommand: { model.perform($0) }
                )
                .overlay {
                    if model.viewMode == .loupe, let photo = model.focusedPhoto {
                        LoupeScreen(photo: photo)
                    }
                }
                .overlay {
                    if model.items.isEmpty, model.filter.narrowsWithinFolder {
                        ContentUnavailableView {
                            Label("Keine Treffer", systemImage: "line.3.horizontal.decrease.circle")
                        } description: {
                            Text("Kein Foto passt zu den gesetzten Filtern.")
                        } actions: {
                            Button("Filter zurücksetzen") { model.resetFilter() }
                        }
                    } else if model.items.isEmpty, !model.isImporting {
                        ContentUnavailableView(
                            "Noch keine Fotos",
                            systemImage: "photo",
                            description: Text("Füge über Ablage › Ordner hinzufügen … einen Ordner hinzu.")
                        )
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let progress = model.importProgress {
                    ImportStatusBar(progress: progress, isRunning: model.isImporting)
                }
            }
            .toolbar {
                ToolbarItem {
                    Picker(
                        "Ansicht",
                        selection: Binding(get: { model.viewMode }, set: { model.setViewMode($0) })
                    ) {
                        Label("Raster", systemImage: "square.grid.3x3").tag(ViewMode.grid)
                        Label("Lupe", systemImage: "photo").tag(ViewMode.loupe)
                    }
                    .pickerStyle(.segmented)
                    .help("Raster (G) oder Lupe (E, Eingabetaste, Doppelklick)")
                    .disabled(model.items.isEmpty)
                }
                ToolbarItem {
                    Button {
                        model.chooseFolderToImport()
                    } label: {
                        Label("Ordner hinzufügen", systemImage: "plus")
                    }
                    .disabled(model.isImporting)
                }
            }
            .navigationSubtitle(
                model.filter.narrowsWithinFolder
                    ? "\(model.items.count) von \(model.scopeCount) Fotos"
                    : "\(model.items.count) Fotos"
            )
        }
        .alert(
            "Fehler",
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
