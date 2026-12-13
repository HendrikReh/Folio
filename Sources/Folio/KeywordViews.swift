import FolioCatalog
import FolioCore
import SwiftUI

/// The sidebar's list of keywords. Selecting one shows every photo that carries it.
struct KeywordsSection: View {
    @Environment(AppModel.self) private var model
    /// A long list can be folded away. Stored, because the views are rebuilt when the
    /// language changes.
    @AppStorage("showsKeywordList") private var isExpanded = true

    var body: some View {
        Section(isExpanded: $isExpanded) {
            ForEach(model.keywords) { keyword in
                Label(keyword.name, systemImage: "tag")
                    .badge(keyword.photoCount)
                    .tag(SidebarSelection.keyword(keyword.id))
                    .contextMenu {
                        Button(L10n.text("Der Auswahl zuweisen", en: "Assign to Selection")) {
                            model.assignKeywordToTargets(keyword.id)
                        }
                        .disabled(!model.canRate)
                        Divider()
                        Button(L10n.text("Umbenennen …", en: "Rename …")) {
                            model.promptToRename(keyword)
                        }
                        Button(L10n.text("Löschen …", en: "Delete …")) {
                            model.keywordPendingDeletion = keyword
                        }
                    }
            }
        } header: {
            Text(L10n.text("Stichwörter", en: "Keywords"))
        }
    }
}

/// The sheet that shows and changes the keywords of the selected photos.
struct KeywordEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @FocusState private var fieldIsFocused: Bool

    var body: some View {
        @Bindable var model = model
        let targetCount = model.keywordEditorTargets.count

        VStack(alignment: .leading, spacing: 12) {
            Text(
                L10n.text(
                    "Stichwörter für \(Texts.photoCount(targetCount))",
                    en: "Keywords for \(Texts.photoCount(targetCount))"
                )
            )
            .font(.headline)

            if model.targetKeywords.isEmpty {
                Text(L10n.text("Noch keine Stichwörter.", en: "No keywords yet."))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 60)
            } else {
                List(model.targetKeywords) { keyword in
                    KeywordRow(keyword: keyword, targetCount: targetCount)
                }
                .listStyle(.bordered)
                .frame(minHeight: 120, maxHeight: 220)
            }

            TextField(
                L10n.text("Hinzufügen, mehrere durch Komma getrennt", en: "Add, several separated by commas"),
                text: $model.keywordDraft
            )
            .textFieldStyle(.roundedBorder)
            .focused($fieldIsFocused)
            // Return adds what is typed and leaves the sheet open for more. Escape closes it.
            .onSubmit {
                model.addDraftKeywords()
                fieldIsFocused = true
            }

            let suggestions = model.keywordSuggestions
            if !suggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(suggestions) { keyword in
                            Button(keyword.name) {
                                model.addKeywordToTargets(keyword.id, replacingTypedToken: true)
                                fieldIsFocused = true
                            }
                            .help(L10n.text("Stichwort zuweisen", en: "Assign this keyword"))
                        }
                    }
                }
                .controlSize(.small)
            }

            HStack {
                Spacer()
                Button(L10n.text("Hinzufügen", en: "Add")) {
                    model.addDraftKeywords()
                    fieldIsFocused = true
                }
                .disabled(Keyword.split(model.keywordDraft).isEmpty)
                Button(L10n.text("Fertig", en: "Done")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .frame(width: 380)
        .onAppear { fieldIsFocused = true }
    }
}

/// One keyword in the sheet. If only some of the photos carry it, the row says how many
/// and offers to give it to the rest.
private struct KeywordRow: View {
    @Environment(AppModel.self) private var model
    let keyword: KeywordSummary
    let targetCount: Int

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "tag")
                .foregroundStyle(.secondary)
            Text(keyword.name)
                .lineLimit(1)
            if keyword.photoCount < targetCount {
                Text(
                    L10n.text(
                        "\(keyword.photoCount) von \(targetCount)",
                        en: "\(keyword.photoCount) of \(targetCount)"
                    )
                )
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
            Spacer()
            if keyword.photoCount < targetCount {
                Button {
                    model.addKeywordToTargets(keyword.id)
                } label: {
                    Image(systemName: "plus.circle")
                }
                .help(L10n.text("Allen ausgewählten Fotos zuweisen", en: "Assign to all selected photos"))
                .accessibilityLabel(
                    L10n.text("„\(keyword.name)“ allen zuweisen", en: "Assign “\(keyword.name)” to all"))
            }
            Button {
                model.removeKeywordFromTargets(keyword.id)
            } label: {
                Image(systemName: "minus.circle")
            }
            .help(L10n.text("Von den ausgewählten Fotos entfernen", en: "Remove from the selected photos"))
            .accessibilityLabel(L10n.text("„\(keyword.name)“ entfernen", en: "Remove “\(keyword.name)”"))
        }
        .buttonStyle(.borderless)
    }
}
