import FolioCatalog
import FolioCore
import SwiftUI

/// The sidebar's list of collections, with a menu to create one.
struct CollectionsSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            ForEach(model.collections) { collection in
                Label(collection.name, systemImage: Self.symbol(for: collection.kind))
                    .badge(collection.photoCount)
                    .help(help(for: collection))
                    .tag(SidebarSelection.collection(collection.id))
                    .contextMenu {
                        if collection.kind == .manual {
                            Button(L10n.text("Auswahl hinzufügen", en: "Add Selection")) {
                                model.addTargets(toCollection: collection.id)
                            }
                            .disabled(!model.canRate)
                            Divider()
                        }
                        Button(L10n.text("Umbenennen …", en: "Rename …")) {
                            model.promptToRename(collection)
                        }
                        Button(L10n.text("Löschen …", en: "Delete …")) {
                            model.collectionPendingDeletion = collection
                        }
                    }
            }
        } header: {
            HStack {
                Text(L10n.text("Sammlungen", en: "Collections"))
                Spacer()
                Menu {
                    Button(L10n.text("Neue Sammlung …", en: "New Collection …")) {
                        model.promptForNewCollection()
                    }
                    Button(
                        L10n.text("Neue Smart-Sammlung aus Filter …", en: "New Smart Collection from Filter …")
                    ) {
                        model.promptForNewSmartCollection()
                    }
                    .disabled(!model.canCreateSmartCollection)
                } label: {
                    Image(systemName: "plus")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(L10n.text("Sammlung anlegen", en: "Create a collection"))
                .accessibilityLabel(L10n.text("Sammlung anlegen", en: "Create a collection"))
            }
        }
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

extension View {
    /// The alert that asks for a collection's name and the one that confirms deleting.
    func collectionAlerts() -> some View {
        modifier(CollectionAlerts())
    }
}

private struct CollectionAlerts: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        @Bindable var model = model

        content
            .alert(
                title(for: model.collectionPrompt),
                isPresented: Binding(
                    get: { model.collectionPrompt != nil },
                    set: { if !$0 { model.collectionPrompt = nil } }
                ),
                presenting: model.collectionPrompt
            ) { prompt in
                TextField(L10n.text("Name", en: "Name"), text: $model.collectionNameDraft)
                Button(confirmTitle(for: prompt)) { model.confirm(prompt) }
                    .keyboardShortcut(.defaultAction)
                Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
            } message: { prompt in
                Text(message(for: prompt))
            }
            .background {
                // A second alert needs a view of its own to hang on.
                Color.clear
                    .alert(
                        L10n.text(
                            "Sammlung „\(model.collectionPendingDeletion?.name ?? "")“ löschen?",
                            en: "Delete the collection “\(model.collectionPendingDeletion?.name ?? "")”?"
                        ),
                        isPresented: Binding(
                            get: { model.collectionPendingDeletion != nil },
                            set: { if !$0 { model.collectionPendingDeletion = nil } }
                        ),
                        presenting: model.collectionPendingDeletion
                    ) { collection in
                        Button(L10n.text("Löschen", en: "Delete"), role: .destructive) {
                            model.deleteCollection(collection.id)
                        }
                        Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
                    } message: { _ in
                        Text(
                            L10n.text(
                                "Die Fotos bleiben im Katalog und in ihren Ordnern.",
                                en: "The photos stay in the catalog and in their folders."
                            )
                        )
                    }
            }
    }

    private func title(for prompt: CollectionPrompt?) -> String {
        switch prompt {
        case .newManual: L10n.text("Neue Sammlung", en: "New Collection")
        case .newSmart: L10n.text("Neue Smart-Sammlung", en: "New Smart Collection")
        case .rename: L10n.text("Sammlung umbenennen", en: "Rename Collection")
        case nil: ""
        }
    }

    private func confirmTitle(for prompt: CollectionPrompt) -> String {
        switch prompt {
        case .newManual, .newSmart: L10n.text("Anlegen", en: "Create")
        case .rename: L10n.text("Umbenennen", en: "Rename")
        }
    }

    private func message(for prompt: CollectionPrompt) -> String {
        switch prompt {
        case .newManual:
            let count = model.commandTargetCount
            return count == 0
                ? L10n.text(
                    "Die Sammlung ist zunächst leer.", en: "The collection starts out empty.")
                : L10n.text(
                    "\(Texts.photoCount(count)) aus der Auswahl kommen in die Sammlung.",
                    en: "\(Texts.photoCount(count)) from the selection will be added."
                )
        case .newSmart:
            return L10n.text(
                "Zeigt immer, was zu dieser Regel passt: \(model.ruleSummary(model.filter))",
                en: "Always shows what matches this rule: \(model.ruleSummary(model.filter))"
            )
        case .rename:
            return ""
        }
    }
}
