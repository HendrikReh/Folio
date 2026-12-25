import FolioCatalog
import FolioCore
import SwiftUI

/// The sidebar's list of collections in their groups, with a menu to create one.
struct CollectionsSection: View {
    @Environment(AppModel.self) private var model

    @AppStorage("showsCollectionsList") private var isExpanded = true

    var body: some View {
        HStack(spacing: 0) {
            PanelHeading(title: L10n.text("Sammlungen", en: "Collections"), expanded: $isExpanded,
                         inset: PanelHeading.insetInList)
            addCollection.padding(.trailing, 10)
        }
        .sectionHeadingRow()
        if isExpanded {
            CollectionRows(group: nil)
            if model.collections.isEmpty && model.collectionGroups.summaries.isEmpty {
                EmptySectionHint(L10n.text("Mit + eine Sammlung anlegen.", en: "Create a collection with +."))
            }
        }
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
    let group: CollectionGroupSummary

    var body: some View {
        Label(group.name, systemImage: CollectionsSection.groupSymbol)
            .countBadge(group.photoCount)
            .help(L10n.text("Sammlungsgruppe: alle Fotos der Sammlungen darin",
                            en: "Collection group: every photo of the collections in it"))
            .tag(group.sidebarRow)
            .contextMenu {
                NewCollectionButtons(group: group.id)
                Divider()
                MoveToGroupMenu(place: group.parentId, excluded: model.collectionGroups.subtree(of: group.id)) {
                    model.moveCollectionGroup(group.id, under: $0)
                }
                Button(L10n.text("Umbenennen …", en: "Rename …")) { model.promptToRename(group) }
                Button(L10n.text("Löschen …", en: "Delete …")) { model.collectionGroupPendingDeletion = group }
            }
    }
}

private struct CollectionRow: View {
    @Environment(AppModel.self) private var model
    let collection: CollectionSummary

    var body: some View {
        Label(collection.name, systemImage: CollectionsSection.symbol(for: collection.kind))
            .countBadge(collection.photoCount)
            .help(help)
            .tag(collection.sidebarRow)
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
                MoveToGroupMenu(place: collection.groupId) { model.moveCollection(collection.id, toGroup: $0) }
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
                    "Eine Gruppe zeigt die Fotos aller Sammlungen darin. Mit einem Rechtsklick auf eine Sammlung verschiebst du sie hierher.",
                    en: "A group shows the photos of every collection in it. Right-click a collection to move it here."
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
