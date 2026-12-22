import FolioCatalog
import FolioCore
import SwiftUI

/// The sidebar's tree of keywords. Selecting one shows every photo that carries it or
/// a keyword below it; the number counts those.
struct KeywordsSection: View {
    @Environment(AppModel.self) private var model
    /// A long list can be folded away. Stored, because the views are rebuilt when the
    /// language changes.
    @AppStorage("showsKeywordList") private var isExpanded = true

    var body: some View {
        PanelHeading(title: L10n.text("Stichwörter", en: "Keywords"), expanded: $isExpanded,
                     inset: PanelHeading.insetInList)
            .selectionDisabled()
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets())
            .contextMenu {
                Button(L10n.text("Neues Stichwort …", en: "New Keyword …")) {
                    model.promptForNewKeyword(under: nil)
                }
            }
        if isExpanded {
            OutlineGroup(KeywordNode.nodes(of: model.keywordTree, under: nil), children: \.children) { node in
                KeywordSidebarRow(keyword: node.summary)
                    .listRowSeparator(.hidden)
            }
            if model.keywords.isEmpty {
                EmptySectionHint(L10n.text("Fotos auswählen und K drücken.", en: "Select photos and press K."))
            }
        }
    }
}

/// A keyword with the keywords below it, nil for none: what `OutlineGroup` takes.
private struct KeywordNode: Identifiable, Hashable {
    let summary: KeywordSummary
    let children: [KeywordNode]?

    var id: Int64 { summary.id }

    static func nodes(of tree: KeywordTree, under parent: Int64?, depth: Int = 0) -> [KeywordNode] {
        tree.children(of: parent).map { summary in
            let below = depth < 64 ? nodes(of: tree, under: summary.id, depth: depth + 1) : []
            return KeywordNode(summary: summary, children: below.isEmpty ? nil : below)
        }
    }
}

private struct KeywordSidebarRow: View {
    @Environment(AppModel.self) private var model
    let keyword: KeywordSummary

    var body: some View {
        Label(keyword.name, systemImage: "tag")
            .badge(keyword.shownCount)
            .tag(SidebarSelection.keyword(keyword.id))
            .contextMenu {
                Button(L10n.text("Der Auswahl zuweisen", en: "Assign to Selection")) {
                    model.assignKeywordToTargets(keyword.id)
                }
                .disabled(!model.canRate)
                Divider()
                Button(L10n.text("Neues Unterstichwort …", en: "New Sub-Keyword …")) {
                    model.promptForNewKeyword(under: keyword.id)
                }
                moveMenu
                Divider()
                Button(L10n.text("Umbenennen …", en: "Rename …")) {
                    model.promptToRename(keyword)
                }
                Button(L10n.text("Löschen …", en: "Delete …")) {
                    model.keywordPendingDeletion = keyword
                }
            }
    }

    /// Every place the keyword can go: the top, or under any keyword that is not the
    /// keyword itself or below it.
    private var moveMenu: some View {
        let tree = model.keywordTree
        let excluded = tree.subtree(of: keyword.id)
        return Menu(L10n.text("Verschieben nach", en: "Move To")) {
            Button(L10n.text("Oberste Ebene", en: "Top Level")) {
                model.moveKeyword(keyword.id, under: nil)
            }
            .disabled(keyword.parentId == nil)
            Divider()
            ForEach(tree.flattened().filter { !excluded.contains($0.summary.id) }, id: \.summary.id) { entry in
                Button(String(repeating: "    ", count: entry.depth) + entry.summary.name) {
                    model.moveKeyword(keyword.id, under: entry.summary.id)
                }
                .disabled(entry.summary.id == keyword.parentId)
            }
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
                L10n.text(
                    "Hinzufügen, durch Komma getrennt; „Orte > Island“ für eine Ebene darunter",
                    en: "Add, separated by commas; “Places > Iceland” for a level below"),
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
                .disabled(Keyword.splitPaths(model.keywordDraft).isEmpty)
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
            Text(model.keywordTree.pathText(of: keyword.id))
                .lineLimit(1)
                .truncationMode(.head)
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
