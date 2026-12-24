import FolioCatalog
import FolioCore
import SwiftUI

/// The sidebar's list of collections, with a menu to create one.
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
            ForEach(model.collections, id: \.sidebarRow) { collection in
                Label(collection.name, systemImage: Self.symbol(for: collection.kind))
                    .countBadge(collection.photoCount)
                    .help(help(for: collection))
                    .tag(SidebarSelection.collection(collection.id))
                    .listRowSeparator(.hidden)
                    .contextMenu {
                        if collection.kind == .manual {
                            Button(L10n.text("Auswahl hinzufügen", en: "Add Selection")) {
                                model.addTargets(toCollection: collection.id)
                            }
                            .disabled(!model.canRate)
                            Divider()
                        } else {
                            Button(L10n.text("Bearbeiten …", en: "Edit …")) { model.editRule(of: collection) }
                                .disabled(collection.rule == nil)
                        }
                        Button(L10n.text("Umbenennen …", en: "Rename …")) {
                            model.promptToRename(collection)
                        }
                        Button(L10n.text("Löschen …", en: "Delete …")) {
                            model.collectionPendingDeletion = collection
                        }
                    }
            }
            if model.collections.isEmpty {
                EmptySectionHint(L10n.text("Mit + eine Sammlung anlegen.", en: "Create a collection with +."))
            }
        }
    }

    private var addCollection: some View {
        Menu {
            Button(L10n.text("Neue Sammlung …", en: "New Collection …")) {
                model.promptForNewCollection()
            }
            Button(L10n.text("Neue Smart-Sammlung …", en: "New Smart Collection …")) {
                model.editNewSmartCollection()
            }
        } label: {
            Image(systemName: "plus")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L10n.text("Sammlung anlegen", en: "Create a collection"))
        .accessibilityLabel(L10n.text("Sammlung anlegen", en: "Create a collection"))
    }

    static func symbol(for kind: CollectionKind) -> String {
        switch kind {
        case .manual: "rectangle.stack"
        case .smart: "line.3.horizontal.decrease.circle"
        }
    }

    private func help(for collection: CollectionSummary) -> String {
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
