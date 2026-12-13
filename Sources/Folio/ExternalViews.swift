import FolioCatalog
import FolioCore
import SwiftUI

/// The line at the bottom of the window about external developers: what the last
/// hand-over or the last look for results came to, or how many results are awaited.
struct ExternalStatusBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let note = model.externalNote {
            HStack(spacing: 12) {
                Image(systemName: note.isProblem ? "exclamationmark.triangle" : "checkmark.circle")
                Text(note.text)
                    .font(.callout)
                    .monospacedDigit()
                    .lineLimit(1)
                    .help(note.details.isEmpty ? note.text : note.details.joined(separator: "\n"))
                Spacer()
                Button {
                    model.dismissExternalNote()
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .help(L10n.text("Meldung schließen", en: "Dismiss"))
                .accessibilityLabel(L10n.text("Meldung schließen", en: "Dismiss"))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.bar)
        } else if model.handoffs.waiting > 0 {
            HStack(spacing: 12) {
                if model.isCollecting {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "clock")
                }
                Text(waitingText)
                    .font(.callout)
                    .monospacedDigit()
                    .lineLimit(1)
                    .help(
                        L10n.text(
                            "Folio beobachtet die Ordner, in die der Entwickler schreibt, und holt fertige Dateien von selbst ab.",
                            en: "Folio watches the folders the developer writes to and collects finished files by itself."
                        )
                    )
                Spacer()
                Button(L10n.text("Jetzt abholen", en: "Collect Now")) { model.collectExternalResults() }
                    .controlSize(.small)
                    .disabled(model.isCollecting)
                Button(L10n.text("Nicht mehr warten", en: "Stop Waiting")) { model.stopWaitingForResults() }
                    .controlSize(.small)
                    .help(
                        L10n.text(
                            "Die Übergaben vergessen. Die Originale und fertige Ergebnisse bleiben unberührt.",
                            en: "Forget the hand-overs. Originals and finished results are not touched."
                        )
                    )
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.bar)
        }
    }

    private var waitingText: String {
        let count = model.handoffs.waiting
        return L10n.text(
            count == 1
                ? "Warte auf das Ergebnis für 1 Foto vom externen Entwickler"
                : "Warte auf die Ergebnisse für \(count) Fotos vom externen Entwickler",
            en: count == 1
                ? "Waiting for the result of 1 photo from the external developer"
                : "Waiting for the results of \(count) photos from the external developer"
        )
    }
}

extension View {
    /// The question asked before many photos go to an external developer.
    func externalAlerts() -> some View {
        modifier(ExternalAlerts())
    }
}

private struct ExternalAlerts: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        // In a background of its own: a view shows only one of the alerts attached to it.
        content.background {
            Color.clear
                .alert(
                    title,
                    isPresented: Binding(
                        get: { model.handoffPendingConfirmation != nil },
                        set: { if !$0 { model.handoffPendingConfirmation = nil } }
                    ),
                    presenting: model.handoffPendingConfirmation
                ) { order in
                    Button(L10n.text("Übergeben", en: "Hand Over")) { model.send(order) }
                    Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
                } message: { order in
                    Text(
                        L10n.text(
                            "\(order.developer.name) öffnet die Originale. Folio verändert sie nicht und holt die Ergebnisse ab, sobald sie fertig sind.",
                            en: "\(order.developer.name) opens the originals. Folio does not change them and collects the results once they are done."
                        )
                    )
                }
        }
    }

    private var title: String {
        guard let order = model.handoffPendingConfirmation else { return "" }
        let photos = Texts.photoCount(order.assetIds.count)
        return L10n.text(
            "\(photos) an \(order.developer.name) übergeben?", en: "Hand \(photos) to \(order.developer.name)?")
    }
}

/// The settings tab with the list of external developers.
struct ExternalDevelopersSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            ForEach(model.developers) { developer in
                // The id makes a row start over when its developer changes elsewhere,
                // e.g. after a folder was chosen.
                DeveloperSection(developer: developer).id(developer)
            }
            Section {
                Button(L10n.text("App hinzufügen …", en: "Add App …")) { model.addDeveloper() }
            } footer: {
                Text(
                    L10n.text(
                        "„Foto › Bearbeiten in“ übergibt die Originale der Auswahl an die App, wie „Öffnen mit“ im Finder. Einstellungen und Start der Verarbeitung bleiben in der App. Folio holt die fertigen Dateien aus dem angegebenen Ort ab und stapelt sie auf ihr Original.",
                        en: "“Photo › Edit In” hands the originals of the selection to the app, like “Open With” in the Finder. Settings and the start of processing stay in the app. Folio collects the finished files from the place given here and stacks them on their original."
                    )
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
    }
}

private struct DeveloperSection: View {
    @Environment(AppModel.self) private var model
    let developer: ExternalDeveloper

    @State private var name = ""
    @State private var subfolder = ""

    var body: some View {
        Section {
            TextField(L10n.text("Name", en: "Name"), text: $name)
                .onSubmit { commitName() }
            LabeledContent(L10n.text("App", en: "App")) {
                Text(developer.appPath)
                    .foregroundStyle(appExists ? .secondary : Color.red)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(
                        appExists
                            ? developer.appPath
                            : L10n.text("Die App liegt nicht mehr an diesem Ort.", en: "The app is no longer at this place."))
            }
            Picker(
                L10n.text("Ergebnisse liegen", en: "Results are"),
                selection: Binding(get: { developer.outputKind }, set: { setKind($0) })
            ) {
                Text(L10n.text("im Unterordner beim Original", en: "in a subfolder next to the original"))
                    .tag(ExternalDeveloper.OutputKind.subfolder)
                Text(L10n.text("neben dem Original", en: "beside the original"))
                    .tag(ExternalDeveloper.OutputKind.besideOriginal)
                Text(L10n.text("in einem festen Ordner", en: "in one fixed folder"))
                    .tag(ExternalDeveloper.OutputKind.fixedFolder)
            }
            switch developer.outputKind {
            case .subfolder:
                TextField(L10n.text("Unterordner", en: "Subfolder"), text: $subfolder)
                    .onSubmit { commitSubfolder() }
            case .fixedFolder:
                LabeledContent(L10n.text("Ordner", en: "Folder")) {
                    HStack {
                        Text(developer.outputPath.isEmpty ? "–" : developer.outputPath)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(developer.outputPath)
                        Button(L10n.text("Wählen …", en: "Choose …")) { model.chooseOutputFolder(for: developer) }
                    }
                }
            case .besideOriginal:
                EmptyView()
            }
            LabeledContent(L10n.text("Dateitypen", en: "File types")) {
                HStack(spacing: 12) {
                    typeToggle("DNG", .dng)
                    typeToggle("TIFF", .tiff)
                    typeToggle("JPEG", .jpeg)
                }
            }
            Button(L10n.text("Entfernen", en: "Remove"), role: .destructive) { model.removeDeveloper(developer) }
        } header: {
            Text(developer.name)
        }
        .onAppear {
            name = developer.name
            subfolder = developer.outputKind == .subfolder ? developer.outputPath : ExternalDeveloper.defaultSubfolder
        }
        // Leaving a field without Return keeps what was typed as well.
        .onDisappear {
            commitName()
            if developer.outputKind == .subfolder { commitSubfolder() }
        }
    }

    private var appExists: Bool {
        FileManager.default.fileExists(atPath: developer.appPath)
    }

    private func typeToggle(_ title: String, _ type: ExternalDeveloper.ResultType) -> some View {
        Toggle(
            title,
            isOn: Binding(
                get: { developer.types.contains(type) },
                set: { isOn in
                    var changed = developer
                    var types = changed.types
                    if isOn { types.insert(type) } else { types.remove(type) }
                    // Without any type nothing would ever come back.
                    guard !types.isEmpty else { return }
                    changed.types = types
                    model.save(changed)
                }
            )
        )
        .toggleStyle(.checkbox)
    }

    private func commitName() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != developer.name else { return }
        var changed = developer
        changed.name = trimmed
        model.save(changed)
    }

    private func commitSubfolder() {
        // A name, not a path: slashes would lead out of the original's folder.
        let cleaned = subfolder.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/", with: "")
        guard !cleaned.isEmpty, cleaned != developer.outputPath else { return }
        var changed = developer
        changed.outputPath = cleaned
        model.save(changed)
    }

    private func setKind(_ kind: ExternalDeveloper.OutputKind) {
        guard kind != developer.outputKind else { return }
        if kind == .fixedFolder {
            // A fixed folder needs a folder, so ask for it right away.
            model.chooseOutputFolder(for: developer)
            return
        }
        var changed = developer
        changed.outputKind = kind
        changed.outputPath = kind == .subfolder ? ExternalDeveloper.defaultSubfolder : ""
        model.save(changed)
    }
}
