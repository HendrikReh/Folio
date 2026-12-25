import FolioCatalog
import FolioCore
import SwiftUI
import UniformTypeIdentifiers

/// The sidebar's list of collections in their groups, with a menu to create one.
struct CollectionsSection: View {
    @Environment(AppModel.self) private var model

    @AppStorage("showsCollectionsList") private var isExpanded = true
    @State private var drag = CollectionDrag()

    var body: some View {
        Group {
            HStack(spacing: 0) {
                PanelHeading(title: L10n.text("Sammlungen", en: "Collections"), expanded: $isExpanded,
                             inset: PanelHeading.insetInList)
                addCollection.padding(.trailing, 10)
            }
            .sectionHeadingRow()
            .collectionDrop(at: nil, in: nil)
            if isExpanded {
                CollectionRows(group: nil)
                if model.collections.isEmpty && model.collectionGroups.summaries.isEmpty {
                    EmptySectionHint(L10n.text("Mit + eine Sammlung anlegen.", en: "Create a collection with +."))
                }
            }
        }
        .environment(drag)
    }

    private var addCollection: some View {
        Menu {
            NewCollectionButtons(group: nil)
        } label: {
            Image(systemName: "plus")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L10n.text("Sammlung anlegen", en: "Create a collection"))
        .accessibilityLabel(L10n.text("Sammlung anlegen", en: "Create a collection"))
    }

    static let groupSymbol = "archivebox"

    static func symbol(for kind: CollectionKind) -> String {
        switch kind {
        case .manual: "rectangle.stack"
        case .smart: "line.3.horizontal.decrease.circle"
        }
    }
}

/// Dragging a collection or a group to another place in the list.
@MainActor @Observable
final class CollectionDrag {
    /// Marks the drag as one of Folio's own. No other program sees it.
    static let type = UTType(exportedAs: "com.hendrikreh.folio.collection")

    /// What was picked up last. A drag of `type` is always the one that set it.
    @ObservationIgnored var item: SidebarSelection?
    /// The row the pointer is over if it takes the item, and the group it would go into.
    var target: Target?

    struct Target: Equatable {
        /// Nil for the heading.
        let row: SidebarSelection?
        /// Nil for the top.
        let group: Int64?
    }

    func provider(for item: SidebarSelection) -> NSItemProvider {
        self.item = item
        let provider = NSItemProvider()
        provider.registerDataRepresentation(
            forTypeIdentifier: Self.type.identifier, visibility: .ownProcess
        ) { completion in
            completion(Data(), nil)
            return nil
        }
        return provider
    }
}

/// A row that takes a collection or a group: a group puts it inside, a collection next to
/// itself, the heading at the top.
private struct CollectionDrop: ViewModifier, DropDelegate {
    @Environment(AppModel.self) private var model
    @Environment(CollectionDrag.self) private var drag
    let row: SidebarSelection?
    let group: Int64?

    /// The heading fills its row. The list centers the content of the others, and without
    /// an outset the drop would miss between two rows.
    private var outset: CGFloat { row == nil ? 0 : 6 }

    private var target: CollectionDrag.Target { CollectionDrag.Target(row: row, group: group) }

    /// The row of the place itself is marked, also while the pointer is over a collection
    /// in it.
    private var isMarked: Bool {
        guard let target = drag.target, target.group == group else { return false }
        return row == group.map(SidebarSelection.collectionGroup)
    }

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, outset)
            .contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .padding(EdgeInsets(top: 1, leading: -4, bottom: 1, trailing: -4))
                    .opacity(isMarked ? 1 : 0)
            }
            .onDrop(of: [CollectionDrag.type], delegate: self)
            .padding(.vertical, -outset)
    }

    func validateDrop(info: DropInfo) -> Bool {
        guard let item = drag.item, info.hasItemsConforming(to: [CollectionDrag.type]) else { return false }
        return model.canMove(item, toGroup: group)
    }

    func dropEntered(info: DropInfo) { drag.target = target }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func dropExited(info: DropInfo) {
        // The next row may have been entered already.
        if drag.target == target { drag.target = nil }
    }

    func performDrop(info: DropInfo) -> Bool {
        drag.target = nil
        guard let item = drag.item, model.canMove(item, toGroup: group) else { return false }
        model.move(item, toGroup: group)
        return true
    }
}

extension View {
    fileprivate func collectionDrop(at row: SidebarSelection?, in group: Int64?) -> some View {
        modifier(CollectionDrop(row: row, group: group))
    }
}

/// Creates something in a group, or outside of any with nil.
private struct NewCollectionButtons: View {
    @Environment(AppModel.self) private var model
    let group: Int64?

    var body: some View {
        Button(L10n.text("Neue Sammlung …", en: "New Collection …")) {
            model.promptForNewCollection(in: group)
        }
        Button(L10n.text("Neue Smart-Sammlung …", en: "New Smart Collection …")) {
            model.editNewSmartCollection(in: group)
        }
        Button(L10n.text("Neue Sammlungsgruppe …", en: "New Collection Group …")) {
            model.promptForNewCollectionGroup(in: group)
        }
    }
}

/// What is right inside a group, or outside of any with nil: the groups first, then the
/// collections.
private struct CollectionRows: View {
    @Environment(AppModel.self) private var model
    /// The groups folded away in each catalog, by its path: groups start out open.
    @StoredDictionary("collapsedCollectionGroups") private var collapsed: [String: Set<Int64>]
    let group: Int64?

    var body: some View {
        ForEach(model.collectionGroups.children(of: group), id: \.sidebarRow) { group in
            DisclosureGroup(isExpanded: isExpanded(group.id)) {
                CollectionRows(group: group.id)
            } label: {
                CollectionGroupRow(group: group)
            }
            .listRowSeparator(.hidden)
        }
        ForEach(model.collections(in: group), id: \.sidebarRow) { collection in
            CollectionRow(collection: collection)
                .listRowSeparator(.hidden)
        }
    }

    private func isExpanded(_ id: Int64) -> Binding<Bool> {
        let catalog = model.catalog?.url.path ?? ""
        return Binding(
            get: { !(collapsed[catalog]?.contains(id) ?? false) },
            set: { open in
                if open { collapsed[catalog]?.remove(id) } else { collapsed[catalog, default: []].insert(id) }
            })
    }
}

private struct CollectionGroupRow: View {
    @Environment(AppModel.self) private var model
    @Environment(CollectionDrag.self) private var drag
    let group: CollectionGroupSummary

    var body: some View {
        Label(group.name, systemImage: CollectionsSection.groupSymbol)
            .collectionDrop(at: group.sidebarRow, in: group.id)
            .countBadge(group.photoCount)
            .help(L10n.text("Sammlungsgruppe: alle Fotos der Sammlungen darin",
                            en: "Collection group: every photo of the collections in it"))
            .tag(group.sidebarRow)
            .itemProvider { drag.provider(for: group.sidebarRow) }
            .contextMenu {
                NewCollectionButtons(group: group.id)
                Divider()
                MoveToGroupMenu(place: group.parentId, excluded: model.collectionGroups.subtree(of: group.id)) {
                    model.move(group.sidebarRow, toGroup: $0)
                }
                Button(L10n.text("Umbenennen …", en: "Rename …")) { model.promptToRename(group) }
                Button(L10n.text("Löschen …", en: "Delete …")) { model.collectionGroupPendingDeletion = group }
            }
    }
}

private struct CollectionRow: View {
    @Environment(AppModel.self) private var model
    @Environment(CollectionDrag.self) private var drag
    let collection: CollectionSummary

    var body: some View {
        Label(collection.name, systemImage: CollectionsSection.symbol(for: collection.kind))
            .collectionDrop(at: collection.sidebarRow, in: collection.groupId)
            .countBadge(collection.photoCount)
            .help(help)
            .tag(collection.sidebarRow)
            .itemProvider { drag.provider(for: collection.sidebarRow) }
            .contextMenu {
                if collection.kind == .manual {
                    Button(L10n.text("Auswahl hinzufügen", en: "Add Selection")) {
                        model.addTargets(toCollection: collection.id)
                    }
                    .disabled(!model.canRate)
                } else {
                    Button(L10n.text("Bearbeiten …", en: "Edit …")) { model.editRule(of: collection) }
                        .disabled(collection.rule == nil)
                }
                Divider()
                MoveToGroupMenu(place: collection.groupId) { model.move(collection.sidebarRow, toGroup: $0) }
                Button(L10n.text("Umbenennen …", en: "Rename …")) { model.promptToRename(collection) }
                Button(L10n.text("Löschen …", en: "Delete …")) { model.collectionPendingDeletion = collection }
            }
    }

    private var help: String {
        switch (collection.kind, collection.rule) {
        case (.manual, _):
            L10n.text("Sammlung", en: "Collection")
        case (.smart, let rule?):
            L10n.text("Smart-Sammlung: \(model.ruleSummary(rule))", en: "Smart collection: \(model.ruleSummary(rule))")
        case (.smart, nil):
            L10n.text(
                "Smart-Sammlung mit einer Regel, die diese Version nicht lesen kann",
                en: "Smart collection with a rule this version cannot read"
            )
        }
    }
}

/// Every group something can go into, and the top.
private struct MoveToGroupMenu: View {
    @Environment(AppModel.self) private var model
    /// The group it is in now.
    let place: Int64?
    /// A group cannot go into itself or into one inside it.
    var excluded: Set<Int64> = []
    let move: (Int64?) -> Void

    var body: some View {
        let groups = model.collectionGroups.flattened().filter { !excluded.contains($0.summary.id) }
        Menu(L10n.text("Verschieben nach", en: "Move To")) {
            Button(L10n.text("Oberste Ebene", en: "Top Level")) { move(nil) }
                .disabled(place == nil)
            Divider()
            ForEach(groups, id: \.summary.id) { entry in
                Button(String(repeating: "    ", count: entry.depth) + entry.summary.name) { move(entry.summary.id) }
                    .disabled(entry.summary.id == place)
            }
        }
        .disabled(place == nil && groups.isEmpty)
    }
}

/// What the grid shows instead of photos when no collection of the selected group has any.
struct EmptyCollectionGroupView: View {
    var body: some View {
        ContentUnavailableView(
            L10n.text("Keine Fotos in dieser Gruppe", en: "No Photos in This Group"),
            systemImage: CollectionsSection.groupSymbol,
            description: Text(
                L10n.text(
                    "Eine Gruppe zeigt die Fotos aller Sammlungen darin. Ziehe eine Sammlung in der Seitenleiste auf die Gruppe.",
                    en: "A group shows the photos of every collection in it. Drag a collection onto the group in the sidebar."
                )
            )
        )
    }
}

/// What the grid shows instead of photos when the selected collection has none.
struct EmptyCollectionView: View {
    let collection: CollectionSummary

    var body: some View {
        switch collection.kind {
        case .manual:
            ContentUnavailableView(
                L10n.text("Sammlung ist leer", en: "Collection Is Empty"),
                systemImage: CollectionsSection.symbol(for: .manual),
                description: Text(
                    L10n.text(
                        "Wähle an anderer Stelle Fotos aus und nimm Foto › Zur Sammlung hinzufügen.",
                        en: "Select photos elsewhere and choose Photo › Add to Collection."
                    )
                )
            )
        case .smart:
            ContentUnavailableView(
                L10n.text("Keine Treffer", en: "No Matches"),
                systemImage: CollectionsSection.symbol(for: .smart),
                description: Text(
                    L10n.text(
                        "Zurzeit passt kein Foto zur Regel dieser Smart-Sammlung.",
                        en: "No photo matches this smart collection's rule right now."
                    )
                )
            )
        }
    }
}
