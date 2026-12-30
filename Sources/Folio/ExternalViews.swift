import FolioCatalog
import FolioCore
import FolioImport
import SwiftUI

extension View {
    /// The question asked before many photos go to an external developer or an image editor.
    func externalAlerts() -> some View {
        modifier(ExternalAlerts())
    }
}

private struct ExternalAlerts: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        @Bindable var model = model
        // In a background of its own: a view shows only one of the alerts attached to it.
        content.background {
            Color.clear
                .alert(
                    title,
                    isPresented: $model.handoffPendingConfirmation.isPresent(),
                    presenting: model.handoffPendingConfirmation
                ) { order in
                    Button(L10n.text("Übergeben", en: "Hand Over")) { model.send(order) }
                    Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
                } message: { order in
                    Text(details(order))
                }
        }
    }

    private func details(_ order: HandoffOrder) -> String {
        var parts: [String] = []
        if order.developer.input == .developed {
            let new = Texts.number(order.newCopies)
            let existing = Texts.number(order.available - order.newCopies)
            parts.append(L10n.text(
                "Neue TIFFs: \(new) (oft über 100 MB pro Datei). Erneut öffnen: \(existing).",
                en: "New TIFFs: \(new) (often over 100 MB each). Reopen: \(existing)."))
        } else {
            parts.append(L10n.text("Jedes Original wird einmal übergeben.", en: "Each original is handed over once."))
        }
        if order.unreachable > 0 {
            let count = Texts.number(order.unreachable)
            parts.append(L10n.text("Nicht erreichbar: \(count).", en: "Not reachable: \(count)."))
        }
        return parts.joined(separator: " ")
    }

    private var title: String {
        guard let order = model.handoffPendingConfirmation else { return "" }
        let photos = Texts.photoCount(order.available)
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
                        "„Foto › Bearbeiten in“ übergibt die Auswahl an die App. Ein RAW-Entwickler bekommt die Originale; Folio holt seine fertigen Dateien am angegebenen Ort ab und stapelt sie auf ihr Original. Eine Bildbearbeitung bekommt jedes Foto so, wie es entwickelt ist, als TIFF mit 16 Bit; was sie darin sichert, zeigt Folio.",
                        en: "“Photo › Edit In” hands the selection to the app. A RAW developer gets the originals; Folio collects its finished files from the place given here and stacks them on their original. An image editor gets every photo as it is developed, as a 16-bit TIFF; what it saves there shows in Folio."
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
                L10n.text("Bekommt", en: "Gets"),
                selection: Binding(get: { developer.input }, set: { setInput($0) })
            ) {
                Text(L10n.text("das Original (RAW-Entwickler)", en: "the original (RAW developer)"))
                    .tag(ExternalDeveloper.Input.original)
                Text(L10n.text("das entwickelte Foto als TIFF (Bildbearbeitung)", en: "the developed photo as a TIFF (image editor)"))
                    .tag(ExternalDeveloper.Input.developed)
            }
            Picker(
                isEditor
                    ? L10n.text("TIFF-Kopien liegen", en: "TIFF copies are")
                    : L10n.text("Ergebnisse liegen", en: "Results are"),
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
            if !isEditor {
                LabeledContent(L10n.text("Dateitypen", en: "File types")) {
                    HStack(spacing: 12) {
                        typeToggle("DNG", .dng)
                        typeToggle("TIFF", .tiff)
                        typeToggle("JPEG", .jpeg)
                    }
                }
            }
            Button(L10n.text("Entfernen", en: "Remove"), role: .destructive) { model.removeDeveloper(developer) }
        } header: {
            Text(developer.name)
        }
        .onAppear {
            name = developer.name
            subfolder = developer.outputKind == .subfolder ? developer.outputPath : defaultSubfolder
        }
        // Leaving a field without Return keeps what was typed as well.
        .onDisappear {
            commitName()
            if developer.outputKind == .subfolder { commitSubfolder() }
        }
    }

    private var appExists: Bool { ExternalSender.isInstalled(developer) }

    private var isEditor: Bool { developer.input == .developed }

    private var defaultSubfolder: String {
        isEditor ? developer.name.replacingOccurrences(of: "/", with: "") : ExternalDeveloper.defaultSubfolder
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
        changed.outputPath = kind == .subfolder ? defaultSubfolder : ""
        model.save(changed)
    }

    /// The place for results of a RAW developer says nothing about where the TIFFs for an
    /// image editor belong, so each starts with its own.
    private func setInput(_ input: ExternalDeveloper.Input) {
        guard input != developer.input else { return }
        var changed = developer
        changed.input = input
        changed.outputKind = input == .developed ? .besideOriginal : .subfolder
        changed.outputPath = input == .developed ? "" : ExternalDeveloper.defaultSubfolder
        model.save(changed)
    }
}
