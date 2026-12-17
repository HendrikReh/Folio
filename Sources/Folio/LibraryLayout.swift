import FolioCatalog
import FolioCore
import SwiftUI

struct LibraryHeader: View {
    @Environment(AppModel.self) private var model
    @AppStorage("whiteLoupeBackground") private var whiteBackground = false
    @Binding var showsLibrary: Bool
    @Binding var showsInspector: Bool
    let browsing: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 32, height: 32)
                .accessibilityHidden(true)
            Text(AppInfo.name).font(.title2.weight(.semibold)).padding(.leading, -6)
            Divider().frame(height: 17)
            panelButton("sidebar.left", L10n.text("Bibliothek", en: "Library"), $showsLibrary)
            Spacer()
            if model.viewMode != .map {
                RotationButtons().labelStyle(.iconOnly)
                Divider().frame(height: 17)
                ZoomButtons()
                if model.viewMode == .loupe {
                    let title = whiteBackground
                        ? L10n.text("Schwarzer Hintergrund", en: "Black Background")
                        : L10n.text("Weißer Hintergrund", en: "White Background")
                    Button { whiteBackground.toggle() } label: {
                        Label(title, systemImage: "circle.lefthalf.filled").labelStyle(.iconOnly)
                    }
                    .help(title)
                }
                Spacer()
            }
            mode(.grid, "square.grid.3x3", L10n.text("Raster", en: "Grid"), "G")
            mode(.loupe, "photo", L10n.text("Lupe", en: "Loupe"), "E")
            mode(.develop, "slider.horizontal.3", L10n.text("Entwickeln", en: "Develop"), "D")
            mode(.map, "map", L10n.text("Karte", en: "Map"), "M")
            if browsing {
                Divider().frame(height: 17)
                panelButton("sidebar.right", L10n.text("Fotodetails", en: "Photo details"), $showsInspector)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .frame(height: 46)
    }

    private func panelButton(_ icon: String, _ title: String, _ binding: Binding<Bool>) -> some View {
        Toggle(isOn: binding) { Label(title, systemImage: icon) }
            .labelStyle(.iconOnly)
            .toggleStyle(.button)
            .foregroundStyle(binding.wrappedValue ? .primary : .secondary)
            .help(title)
    }

    private func mode(_ mode: ViewMode, _ icon: String, _ title: String, _ shortcut: String) -> some View {
        let active = mode == model.viewMode
        return Button {
            model.setViewMode(mode)
        } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(active ? .primary : .secondary)
                .frame(height: 46)
                .contentShape(Rectangle())
                .overlay(alignment: .bottom) {
                    if active { Rectangle().fill(.primary).frame(height: 2) }
                }
        }
        .accessibilityAddTraits(active ? .isSelected : [])
        .help("\(title) (\(shortcut))")
        .disabled(model.items.isEmpty && model.viewMode != .map)
    }
}

/// Keep the entire heading clickable, including in an empty section.
/// Accessory menus are separate buttons so opening a menu never folds its rows.
struct PanelHeading: View {
    let title: String
    @Binding var expanded: Bool

    var body: some View {
        Button { expanded.toggle() } label: {
            HStack(spacing: 7) {
                Image(systemName: expanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).frame(width: 11)
                Text(title).font(.system(size: 12, weight: .semibold))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(Color(white: 0.19))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(expanded
            ? L10n.text("Ausgeklappt", en: "Expanded")
            : L10n.text("Eingeklappt", en: "Collapsed"))
    }
}

struct LibrarySection<Rows: View>: View {
    let title: String
    @Binding var expanded: Bool
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        PanelHeading(title: title, expanded: $expanded)
            .overlay(alignment: .bottom) { Color.black.opacity(0.55).frame(height: 1) }
            .selectionDisabled()
            .listRowInsets(EdgeInsets())
        if expanded { rows() }
    }
}

struct LibrarySidebar: View {
    @Environment(AppModel.self) private var model
    @AppStorage("showsCatalogList") private var catalog = true
    @AppStorage("showsFolderList") private var folders = true

    var body: some View {
        VStack(spacing: 0) {
            PhotoPanel(L10n.text("Navigator", en: "Navigator"), key: "showsNavigator", expanded: false) {
                NavigatorPreview()
            }
            // Folding the selected row out of sight must not clear the scope.
            List(selection: Binding(get: { model.selection }, set: { if let scope = $0 { model.selection = scope } })) {
                LibrarySection(title: L10n.text("Katalog", en: "Catalog"), expanded: $catalog) {
                    Label(L10n.text("Alle Fotos", en: "All Photos"), systemImage: "photo.on.rectangle")
                        .badge(model.totalCount)
                        .tag(SidebarSelection.all)
                    CleanupRows()
                }
                LibrarySection(title: L10n.text("Ordner", en: "Folders"), expanded: $folders) {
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
            .listStyle(.plain)
            .tint(.secondary)
            .environment(\.defaultMinListRowHeight, 26)
            .scrollContentBackground(.hidden)
            .controlSize(.small)
            Divider()
            HStack {
                Button { model.choosePhotosToImport() } label: {
                    Label(L10n.text("Import", en: "Import"), systemImage: "plus").frame(maxWidth: .infinity)
                }
                .disabled(model.isImporting)
                Button { model.beginExport() } label: {
                    Text(L10n.text("Export", en: "Export")).frame(maxWidth: .infinity)
                }
                .disabled(model.items.isEmpty || model.isWorkingOnOutput)
            }
            .padding(9)
        }
        .background(Color(white: 0.16))
    }
}

struct LibraryFooter: View {
    @Environment(AppModel.self) private var model
    @Binding var showsFilmstrip: Bool
    @Binding var gridSize: Double

    var body: some View {
        HStack(spacing: 10) {
            Button { showsFilmstrip.toggle() } label: {
                Label(L10n.text("Filmstreifen", en: "Filmstrip"), systemImage: "film")
                Image(systemName: showsFilmstrip ? "chevron.down" : "chevron.up").font(.caption2)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .help(L10n.text("Filmstreifen ein- oder ausblenden", en: "Show or hide filmstrip"))
            Divider().frame(height: 15)
            HStack(spacing: 10) {
                Text(model.filter.narrowsWithinScope
                     ? Texts.photoCount(model.items.count, of: model.scopeCount)
                     : Texts.photoCount(model.items.count))
                if !model.selectedIDs.isEmpty {
                    Text(L10n.text("\(model.selectedIDs.count) ausgewählt", en: "\(model.selectedIDs.count) selected"))
                        .foregroundStyle(.secondary)
                }
                if let photo = model.focusedPhoto {
                    ViewThatFits(in: .horizontal) {
                        Text(photo.fileName).help(photo.fileName)
                        Spacer(minLength: 0)
                    }
                    .layoutPriority(-1)
                }
            }
            .lineLimit(1)
            .frame(minWidth: 208, maxWidth: .infinity, alignment: .leading)
            .layoutPriority(-1)
            if model.viewMode == .grid {
                FilterBar().frame(minWidth: 400, maxWidth: 780)
                Divider().frame(height: 15)
                Image(systemName: "square.grid.2x2").foregroundStyle(.secondary)
                Slider(value: $gridSize, in: 96...240, step: 4) {
                    Text(L10n.text("Miniaturgröße", en: "Thumbnail size"))
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 86)
            }
        }
        .font(.callout)
        .frame(minHeight: 34)
        .padding(.horizontal, 12)
    }
}
