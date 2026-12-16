import FolioCatalog
import FolioCore
import SwiftUI

extension View {
    /// The alert that asks for the name of a collection or keyword, and the ones that
    /// confirm deleting.
    func nameAlerts() -> some View {
        modifier(NameAlerts())
    }
}

private struct NameAlerts: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        @Bindable var model = model

        content
            .alert(
                title(for: model.namePrompt),
                isPresented: Binding(
                    get: { model.namePrompt != nil },
                    set: { if !$0 { model.namePrompt = nil } }
                ),
                presenting: model.namePrompt
            ) { prompt in
                TextField(L10n.text("Name", en: "Name"), text: $model.nameDraft)
                Button(confirmTitle(for: prompt)) { model.confirm(prompt) }
                    .keyboardShortcut(.defaultAction)
                Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
            } message: { prompt in
                Text(message(for: prompt))
            }
            // Each further alert needs a view of its own to hang on.
            .background {
                Color.clear
                    .alert(
                        L10n.text(
                            "Person „\(model.personPendingDeletion?.name ?? "")“ löschen?",
                            en: "Delete the person “\(model.personPendingDeletion?.name ?? "")”?"
                        ),
                        isPresented: Binding(
                            get: { model.personPendingDeletion != nil },
                            set: { if !$0 { model.personPendingDeletion = nil } }
                        ),
                        presenting: model.personPendingDeletion
                    ) { person in
                        Button(L10n.text("Löschen", en: "Delete"), role: .destructive) {
                            model.deletePerson(person.id)
                        }
                        Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
                    } message: { _ in
                        Text(
                            L10n.text(
                                "Die Gesichter verlieren den Namen. Die Fotos selbst bleiben.",
                                en: "The faces lose the name. The photos themselves stay."))
                    }
            }
            .background {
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
            .background {
                Color.clear
                    .alert(
                        L10n.text(
                            "Stichwort „\(model.keywordPendingDeletion?.name ?? "")“ löschen?",
                            en: "Delete the keyword “\(model.keywordPendingDeletion?.name ?? "")”?"
                        ),
                        isPresented: Binding(
                            get: { model.keywordPendingDeletion != nil },
                            set: { if !$0 { model.keywordPendingDeletion = nil } }
                        ),
                        presenting: model.keywordPendingDeletion
                    ) { keyword in
                        Button(L10n.text("Löschen", en: "Delete"), role: .destructive) {
                            model.deleteKeyword(keyword.id)
                        }
                        Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
                    } message: { keyword in
                        Text(
                            (keyword.photoCount == 0
                                ? L10n.text("Kein Foto trägt es.", en: "No photo carries it.")
                                : L10n.text(
                                    "Es wird von \(Texts.photoCount(keyword.photoCount)) entfernt. Die Fotos selbst bleiben.",
                                    en: "It will be taken off \(Texts.photoCount(keyword.photoCount)). The photos themselves stay."
                                ))
                                + (model.keywordTree.children(of: keyword.id).isEmpty
                                    ? ""
                                    : " "
                                        + L10n.text(
                                            "Die Stichwörter darunter rücken eine Ebene höher.",
                                            en: "The keywords below it move up one level."))
                        )
                    }
            }
    }

    private func title(for prompt: NamePrompt?) -> String {
        switch prompt {
        case .newCollection: L10n.text("Neue Sammlung", en: "New Collection")
        case .newSmartCollection: L10n.text("Neue Smart-Sammlung", en: "New Smart Collection")
        case .renameCollection: L10n.text("Sammlung umbenennen", en: "Rename Collection")
        case .renameKeyword: L10n.text("Stichwort umbenennen", en: "Rename Keyword")
        case .newKeyword(let parent):
            parent == nil
                ? L10n.text("Neues Stichwort", en: "New Keyword")
                : L10n.text("Neues Unterstichwort", en: "New Sub-Keyword")
        case .renamePerson: L10n.text("Person umbenennen", en: "Rename Person")
        case .newPreset: L10n.text("Neue Vorgabe", en: "New Preset")
        case nil: ""
        }
    }

    private func confirmTitle(for prompt: NamePrompt) -> String {
        switch prompt {
        case .newCollection, .newSmartCollection, .newKeyword: L10n.text("Anlegen", en: "Create")
        case .newPreset: L10n.text("Sichern", en: "Save")
        case .renameCollection, .renameKeyword, .renamePerson: L10n.text("Umbenennen", en: "Rename")
        }
    }

    private func message(for prompt: NamePrompt) -> String {
        switch prompt {
        case .newCollection:
            let count = model.commandTargetCount
            return count == 0
                ? L10n.text(
                    "Die Sammlung ist zunächst leer.", en: "The collection starts out empty.")
                : L10n.text(
                    "\(Texts.photoCount(count)) aus der Auswahl kommen in die Sammlung.",
                    en: "\(Texts.photoCount(count)) from the selection will be added."
                )
        case .newSmartCollection:
            return L10n.text(
                "Zeigt immer, was zu dieser Regel passt: \(model.ruleSummary(model.filter))",
                en: "Always shows what matches this rule: \(model.ruleSummary(model.filter))"
            )
        case .renameCollection:
            return ""
        case .renameKeyword:
            return L10n.text(
                "Gilt für alle Fotos mit diesem Stichwort. Gibt es den neuen Namen schon, werden beide Stichwörter zusammengelegt.",
                en: "Applies to every photo with this keyword. If the new name exists already, the two keywords become one."
            )
        case .renamePerson:
            return L10n.text(
                "Gibt es den Namen schon, werden beide Personen zusammengelegt.",
                en: "If the name exists already, the two people become one.")
        case .newKeyword(let parent):
            let place =
                parent.map { id in
                    L10n.text(
                        "Es kommt unter „\(model.keywordTree.pathText(of: id))“.",
                        en: "It goes under “\(model.keywordTree.pathText(of: id))”.")
                } ?? L10n.text("Es kommt auf die oberste Ebene.", en: "It goes to the top level.")
            return place + " "
                + L10n.text(
                    "Gibt es den Namen schon, wird dieses Stichwort dorthin verschoben.",
                    en: "If the name exists already, that keyword is moved there.")
        case .newPreset:
            return L10n.text(
                "Sichert die Entwicklungseinstellungen dieses Fotos ohne den Ausschnitt. Eine Vorgabe gleichen Namens wird ersetzt.",
                en: "Saves this photo's develop settings without the crop. A preset of the same name is replaced."
            )
        }
    }
}
