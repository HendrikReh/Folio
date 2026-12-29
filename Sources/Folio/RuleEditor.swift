import FolioCatalog
import FolioCore
import SwiftUI

/// The sheet for the rule of a smart collection: its name, how the conditions are joined,
/// one row for each, and how many photos they find.
struct RuleEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var draft: RuleDraft
    @State private var facets = FilterFacets()
    @State private var photoCount: Int?
    @FocusState private var nameIsFocused: Bool

    private static let rowHeight: CGFloat = 34

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(
                draft.collectionId == nil
                    ? L10n.text("Neue Smart-Sammlung", en: "New Smart Collection")
                    : L10n.text("Smart-Sammlung bearbeiten", en: "Edit Smart Collection")
            )
            .font(.headline)
            if let group = draft.groupId {
                Text(Texts.goesInto(group: model.collectionGroups.pathText(of: group)))
                    .font(.callout).foregroundStyle(.secondary)
            }

            HStack {
                Text(L10n.text("Name", en: "Name")).foregroundStyle(.secondary)
                TextField(L10n.text("Name", en: "Name"), text: $draft.name)
                    .textFieldStyle(.roundedBorder)
                    .focused($nameIsFocused)
            }
            Picker(L10n.text("Passende Fotos erfüllen", en: "Matching photos meet"), selection: $draft.match) {
                Text(L10n.text("alle Bedingungen", en: "all conditions")).tag(RuleMatch.all)
                Text(L10n.text("mindestens eine Bedingung", en: "at least one condition")).tag(RuleMatch.any)
                Text(L10n.text("keine der Bedingungen", en: "none of the conditions")).tag(RuleMatch.noneOf)
            }
            .fixedSize()

            ScrollView {
                VStack(spacing: 0) {
                    ForEach($draft.rows) { $row in
                        HStack(spacing: 8) {
                            RuleRow(row: $row, facets: facets)
                            Spacer(minLength: 0)
                            // Only for these two: the style would take the menus' frames as well.
                            Group {
                                Button { draft.removeRow(row.id) } label: { Image(systemName: "minus.circle") }
                                    .disabled(draft.rows.count == 1)
                                    .help(L10n.text("Bedingung entfernen", en: "Remove the condition"))
                                    .accessibilityLabel(L10n.text("Bedingung entfernen", en: "Remove the condition"))
                                Button { draft.addRow(after: row.id) } label: { Image(systemName: "plus.circle") }
                                    .help(L10n.text("Bedingung hinzufügen", en: "Add a condition"))
                                    .accessibilityLabel(L10n.text("Bedingung hinzufügen", en: "Add a condition"))
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: Self.rowHeight)
                        Divider()
                    }
                }
            }
            .frame(height: CGFloat(min(max(draft.rows.count, 3), 9)) * (Self.rowHeight + 1))
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))

            HStack {
                Text(status).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                Button(L10n.text("Abbrechen", en: "Cancel")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(
                    draft.collectionId == nil
                        ? L10n.text("Anlegen", en: "Create") : L10n.text("Sichern", en: "Save")
                ) {
                    model.save(draft)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!draft.canSave)
            }
        }
        .padding(20)
        .frame(width: 620)
        .onAppear { nameIsFocused = true }
        .task { if let all = await model.catalogFacets() { facets = all } }
        .task(id: draft.rule) {
            guard draft.isComplete else {
                photoCount = nil
                return
            }
            // A pause, so that typing does not search the catalog for every letter.
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            let count = await model.photoCount(matching: draft.rule)
            if !Task.isCancelled { photoCount = count }
        }
    }

    private var status: String {
        guard draft.isComplete else {
            return L10n.text("Eine Bedingung hat noch keinen Wert.", en: "A condition has no value yet.")
        }
        return photoCount.map { L10n.text("Zurzeit \(Texts.photoCount($0))", en: "\(Texts.photoCount($0)) right now") } ?? ""
    }
}

/// One condition: what it looks at, and the control for its value.
private struct RuleRow: View {
    @Environment(AppModel.self) private var model
    @Binding var row: RuleDraft.Row
    let facets: FilterFacets

    var body: some View {
        if let criterion = row.criterion {
            Picker(
                L10n.text("Bedingung", en: "Condition"),
                selection: Binding(get: { criterion }, set: { row.change(to: $0) })
            ) {
                ForEach(RuleCriterion.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .frame(width: 150)
            value(for: criterion)
        } else {
            // Set up in the map or another collection: it can go, but not change here.
            Text(model.ruleSummary(row.filter)).lineLimit(1).truncationMode(.middle)
                .help(model.ruleSummary(row.filter))
        }
    }

    @ViewBuilder private func value(for criterion: RuleCriterion) -> some View {
        switch criterion {
        case .rating: RatingValue(filter: $row.filter)
        case .flag:
            ChosenValue(
                title: criterion.title,
                options: [PhotoFlag.picked, .rejected, .unflagged].map { ($0, Texts.title(for: $0)) },
                selection: $row.filter.flag)
        case .color: ColorValue(labels: $row.filter.labels)
        case .keyword:
            ChosenValue(
                title: criterion.title,
                options: model.keywords.map { ($0.id, model.keywordTree.pathText(of: $0.id)) }
                    .sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending },
                selection: $row.filter.keywordId)
        case .person:
            ChosenValue(
                title: criterion.title, options: model.people.map { ($0.id, $0.name) },
                selection: $row.filter.personId)
        case .faces:
            ChosenValue(
                title: criterion.title, options: [true, false].map { ($0, Texts.title(forFaces: $0)) },
                selection: $row.filter.hasFaces)
        case .captureDate: CaptureDateValue(range: $row.filter.captureRange)
        case .camera:
            ChosenValue(
                title: criterion.title, options: facets.cameras.map { ($0.value, $0.value) },
                selection: $row.filter.cameraModel)
        case .lens:
            ChosenValue(
                title: criterion.title, options: facets.lenses.map { ($0.value, $0.value) },
                selection: $row.filter.lens)
        case .folder:
            ChosenValue(
                title: criterion.title, options: RuleDraft.folderTitles(model.folders),
                selection: $row.filter.folderId)
        case .collection:
            ChosenValue(
                title: criterion.title, options: model.collectionChoices.map { ($0.id, $0.title) },
                selection: $row.filter.collectionId)
        case .text:
            TextField(
                criterion.title, text: $row.filter.text,
                prompt: Text(L10n.text("Datei, Ordner, Titel …", en: "File, folder, title …")))
                .textFieldStyle(.roundedBorder)
        case .duplicates:
            Text(L10n.text("mehrfach im Katalog", en: "in the catalog more than once")).foregroundStyle(.secondary)
        case .damaged:
            Text(L10n.text("Schaden bekannt", en: "known to be damaged")).foregroundStyle(.secondary)
        }
    }
}

/// Picks one of several values. Until one is chosen the menu says so, and a value that is
/// no longer there, such as a deleted keyword, shows as a question mark.
private struct ChosenValue<Value: Hashable>: View {
    let title: String
    let options: [(value: Value, title: String)]
    @Binding var selection: Value?

    init(title: String, options: [(Value, String)], selection: Binding<Value?>) {
        self.title = title
        self.options = options.map { (value: $0.0, title: $0.1) }
        _selection = selection
    }

    var body: some View {
        Picker(title, selection: $selection) {
            if let selection {
                if !options.contains(where: { $0.value == selection }) {
                    Text((selection as? String) ?? "?").tag(Value?.some(selection))
                }
            } else {
                Text(
                    options.isEmpty
                        ? L10n.text("Nichts vorhanden", en: "None in the catalog")
                        : L10n.text("Auswählen …", en: "Choose …")
                ).tag(Value?.none)
            }
            ForEach(options, id: \.value) { Text($0.title).tag(Value?.some($0.value)) }
        }
        .labelsHidden()
        .disabled(options.isEmpty)
        .frame(maxWidth: 320, alignment: .leading)
    }
}

private struct RatingValue: View {
    @Binding var filter: PhotoFilter

    var body: some View {
        if let rule = RatingRule(filter) {
            let binding = Binding(get: { rule }, set: { filter = $0.filter })
            Picker(L10n.text("Vergleich", en: "Comparison"), selection: binding.comparison) {
                ForEach(RatingRule.Comparison.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .frame(width: 120)
            Picker(L10n.text("Sterne", en: "Stars"), selection: binding.stars) {
                ForEach(Array(rule.comparison.stars), id: \.self) { stars in
                    Text(stars == 0 ? L10n.text("ohne Sterne", en: "no stars") : RatingText.stars(stars)).tag(stars)
                }
            }
            .labelsHidden()
            .frame(width: 120)
        }
    }
}

/// The color labels as switches: a photo needs one of those that are on.
private struct ColorValue: View {
    @Binding var labels: Set<PhotoColor>

    var body: some View {
        HStack(spacing: 4) {
            ForEach(PhotoColor.allCases, id: \.self) { label in
                let isOn = labels.contains(label)
                Button { labels.formSymmetricDifference([label]) } label: {
                    ZStack {
                        if label == .unlabeled {
                            Image(systemName: "circle.slash").foregroundStyle(.secondary)
                        } else {
                            Circle().fill(Color(nsColor: label.swatch)).padding(5)
                        }
                        if isOn { Circle().strokeBorder(.primary, lineWidth: 1.5) }
                    }
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(label.title)
                .accessibilityLabel(label.title)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

private struct CaptureDateValue: View {
    @Binding var range: Range<Date>?

    var body: some View {
        if let range {
            let first = Binding(
                get: { range.lowerBound },
                set: { self.range = CaptureDays.range(from: $0, through: max($0, CaptureDays.lastDay(of: range))) })
            let last = Binding(
                get: { CaptureDays.lastDay(of: range) },
                set: { self.range = CaptureDays.range(from: min($0, range.lowerBound), through: $0) })
            HStack(spacing: 6) {
                DatePicker(L10n.text("Von", en: "From"), selection: first, displayedComponents: .date)
                DatePicker(L10n.text("bis", en: "to"), selection: last, displayedComponents: .date)
            }
            .fixedSize()
            .environment(\.locale, L10n.locale)
            .environment(\.calendar, TimelineBucket.calendar)
            .environment(\.timeZone, TimelineBucket.calendar.timeZone)
        }
    }
}
