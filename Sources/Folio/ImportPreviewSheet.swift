import AppKit
import FolioCore
import FolioImport
import SwiftUI

/// The sheet between the import dialog and the import: the photos found in the chosen
/// folders, with a checkbox for every photo and every folder.
struct ImportPreviewSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Bindable var preview: ImportPreview
    @AppStorage("importPreviewHidesKnown") private var hidesKnown = false
    @AppStorage("importPreviewSize") private var size = 150.0
    /// Most of the library window, as it is when the sheet opens.
    let idealSize: CGSize

    init(preview: ImportPreview, over window: CGSize? = nil) {
        self.preview = preview
        let window = window ?? NSApp?.mainWindow?.frame.size ?? CGSize(width: 1200, height: 850)
        idealSize = CGSize(
            width: min(1500, max(760, window.width - 100)), height: min(1100, max(480, window.height - 120)))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            if !preview.candidates.files.isEmpty {
                ImportWayRow(preview: preview)
                Divider()
                if preview.copies {
                    ImportNameRow(preview: preview)
                    Divider()
                }
                ImportKeywordField(preview: preview)
                Divider()
            }
            footer
        }
        .frame(
            minWidth: 760, idealWidth: idealSize.width, maxWidth: .infinity,
            minHeight: 480, idealHeight: idealSize.height, maxHeight: .infinity)
        .presentationSizing(.fitted)
        .task { await preview.scan() }
        .onDisappear { preview.close() }
        .onChange(of: hidesKnown, initial: true) { preview.hidesKnown = hidesKnown }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text(preview.copies
                 ? L10n.text("Fotos zum Kopieren auswählen", en: "Choose the Photos to Copy")
                 : L10n.text("Fotos zum Hinzufügen auswählen", en: "Choose the Photos to Add")).font(.headline)
            Text(place).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(place)
            Spacer(minLength: 0)
            if !preview.candidates.files.isEmpty {
                Toggle(L10n.text("Fotos im Katalog ausblenden", en: "Hide photos in the catalog"), isOn: $hidesKnown)
                    .fixedSize()
                Button(L10n.text("Alle", en: "All")) { preview.tickVisible() }
                    .help(L10n.text("Alle gezeigten Fotos anhaken, außer ausgeschlossenen",
                                    en: "Tick all photos shown, except excluded ones"))
                Button(L10n.text("Keine", en: "None")) { preview.untickVisible() }
                    .help(L10n.text("Bei allen gezeigten Fotos das Häkchen entfernen", en: "Untick all photos shown"))
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
    }

    private var place: String {
        if preview.isFromLibrary { return L10n.text("Apple Fotos", en: "Apple Photos") }
        return preview.urls.map { ($0.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath }
            .joined(separator: ", ")
    }

    @ViewBuilder private var content: some View {
        if preview.isFetching {
            let (done, all) = (Texts.number(preview.fetchedCount), Texts.number(preview.libraryCount))
            VStack(spacing: 6) {
                ProgressView(value: Double(preview.fetchedCount), total: Double(max(preview.libraryCount, preview.fetchedCount))) {
                    Text(L10n.text("Lade Originale … \(done) von \(all)", en: "Loading originals … \(done) of \(all)"))
                        .monospacedDigit()
                }
                .frame(width: 320)
                Text(L10n.text("Originale, die nur in iCloud liegen, werden heruntergeladen.",
                               en: "Originals that are only in iCloud are downloaded."))
                    .font(.callout).foregroundStyle(.secondary)
            }
        } else if preview.isScanning {
            ProgressView(L10n.text("Suche Fotos … \(Texts.number(preview.foundCount)) gefunden",
                                   en: "Looking for photos … \(Texts.number(preview.foundCount)) found"))
                .monospacedDigit()
        } else if let problem = preview.problem {
            ContentUnavailableView(
                L10n.text("Das ließ sich nicht lesen", en: "This Could Not Be Read"),
                systemImage: "exclamationmark.triangle", description: Text(problem))
        } else if preview.candidates.files.isEmpty, preview.isFromLibrary {
            ContentUnavailableView(
                L10n.text("Keine Originale geladen", en: "No Originals Loaded"), systemImage: "photo",
                description: Text(preview.fetchErrors.messages.prefix(5).joined(separator: "\n")))
        } else if preview.candidates.files.isEmpty {
            ContentUnavailableView(
                L10n.text("Keine Fotos gefunden", en: "No Photos Found"), systemImage: "photo",
                description: Text(L10n.text("Hier liegt keine Datei, die Folio lesen kann.",
                                            en: "There is no file here that Folio can read.")))
        } else {
            HStack(spacing: 0) {
                // Those of a library have a folder for every photo.
                if preview.candidates.folders.count > 1, !preview.isFromLibrary {
                    ImportFolderList(preview: preview).frame(width: 250)
                    Divider()
                }
                ImportPreviewGrid(preview: preview, visible: preview.visible, ticks: preview.ticks,
                                  generation: preview.generation, size: size)
                    .overlay {
                        if preview.visible.isEmpty {
                            Text(L10n.text("Alle Fotos hier sind schon im Katalog.",
                                           en: "All photos here are already in the catalog."))
                                .foregroundStyle(.secondary)
                        }
                    }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text(status).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
            if preview.fetchErrors.count > 0, !preview.candidates.files.isEmpty {
                Label(L10n.text("\(Texts.number(preview.fetchErrors.count)) nicht geladen",
                                en: "\(Texts.number(preview.fetchErrors.count)) not loaded"),
                      systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red).monospacedDigit().lineLimit(1)
                    .help(preview.fetchErrors.messages.prefix(10).joined(separator: "\n"))
            }
            Spacer(minLength: 0)
            if !preview.candidates.files.isEmpty {
                Slider(value: $size, in: 100...300) {
                    Text(L10n.text("Miniaturgröße", en: "Thumbnail size"))
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 110)
                .help(L10n.text("Miniaturgröße", en: "Thumbnail size"))
            }
            Button(L10n.text("Abbrechen", en: "Cancel")) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button(action) { model.importTicked() }
                .keyboardShortcut(.defaultAction)
                .disabled(!preview.isReady || model.isImporting)
        }
        .padding(.horizontal, 16)
        .frame(height: 50)
    }

    private var action: String {
        let count = Texts.photoCount(preview.tickedCount)
        return switch (preview.copies, preview.tickedCount) {
        case (false, 0): L10n.text("Hinzufügen", en: "Add")
        case (false, _): L10n.text("\(count) hinzufügen", en: "Add \(count)")
        case (true, 0): L10n.text("Kopieren", en: "Copy")
        case (true, _): L10n.text("\(count) kopieren", en: "Copy \(count)")
        }
    }

    private var status: String {
        guard !preview.candidates.files.isEmpty else { return "" }
        if model.isImporting {
            return L10n.text("Warte auf den laufenden Import …", en: "Waiting for the import under way …")
        }
        if preview.copies, preview.isChecking {
            let (done, all) = (Texts.number(preview.checkedCount), Texts.number(preview.candidates.files.count))
            return L10n.text("Vergleiche mit dem Katalog … \(done) von \(all)",
                             en: "Comparing with the catalog … \(done) of \(all)")
        }
        let known = preview.count(.inCatalog)
        let excluded = preview.count(.excluded)
        var parts = [
            L10n.text("\(Texts.photoCount(preview.tickedCount, of: preview.candidates.files.count)) angehakt",
                      en: "\(Texts.photoCount(preview.tickedCount, of: preview.candidates.files.count)) ticked")
        ]
        if preview.copies, preview.tickedCount > 0 { parts.append(Texts.bytes(preview.tickedBytes)) }
        if known > 0 {
            if preview.copies {
                parts.append(L10n.text("\(Texts.number(known)) bestätigt", en: "\(Texts.number(known)) verified"))
            } else {
                parts.append(L10n.text("\(Texts.number(known)) schon im Katalog", en: "\(Texts.number(known)) already in the catalog"))
            }
        }
        if excluded > 0 {
            parts.append(L10n.text("\(Texts.number(excluded)) ausgeschlossen", en: "\(Texts.number(excluded)) excluded"))
        }
        return parts.joined(separator: " · ")
    }
}

/// Whether the photos are added where they are or copied first, and where to.
private struct ImportWayRow: View {
    @Environment(AppModel.self) private var model
    @Bindable var preview: ImportPreview

    var body: some View {
        HStack(spacing: 10) {
            if !preview.isFromLibrary {
                Picker(L10n.text("Art des Imports", en: "Kind of import"), selection: $preview.copies) {
                    Text(L10n.text("Hinzufügen", en: "Add")).tag(false)
                    Text(L10n.text("Kopieren", en: "Copy")).tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            if preview.copies {
                Text(preview.isFromLibrary ? L10n.text("Kopieren nach", en: "Copy to") : L10n.text("nach", en: "to"))
                Button { model.chooseCopyFolder(for: preview) } label: {
                    Label(preview.folder?.lastPathComponent ?? L10n.text("Ordner wählen …", en: "Choose a Folder…"),
                          systemImage: "folder")
                        .lineLimit(1).truncationMode(.middle)
                }
                .frame(maxWidth: 260)
                .fixedSize(horizontal: true, vertical: false)
                .help(preview.folder?.path(percentEncoded: false)
                      ?? L10n.text("Ordner, in den die Fotos kopiert werden", en: "The folder the photos are copied to"))
                Picker(L10n.text("Unterordner", en: "Subfolders"), selection: $preview.subfolders) {
                    Text(L10n.text("Jahr/Tag", en: "Year/Day") + " (2019/2019-09-29)").tag(CopyDestination.Subfolders.yearAndDay)
                    Text(L10n.text("Tag", en: "Day") + " (2019-09-29)").tag(CopyDestination.Subfolders.day)
                    Text(L10n.text("Keine", en: "None")).tag(CopyDestination.Subfolders.none)
                }
                .fixedSize()
                .help(L10n.text("Unterordner nach dem Tag der Aufnahme", en: "Subfolders by the day the photos were taken"))
                .onChange(of: preview.subfolders) { preview.rememberDestination() }
                note
            } else {
                Text(L10n.text("Die Fotos bleiben, wo sie sind.", en: "The photos stay where they are."))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(height: 42)
    }

    @ViewBuilder private var note: some View {
        if let problem = preview.folderProblem {
            Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red).lineLimit(2).help(problem)
        } else if preview.folder == nil {
            Text(L10n.text("Wohin sollen die Fotos kopiert werden?", en: "Where should the photos be copied to?"))
                .foregroundStyle(.secondary).lineLimit(1)
        } else if let free = preview.freeBytes {
            if preview.lacksRoom {
                Label(L10n.text("Nur \(Texts.bytes(free)) frei", en: "Only \(Texts.bytes(free)) free"),
                      systemImage: "exclamationmark.triangle").foregroundStyle(.red)
            } else {
                Text(L10n.text("\(Texts.bytes(free)) frei", en: "\(Texts.bytes(free)) free")).foregroundStyle(.secondary)
            }
        }
    }
}

/// The names of the copies: those of the photos, or by a pattern.
private struct ImportNameRow: View {
    @Bindable var preview: ImportPreview
    @FocusState private var isFocused: Bool
    @State private var caret: TextSelection?
    @State private var asksForName = false
    @State private var nameDraft = ""

    /// What the example depends on.
    private struct ExampleKey: Equatable {
        var destination: CopyDestination?
        var photos: [URL]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 10) {
                Toggle(L10n.text("Umbenennen", en: "Rename"), isOn: $preview.renames).fixedSize()
                if preview.renames {
                    patternField
                    placeholderMenu
                    if preview.pattern.isNumbered { numberFields }
                    savedMenu
                } else {
                    Text(L10n.text("Die Kopien heißen wie die Originale.", en: "The copies are called like the originals."))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            if preview.renames { example.font(.callout).lineLimit(1).truncationMode(.middle) }
        }
        .padding(.horizontal, 16)
        .frame(height: preview.renames ? 64 : 42)
        .onChange(of: preview.renames) { preview.rememberDestination() }
        .onChange(of: preview.pattern) { preview.rememberDestination() }
        .task(id: ExampleKey(destination: preview.renames ? preview.destination : nil, photos: preview.firstTicked)) {
            // Typing goes on; the folder may lie on a slow drive.
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            await preview.updateExample()
        }
        .alert(L10n.text("Muster sichern", en: "Save Pattern"), isPresented: $asksForName) {
            TextField(L10n.text("Name", en: "Name"), text: $nameDraft)
            Button(L10n.text("Sichern", en: "Save")) { preview.savePattern(named: nameDraft) }
                .keyboardShortcut(.defaultAction)
            Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
        } message: {
            Text(L10n.text("Ein Muster gleichen Namens wird ersetzt.", en: "A pattern of the same name is replaced."))
        }
    }

    private var patternField: some View {
        TextField(
            L10n.text("Muster für die Dateinamen", en: "Pattern for the file names"),
            text: $preview.pattern.text, selection: $caret, prompt: Text(verbatim: "{name}"))
            .labelsHidden()
            .textFieldStyle(.roundedBorder)
            .focused($isFocused)
            .frame(minWidth: 150, maxWidth: 340)
            .help(L10n.text(
                "Text und Platzhalter: {name} Originalname, {date} Datum, {time} Uhrzeit, {seq} laufende Nummer. Die Endung bleibt.",
                en: "Text and placeholders: {name} original name, {date} date, {time} time, {seq} running number. The extension stays."))
    }

    private var placeholderMenu: some View {
        Menu(L10n.text("Einfügen", en: "Insert")) {
            ForEach(NamePattern.Placeholder.allCases, id: \.self) { placeholder in
                Button(Self.title(of: placeholder)) {
                    var selected: Range<String.Index>?
                    if case .selection(let range) = caret?.indices { selected = range }
                    let end = preview.insert(placeholder, at: selected)
                    isFocused = true
                    caret = TextSelection(insertionPoint: end)
                }
            }
        }
        .fixedSize()
        .help(L10n.text("Platzhalter einfügen", en: "Insert a placeholder"))
    }

    private static func title(of placeholder: NamePattern.Placeholder) -> String {
        switch placeholder {
        case .name: L10n.text("Originalname", en: "Original Name")
        case .date: L10n.text("Datum", en: "Date") + " (2019-09-29)"
        case .time: L10n.text("Uhrzeit", en: "Time") + " (173205)"
        case .number: L10n.text("Laufende Nummer", en: "Running Number")
        }
    }

    @ViewBuilder private var numberFields: some View {
        // As text: a field for numbers takes what is typed only when it loses the focus, and a
        // click on Copy does not take it away.
        TextField(
            L10n.text("Startwert", en: "Start value"),
            text: Binding(
                get: { String(preview.pattern.start) },
                set: { preview.pattern.start = Int($0.filter(\.isNumber).prefix(9)) ?? 0 }))
            .labelsHidden()
            .textFieldStyle(.roundedBorder)
            .monospacedDigit()
            .frame(width: 64)
            .help(L10n.text(
                "Startwert der laufenden Nummer. Liegen im Ordner schon Fotos dieses Musters, geht es hinter der höchsten Nummer weiter.",
                en: "First running number. If the folder already has photos of this pattern, it goes on after the highest number."))
        Picker(L10n.text("Stellen", en: "Digits"), selection: $preview.pattern.digits) {
            ForEach(NamePattern.digitCounts, id: \.self) { count in
                Text(verbatim: String(repeating: "0", count: count - 1) + "1").tag(count)
            }
        }
        .labelsHidden()
        .fixedSize()
        .help(L10n.text("Stellenzahl der laufenden Nummer", en: "Number of digits of the running number"))
    }

    private var savedMenu: some View {
        Menu(title) {
            ForEach(preview.savedPatterns) { saved in
                Button(saved.name) {
                    // Its place belongs to the old text.
                    caret = nil
                    preview.apply(saved)
                }
            }
            if !preview.savedPatterns.isEmpty { Divider() }
            Button(L10n.text("Muster sichern …", en: "Save Pattern …")) {
                nameDraft = preview.patternName ?? ""
                asksForName = true
            }
            .disabled(preview.pattern.problem != nil)
            if !preview.savedPatterns.isEmpty {
                Menu(L10n.text("Muster löschen", en: "Delete Pattern")) {
                    ForEach(preview.savedPatterns) { saved in
                        Button(saved.name) { preview.deletePattern(saved) }
                    }
                }
            }
        }
        .fixedSize()
        .help(L10n.text("Gesicherte Muster", en: "Saved patterns"))
    }

    /// The name of the saved pattern as long as it is unchanged.
    private var title: String {
        preview.savedPatterns.first { $0.name == preview.patternName && $0.pattern == preview.pattern }?.name
            ?? L10n.text("Muster", en: "Patterns")
    }

    @ViewBuilder private var example: some View {
        if let problem = preview.pattern.problem {
            Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red).help(problem)
        } else if let example = preview.example {
            let text = "\(example.source) → \(example.copy)"
            Text(verbatim: text).foregroundStyle(.secondary).help(text)
        } else {
            Text(preview.folder == nil
                 ? L10n.text("Der neue Name steht hier, sobald ein Zielordner gewählt ist.",
                             en: "The new name appears here once a destination folder is chosen.")
                 : " ")
                .foregroundStyle(.secondary)
        }
    }
}

/// The keywords every photo added gets, with suggestions from the catalog beside the field.
private struct ImportKeywordField: View {
    @Environment(AppModel.self) private var model
    @Bindable var preview: ImportPreview
    @FocusState private var isFocused: Bool
    @State private var caret: TextSelection?

    var body: some View {
        HStack(spacing: 10) {
            Text(L10n.text("Stichwörter", en: "Keywords"))
            TextField(
                L10n.text("Stichwörter für alle hinzugefügten Fotos", en: "Keywords for all photos added"),
                text: $preview.keywordDraft, selection: $caret,
                prompt: Text(L10n.text("Für alle, durch Komma getrennt", en: "For all, separated by commas")))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .frame(minWidth: 240, maxWidth: 420)
                .help(L10n.text("Alle hinzugefügten Fotos bekommen diese Stichwörter zu denen aus der Datei dazu. „Orte > Island“ legt Island unter Orte.",
                                en: "All photos added get these keywords besides those from the file. “Places > Iceland” puts Iceland under Places."))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(model.keywordSuggestions(for: preview)) { keyword in
                        Button(keyword.name) {
                            model.addKeyword(keyword.id, to: preview)
                            isFocused = true
                            // A field that gets the focus selects its text, and the next key
                            // would replace the keyword just picked.
                            caret = TextSelection(insertionPoint: preview.keywordDraft.endIndex)
                        }
                        .help(model.keywordTree.pathText(of: keyword.id))
                    }
                }
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .frame(height: 42)
    }
}

/// The folders found, with those below them folded in. The checkbox of a folder stands for
/// everything in and below it.
private struct ImportFolderList: View {
    @Bindable var preview: ImportPreview
    @State private var expanded: Set<Int> = []

    private struct Row: Identifiable {
        /// -1 stands for all photos, above several selected folders.
        var id: Int
        var folder: Int? { id < 0 ? nil : id }
        var hasChildren = false
    }

    private var rows: [Row] {
        let folders = preview.candidates.folders
        var rows = folders.filter { $0.depth == 0 }.count > 1 ? [Row(id: -1)] : []
        // The depth down to which the folders above are open.
        var open = 0
        for (index, folder) in folders.enumerated() where folder.depth <= open {
            let hasChildren = index + 1 < folders.count && folders[index + 1].depth > folder.depth
            rows.append(Row(id: index, hasChildren: hasChildren))
            open = hasChildren && expanded.contains(index) ? folder.depth + 1 : folder.depth
        }
        return rows
    }

    var body: some View {
        SteadyList(selection: selection) {
            ForEach(rows) { row in
                let summary = preview.summary(of: row.folder)
                HStack(spacing: 5) {
                    if let folder = row.folder {
                        let isOpen = expanded.contains(folder)
                        Button {
                            if isOpen { expanded.remove(folder) } else { expanded.insert(folder) }
                        } label: {
                            Image(systemName: "chevron.right").rotationEffect(.degrees(isOpen ? 90 : 0)).frame(width: 12)
                        }
                        .buttonStyle(.borderless)
                        .opacity(row.hasChildren ? 1 : 0)
                        .disabled(!row.hasChildren)
                        .accessibilityHidden(!row.hasChildren)
                        .accessibilityLabel(isOpen ? L10n.text("Unterordner schließen", en: "Close the subfolders")
                                                   : L10n.text("Unterordner zeigen", en: "Show the subfolders"))
                    }
                    let name = row.folder.map { preview.candidates.folders[$0].name }
                        ?? L10n.text("Alle Fotos", en: "All Photos")
                    MixedCheckbox(state: summary.state, isEnabled: summary.canTick, label: name) {
                        preview.toggle(folder: row.folder)
                    }
                    .fixedSize()
                    Text(name).lineLimit(1).truncationMode(.middle).help(name)
                    Spacer(minLength: 4)
                    Text(Texts.number(summary.count)).foregroundStyle(.secondary).monospacedDigit()
                }
                .padding(.leading, row.folder.map { CGFloat(preview.candidates.folders[$0].depth) * 14 } ?? 0)
            }
        }
        .listStyle(.sidebar)
        .onAppear { expanded = Set(preview.candidates.folders.indices.filter { preview.candidates.folders[$0].depth == 0 }) }
    }

    private var selection: Binding<Int?> {
        Binding(
            get: { preview.shownFolder ?? -1 },
            set: { if let row = $0 { preview.shownFolder = row < 0 ? nil : row } })
    }
}

/// A checkbox that can also stand for “some of them”.
private struct MixedCheckbox: NSViewRepresentable {
    let state: NSControl.StateValue
    let isEnabled: Bool
    let label: String
    let onClick: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(
            checkboxWithTitle: "", target: context.coordinator, action: #selector(Coordinator.clicked(_:)))
        button.allowsMixedState = true
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.state = state
        context.coordinator.onClick = onClick
        button.state = state
        button.isEnabled = isEnabled
        button.setAccessibilityLabel(label)
    }

    @MainActor final class Coordinator: NSObject {
        var state = NSControl.StateValue.off
        var onClick: () -> Void = {}

        @objc func clicked(_ button: NSButton) {
            // AppKit goes through its three states by itself; the ticks decide here.
            button.state = state
            onClick()
        }
    }
}
