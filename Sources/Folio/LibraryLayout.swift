import FolioCatalog
import FolioCore
import SwiftUI

/// Where the visibility of the window's parts is stored.
enum PanelKey {
    static let library = "showsLibrary"
    static let inspector = "showsInspector"
    static let timeline = "showsTimeline"
    /// The filmstrip of the loupe and the develop view.
    static let filmstrip = "showsFilmstrip"
    /// The grid has a switch of its own, off at first: there the strip shows the same
    /// photos a second time.
    static let gridFilmstrip = "showsGridFilmstrip"
    static let whiteLoupe = "whiteLoupeBackground"
}

extension ViewMode {
    var title: String {
        switch self {
        case .grid: L10n.text("Raster", en: "Grid")
        case .loupe: L10n.text("Lupe", en: "Loupe")
        case .develop: L10n.text("Entwickeln", en: "Develop")
        case .map: L10n.text("Karte", en: "Map")
        }
    }

    /// The key that opens the view, see `PhotoCommand.keyCommand`.
    var key: String {
        switch self {
        case .grid: "G"
        case .loupe: "E"
        case .develop: "D"
        case .map: "M"
        }
    }
}

/// The window's toolbar. It holds the same items in every view, so nothing moves under
/// the pointer when the view changes. What only one view needs is in that view's bar.
struct LibraryToolbar: ToolbarContent {
    let model: AppModel
    @Binding var showsLibrary: Bool
    @Binding var showsInspector: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            panelToggle("sidebar.left", L10n.text("Bibliothek ein- oder ausblenden", en: "Show or hide the library"),
                        $showsLibrary)
        }
        ToolbarItem(placement: .principal) {
            Picker(L10n.text("Ansicht", en: "View"), selection: Binding(
                get: { model.viewMode }, set: { model.setViewMode($0) })) {
                ForEach(ViewMode.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode).help("\(mode.title) (\(mode.key))")
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(model.items.isEmpty && model.viewMode != .map)
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { model.choosePhotosToImport() } label: {
                Label(L10n.text("Import", en: "Import"), systemImage: "plus").labelStyle(.titleAndIcon)
            }
            .help(L10n.text("Fotos oder Ordner hinzufügen (⇧⌘I)", en: "Add photos or folders (⇧⌘I)"))
            .disabled(model.isImporting || model.catalog == nil)
            Button { model.beginExport() } label: {
                Label(L10n.text("Export", en: "Export"), systemImage: "square.and.arrow.up").labelStyle(.titleAndIcon)
            }
            .help(L10n.text("Ausgewählte Fotos exportieren (⇧⌘E)", en: "Export the selected photos (⇧⌘E)"))
            .disabled(model.items.isEmpty || model.isWorkingOnOutput)
            panelToggle("sidebar.right", L10n.text("Fotodetails ein- oder ausblenden", en: "Show or hide the photo details"),
                        $showsInspector)
                // Develop has its own panel and the map none. The button keeps its place.
                .disabled(model.viewMode == .develop || model.viewMode == .map)
        }
    }

    private func panelToggle(_ icon: String, _ title: String, _ shown: Binding<Bool>) -> some View {
        Button { shown.wrappedValue.toggle() } label: { Label(title, systemImage: icon) }
            .help(title)
            .accessibilityValue(shown.wrappedValue
                ? L10n.text("Eingeblendet", en: "Shown") : L10n.text("Ausgeblendet", en: "Hidden"))
    }
}

/// An icon button in one of the bars: a target large enough to hit, and a background
/// that shows what the pointer is on and what is switched on.
struct BarButtonStyle: ButtonStyle {
    var isOn = false
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fixedSize()
            .padding(.horizontal, 5)
            .frame(minWidth: 26, minHeight: 24)
            .background(
                .primary.opacity(configuration.isPressed ? 0.22 : isOn ? 0.16 : hovering && isEnabled ? 0.09 : 0),
                in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.35)
            .onHover { hovering = $0 }
    }
}

/// Shows or hides the filmstrip, first in the bar above it.
struct FilmstripToggle: View {
    @AppStorage private var shown: Bool

    init(inGrid: Bool = false) {
        _shown = AppStorage(wrappedValue: !inGrid, inGrid ? PanelKey.gridFilmstrip : PanelKey.filmstrip)
    }

    var body: some View {
        let title = L10n.text("Filmstreifen ein- oder ausblenden", en: "Show or hide the filmstrip")
        Button { shown.toggle() } label: { Image(systemName: "film") }
            .buttonStyle(BarButtonStyle(isOn: shown))
            .help(title)
            .accessibilityLabel(title)
            .accessibilityAddTraits(shown ? .isSelected : [])
    }
}

/// Keep the entire heading clickable, including in an empty section.
/// Accessory menus are separate buttons so opening a menu never folds its rows.
struct PanelHeading: View {
    let title: String
    @Binding var expanded: Bool
    /// A list adds a margin of its own.
    var inset: CGFloat = 10

    static let insetInList: CGFloat = 2

    var body: some View {
        Button { expanded.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(expanded ? 90 : 0)).frame(width: 11)
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, inset)
            .frame(height: 30)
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
        PanelHeading(title: title, expanded: $expanded, inset: PanelHeading.insetInList)
            .sectionHeadingRow()
        if expanded { rows() }
    }
}

extension View {
    /// The row a section of the sidebar starts with: not a choice in the list, and
    /// without the list's own lines and margins.
    func sectionHeadingRow() -> some View {
        selectionDisabled().listRowSeparator(.hidden).listRowInsets(EdgeInsets())
    }
}

/// Says what belongs into an empty section of the sidebar, and how it gets there.
struct EmptySectionHint: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.tertiary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 17)
            .selectionDisabled()
            .listRowSeparator(.hidden)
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
            SteadyList(selection: Binding(get: { model.selection }, set: { if let scope = $0 { model.selection = scope } })) {
                LibrarySection(title: L10n.text("Katalog", en: "Catalog"), expanded: $catalog) {
                    Label(L10n.text("Alle Fotos", en: "All Photos"), systemImage: "photo.on.rectangle")
                        .countBadge(model.totalCount)
                        .tag(SidebarSelection.all)
                        .listRowSeparator(.hidden)
                    CleanupRows()
                }
                LibrarySection(title: L10n.text("Ordner", en: "Folders"), expanded: $folders) {
                    ForEach(model.folders, id: \.sidebarRow) { folder in
                        Label(folder.displayName, systemImage: "folder")
                            .countBadge(folder.assetCount)
                            .help("\(folder.volumeName): /\(folder.path)")
                            .tag(SidebarSelection.folder(folder.id))
                            .listRowSeparator(.hidden)
                    }
                    if model.folders.isEmpty {
                        EmptySectionHint(L10n.text("Importierte Ordner stehen hier.", en: "Imported folders appear here."))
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
        }
        .background(Color(white: 0.13))
    }
}

/// The bar below the grid: what is selected, and how large the thumbnails are.
struct LibraryFooter: View {
    @Environment(AppModel.self) private var model
    @Binding var gridSize: Double
    /// How wide the grid is, which decides how large its tiles can get.
    let gridWidth: CGFloat

    private var position: Binding<Double> {
        Binding { GridTiles.position(of: gridSize, in: gridWidth) } set: {
            gridSize = GridTiles.preferred(at: $0, in: gridWidth)
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            FilmstripToggle(inGrid: true)
            Divider().frame(height: 15)
            if model.selectedIDs.isEmpty {
                Text(L10n.text("Nichts ausgewählt", en: "Nothing selected")).foregroundStyle(.secondary)
            } else {
                Text(L10n.text("\(Texts.number(model.selectedIDs.count)) ausgewählt",
                               en: "\(Texts.number(model.selectedIDs.count)) selected"))
                    .fixedSize()
                if model.selectedIDs.count == 1, let photo = model.focusedPhoto {
                    Text(photo.fileName).foregroundStyle(.secondary).truncationMode(.middle).help(photo.fileName)
                }
                RotationButtons()
            }
            Spacer(minLength: 0)
            Image(systemName: "square.grid.3x3").foregroundStyle(.secondary).accessibilityHidden(true)
            Slider(value: position, in: 0...1) {
                Text(L10n.text("Miniaturgröße", en: "Thumbnail size"))
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 110)
            .help(L10n.text("Miniaturgröße", en: "Thumbnail size"))
            Image(systemName: "square.grid.2x2").foregroundStyle(.secondary).accessibilityHidden(true)
        }
        .lineLimit(1)
        .font(.callout)
        .frame(height: 34)
        .padding(.horizontal, 12)
    }
}

extension View {
    /// The count at the end of a sidebar row, none for 0. `badge(_: Int)` would group
    /// the digits as in the Mac's region.
    func countBadge(_ count: Int) -> some View {
        badge(count == 0 ? nil : Text(Texts.number(count)))
    }
}

// The rows of all sections share one list, and the catalog numbers each table from 1.
// With the bare id, a collection takes the place of the folder with the same number.
extension FolderSummary { var sidebarRow: SidebarSelection { .folder(id) } }
extension CollectionSummary { var sidebarRow: SidebarSelection { .collection(id) } }
extension CollectionGroupSummary { var sidebarRow: SidebarSelection { .collectionGroup(id) } }
extension PersonSummary { var sidebarRow: SidebarSelection { .person(id) } }
