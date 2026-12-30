import AppKit
import FolioCatalog
import FolioCore
import FolioImport
import SwiftUI

/// The export sheet: how the files are written. The folder is asked for afterwards.
struct ExportSheet: View {
    @Environment(AppModel.self) private var model

    private static let sizes = [1024, 1600, 2048, 2560, 3840, 5120]
    private static let sharpening: [(Double, String, String)] = [
        (0, "Keine", "None"), (30, "Leicht", "Low"), (60, "Standard", "Standard"), (90, "Stark", "High"),
    ]

    var body: some View {
        @Bindable var model = model
        let count = model.exportTargets.count

        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.text("\(Texts.photoCount(count)) exportieren", en: "Export \(Texts.photoCount(count))"))
                .font(.headline)
                .padding([.horizontal, .top], 20)
            Form {
                Section {
                    Toggle(L10n.text("Privat teilen", en: "Share privately"), isOn: $model.exportOptions.sharesPrivately)
                    if model.exportOptions.sharesPrivately {
                        Text(
                            L10n.text(
                                "Folio nummeriert die Dateien ab 0001 und lässt Metadaten aus Foto und Katalog sowie das Wasserzeichen weg. Gesichter und Orte können im Bild erkennbar bleiben.",
                                en: "Folio numbers files from 0001 and omits photo and catalog metadata and the watermark. Faces and places may still be recognizable in the picture."
                            )
                        )
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Section(L10n.text("Datei", en: "File")) {
                    Picker(L10n.text("Format", en: "Format"), selection: $model.exportOptions.format) {
                        Text("JPEG").tag(ExportOptions.Format.jpeg)
                        Text("HEIC").tag(ExportOptions.Format.heic)
                        Text("TIFF (16 Bit)").tag(ExportOptions.Format.tiff)
                        Text("PNG").tag(ExportOptions.Format.png)
                        Text("DNG").tag(ExportOptions.Format.dng)
                    }
                    .pickerStyle(.segmented)
                    if model.exportOptions.format == .dng {
                        Text(
                            L10n.text(
                                "Lineares DNG des entwickelten Bildes, 16 Bit in Rec. 2020, zum Weiterbearbeiten in einem RAW-Entwickler. Die Sensordaten der Kamera enthält es nicht.",
                                en: "A linear DNG of the developed picture, 16 bits in Rec. 2020, to go on with in a RAW developer. It does not hold the camera's sensor data."
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    if model.exportOptions.format.hasQuality {
                        LabeledContent(L10n.text("Qualität", en: "Quality")) {
                            HStack {
                                Slider(value: $model.exportOptions.quality, in: 0.3...1, step: 0.05)
                                    .accessibilityLabel(L10n.text("Qualität", en: "Quality"))
                                Text((model.exportOptions.quality * 100).formatted(.number.precision(.fractionLength(0))) + " %")
                                    .monospacedDigit()
                                    .frame(width: 48, alignment: .trailing)
                            }
                        }
                    }
                    if model.exportOptions.format == .png {
                        Picker(L10n.text("Farbtiefe", en: "Color depth"), selection: $model.exportOptions.pngDepth) {
                            Text(L10n.text("8 Bit", en: "8 bits")).tag(ExportOptions.PNGDepth.eight)
                            Text(L10n.text("16 Bit", en: "16 bits")).tag(ExportOptions.PNGDepth.sixteen)
                        }
                    }
                    if model.exportOptions.format.hasColorProfile {
                        Picker(L10n.text("Farbprofil", en: "Color profile"), selection: $model.exportOptions.colorProfile) {
                            Text("sRGB").tag(ExportOptions.ColorProfile.sRGB)
                            Text("Display P3").tag(ExportOptions.ColorProfile.displayP3)
                        }
                    }
                }
                Section(L10n.text("Größe", en: "Size")) {
                    Picker(L10n.text("Lange Kante", en: "Long edge"), selection: $model.exportOptions.longEdge) {
                        Text(L10n.text("Originalgröße", en: "Original size")).tag(Int?.none)
                        ForEach(Self.sizes, id: \.self) { size in
                            Text("\(size.formatted(.number.locale(L10n.locale))) px").tag(Int?.some(size))
                        }
                    }
                    Picker(L10n.text("Nachschärfen", en: "Output sharpening"), selection: $model.exportOptions.sharpening) {
                        ForEach(Self.sharpening, id: \.0) { choice in
                            Text(L10n.text(choice.1, en: choice.2)).tag(choice.0)
                        }
                    }
                }
                if !model.exportOptions.sharesPrivately {
                    Section {
                        Toggle(
                            L10n.text("Metadaten mitgeben", en: "Include metadata"),
                            isOn: $model.exportOptions.includesMetadata)
                        Toggle(
                            L10n.text("Aufnahmeort mitgeben", en: "Include the location"),
                            isOn: $model.exportOptions.includesLocation
                        )
                        .disabled(!model.exportOptions.includesMetadata)
                        Toggle(
                            L10n.text("Personen mitgeben", en: "Include people"),
                            isOn: $model.exportOptions.includesPeople
                        )
                        .disabled(!model.exportOptions.includesMetadata)
                    } header: {
                        Text(L10n.text("Metadaten", en: "Metadata"))
                    } footer: {
                        Text(
                            L10n.text(
                                "Kamera, Belichtung, Aufnahmezeit, Stichwörter, Bewertung, Titel und Beschreibung. Personen sind die benannten Gesichter, mit ihrer Lage, wenn das Foto ohne Ausschnitt und Drehung entwickelt ist.",
                                en: "Camera, exposure, capture time, keywords, rating, title and description. People are the named faces, with where they are if the photo is developed without crop or turn."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    }
                    Section {
                        TextField(L10n.text("Dateiname", en: "File name"), text: $model.exportOptions.nameTemplate)
                        TextField(
                            L10n.text("Wasserzeichen", en: "Watermark"), text: $model.exportOptions.watermark,
                            prompt: Text(L10n.text("Kein Wasserzeichen", en: "No watermark")))
                    } header: {
                        Text(L10n.text("Benennung", en: "Naming"))
                    } footer: {
                        Text(
                            L10n.text(
                                "Platzhalter: {name} Originalname, {date} Datum, {time} Uhrzeit, {seq} laufende Nummer, {rating} Sterne. Vorhandene Dateien werden nie überschrieben.",
                                en: "Placeholders: {name} original name, {date} date, {time} time, {seq} running number, {rating} stars. Existing files are never overwritten."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                Button(L10n.text("Zurücksetzen", en: "Reset")) { model.exportOptions = ExportOptions() }
                Spacer()
                Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) { model.showsExportSheet = false }
                    .keyboardShortcut(.cancelAction)
                Button(L10n.text("Ordner wählen und exportieren …", en: "Choose Folder and Export …")) {
                    model.chooseFolderAndExport()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(20)
        }
        .frame(width: 520, height: 640)
    }
}

extension View {
    /// The export sheet and the question before smart previews for a whole view.
    func outputSheets() -> some View {
        modifier(OutputSheets())
    }
}

private struct OutputSheets: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        @Bindable var model = model
        content
            .sheet(isPresented: $model.showsExportSheet) {
                ExportSheet().environment(model)
            }
            .alert(
                L10n.text(
                    "Smart-Vorschauen für \(Texts.photoCount(model.smartPreviewsPendingConfirmation?.count ?? 0)) erstellen?",
                    en: "Make smart previews for \(Texts.photoCount(model.smartPreviewsPendingConfirmation?.count ?? 0))?"),
                isPresented: $model.smartPreviewsPendingConfirmation.isPresent(),
                presenting: model.smartPreviewsPendingConfirmation
            ) { ids in
                Button(L10n.text("Erstellen", en: "Make")) { model.makeSmartPreviews(ids) }
                Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
            } message: { _ in
                Text(
                    L10n.text(
                        "Eine Smart-Vorschau braucht etwa 1 MB je Foto. Mit ihr lässt sich ein Foto entwickeln und bis 2560 Pixel exportieren, während sein Laufwerk nicht angeschlossen ist.",
                        en: "A smart preview takes about 1 MB per photo. With it a photo can be developed, and exported up to 2560 pixels, while its volume is not connected."))
            }
    }
}

/// The third tab of the settings: catalog backups and XMP sidecars.
struct SafetySettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let _ = model.language

        Form {
            Section {
                Picker(L10n.text("Automatisch sichern", en: "Back up automatically"), selection: $model.backupSchedule) {
                    ForEach(BackupSchedule.allCases) { Text($0.title).tag($0) }
                }
                Picker(L10n.text("Backups behalten", en: "Keep backups"), selection: $model.backupKeepCount) {
                    ForEach(AppModel.backupKeepChoices, id: \.self) { Text("\($0)").tag($0) }
                }
                LabeledContent(L10n.text("Ordner", en: "Folder")) {
                    HStack {
                        Text(model.backupFolderPath ?? L10n.text("Im Katalog", en: "Inside the catalog"))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                        Button(L10n.text("Wählen …", en: "Choose …")) { model.chooseBackupFolder() }
                        if model.backupFolderPath != nil {
                            Button(L10n.text("Im Katalog", en: "Inside the Catalog")) { model.backupFolderPath = nil }
                        }
                    }
                }
                HStack {
                    Button(L10n.text("Jetzt sichern", en: "Back Up Now")) { model.backUpNow() }
                        .disabled(model.integrityNote?.isRunning == true)
                    Button(L10n.text("Katalog prüfen", en: "Check Catalog")) { model.checkCatalog() }
                        .disabled(model.integrityNote?.isRunning == true)
                    if let note = model.integrityNote {
                        if note.isRunning { ProgressView().controlSize(.small) }
                        Text(note.text)
                            .foregroundStyle(note.isProblem ? .red : .secondary)
                            .lineLimit(2)
                            .help(note.details.isEmpty ? note.text : note.details.joined(separator: "\n"))
                    }
                }
            } header: {
                Text(L10n.text("Katalog-Backups", en: "Catalog backups"))
            } footer: {
                Text(
                    L10n.text(
                        "Ein Backup ist eine Kopie der Katalog-Datenbank: Bewertungen, Stichwörter, Sammlungen und Entwicklungen. Fotos und Vorschauen gehören nicht dazu. Das automatische Backup entsteht beim Beenden. Ein Ordner auf einem anderen Laufwerk schützt auch vor dem Ausfall dieses Laufwerks.",
                        en: "A backup is a copy of the catalog database: ratings, keywords, collections and develop settings. Photos and previews are not part of it. The automatic backup is written when Folio quits. A folder on another drive also protects against losing this drive."))
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section(L10n.text("Vorhandene Backups", en: "Existing backups")) {
                if model.backups.isEmpty {
                    Text(L10n.text("Noch kein Backup", en: "No backup yet"))
                        .foregroundStyle(.secondary)
                }
                ForEach(model.backups.prefix(6)) { backup in
                    LabeledContent(backup.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(L10n.locale))) {
                        HStack(spacing: 12) {
                            Text(backup.bytes.formatted(.byteCount(style: .file).locale(L10n.locale)))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                            Button(L10n.text("Wiederherstellen …", en: "Restore …")) { model.backupPendingRestore = backup }
                                .disabled(model.integrityNote?.isRunning == true)
                        }
                    }
                    .help(backup.url.lastPathComponent)
                }
            }

            Section {
                Toggle(
                    L10n.text("XMP-Sidecars schreiben", en: "Write XMP sidecars"),
                    isOn: Binding(get: { model.sidecars.enabled }, set: { model.setWritesSidecars($0) }))
                if model.sidecars.enabled && model.sidecars.pending > 0 {
                    Button(L10n.text("\(model.sidecars.pending) erneut versuchen",
                                     en: "Retry \(model.sidecars.pending) pending")) {
                        model.sidecars.schedule(after: .zero)
                    }
                    .disabled(model.sidecars.note?.isRunning == true)
                }
            } header: {
                Text(L10n.text("Sidecars", en: "Sidecars"))
            } footer: {
                Text(
                    L10n.text(
                        "Folio schreibt Bewertung, Markierung, Stichwörter, Entwicklung, Titel, Beschreibung und die benannten Personen in eine XMP-Datei neben dem Original (IMG_0001.xmp bei RAWs, sonst IMG_0001.jpg.xmp). Andere Programme können diese Angaben lesen. Folio übernimmt Personen beim Import nur aus passenden Gesichtsregionen. Namen allein reichen etwa nach einem Beschnitt nicht aus. Die Originale selbst werden nie verändert. Ausgeschaltet bleiben vorhandene Sidecars, wie sie sind.",
                        en: "Folio writes rating, flag, keywords, develop settings, title, description and the named people into an XMP file next to the original (IMG_0001.xmp for RAWs, else IMG_0001.jpg.xmp). Other programs read rating, keywords, title, description and people from it, and Folio reimports people only from compatible face regions. Names alone, for example after cropping, are insufficient. The originals themselves are never changed. Switched off, existing sidecars stay as they are."))
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .onAppear { model.refreshBackups() }
        .alert(
            L10n.text("Dieses Backup wiederherstellen?", en: "Restore this backup?"),
            isPresented: $model.backupPendingRestore.isPresent(),
            presenting: model.backupPendingRestore
        ) { backup in
            Button(L10n.text("Wiederherstellen und beenden", en: "Restore and Quit"), role: .destructive) {
                model.restore(backup)
            }
            Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
        } message: { backup in
            Text(
                L10n.text(
                    "Folio wird beendet. Beim nächsten Start gilt der Katalog vom \(backup.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(L10n.locale))). Was seither bewertet, verschlagwortet, entwickelt oder importiert wurde, fehlt dann. Der jetzige Katalog bleibt als Datei bei den Backups liegen.",
                    en: "Folio will quit. At the next start the catalog of \(backup.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(L10n.locale))) is in effect. What was rated, tagged, developed or imported since then will be missing. The present catalog stays as a file with the backups."))
        }
    }
}
