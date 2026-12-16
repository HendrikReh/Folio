import FolioCatalog
import FolioCore
import SwiftUI

/// The sheet for title and description (T). It works on the photos that were the
/// command targets when it opened. With several photos a field that differs among them
/// starts empty and is written only if the user changes it, so each photo keeps its own.
struct CaptionEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let summary: CaptionSummary
    @State private var title: String
    @State private var caption: String
    @State private var titleChanged = false
    @State private var captionChanged = false
    @FocusState private var titleIsFocused: Bool

    init(summary: CaptionSummary) {
        self.summary = summary
        _title = State(initialValue: summary.title ?? "")
        _caption = State(initialValue: summary.caption ?? "")
    }

    var body: some View {
        let count = model.captionEditorTargets.count
        VStack(alignment: .leading, spacing: 10) {
            Text(
                L10n.text(
                    "Titel und Beschreibung für \(Texts.photoCount(count))",
                    en: "Title and description for \(Texts.photoCount(count))")
            )
            .font(.headline)

            Text(L10n.text("Titel", en: "Title"))
                .foregroundStyle(.secondary)
            TextField(
                L10n.text("Titel", en: "Title"), text: $title,
                prompt: Text(summary.titleVaries ? Self.varies : L10n.text("Kein Titel", en: "No title")))
                .textFieldStyle(.roundedBorder)
                .focused($titleIsFocused)
                .onChange(of: title) { titleChanged = true }
                .onSubmit(save)

            Text(L10n.text("Beschreibung", en: "Description"))
                .foregroundStyle(.secondary)
            ZStack(alignment: .topLeading) {
                TextEditor(text: $caption)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .padding(4)
                    .onChange(of: caption) { captionChanged = true }
                if caption.isEmpty {
                    Text(summary.captionVaries ? Self.varies : L10n.text("Keine Beschreibung", en: "No description"))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .allowsHitTesting(false)
                }
            }
            .frame(height: 96)
            .background(.background, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.quaternary))

            if summary.titleVaries || summary.captionVaries {
                Text(
                    L10n.text(
                        "Was du nicht änderst, bleibt bei jedem Foto, wie es ist.",
                        en: "What you leave unchanged stays as it is on each photo.")
                )
                .font(.callout)
                .foregroundStyle(.secondary)
            }

            HStack {
                Spacer()
                Button(L10n.text("Abbrechen", en: "Cancel")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(L10n.text("Sichern", en: "Save"), action: save)
                    .keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(16)
        .frame(width: 420)
        .onAppear { titleIsFocused = true }
    }

    /// Return in the title and ⌘Return anywhere save; in the description Return starts
    /// a new line.
    private func save() {
        model.saveCaptions(title: titleChanged ? title : nil, caption: captionChanged ? caption : nil)
        dismiss()
    }

    private static var varies: String { L10n.text("Unterschiedlich", en: "Mixed") }
}
