import FolioCore
import SwiftUI

/// The settings window (⌘,), in three tabs: the general settings, the external
/// developers, and backups and sidecars.
struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        // Reading the language here makes the texts follow the choice at once.
        let _ = model.language

        TabView {
            GeneralSettings()
                .tabItem { Label(L10n.text("Allgemein", en: "General"), systemImage: "gearshape") }
            ExternalDevelopersSettings()
                .tabItem {
                    Label(
                        L10n.text("Externe Entwickler", en: "External Developers"),
                        systemImage: "arrow.up.forward.app")
                }
            SafetySettings()
                .tabItem {
                    Label(L10n.text("Sichern", en: "Safekeeping"), systemImage: "lock.shield")
                }
        }
        .frame(width: 580, height: 700)
    }
}

/// The language, which previews an import makes, and how much room the preview cache
/// may take.
private struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    @State private var showsSmartClear = false

    var body: some View {
        @Bindable var model = model
        let _ = model.language

        Form {
            Section {
                Picker(L10n.text("Sprache", en: "Language"), selection: $model.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
                .pickerStyle(.radioGroup)
            }

            Section {
                Picker(
                    L10n.text("Beim Import erstellen", en: "Make on import"),
                    selection: $model.importPreviewLevel
                ) {
                    Text(L10n.text("Nur Miniaturen", en: "Thumbnails only")).tag(PreviewLevel.thumbnail)
                    Text(L10n.text("Standard", en: "Standard")).tag(PreviewLevel.standard)
                    Text(L10n.text("Standard und 1:1", en: "Standard and 1:1")).tag(PreviewLevel.full)
                }
                .pickerStyle(.segmented)
                Picker(
                    L10n.text("Platz für Standard-Vorschauen", en: "Room for standard previews"),
                    selection: $model.standardPreviewLimitGB
                ) {
                    ForEach(AppModel.standardPreviewLimitChoices, id: \.self) { gigabytes in
                        Text("\(gigabytes) GB").tag(gigabytes)
                    }
                }
                Picker(
                    L10n.text("1:1-Vorschauen behalten", en: "Keep 1:1 previews"),
                    selection: $model.fullPreviewDays
                ) {
                    ForEach(AppModel.fullPreviewDayChoices, id: \.self) { days in
                        Text(Texts.dayCount(days)).tag(days)
                    }
                }
                .pickerStyle(.segmented)
                // The segments keep the labels they were built with as long as the
                // choices stay the same, so a new language needs a new control.
                .id(model.language)
            } header: {
                Text(L10n.text("Vorschauen", en: "Previews"))
            } footer: {
                Text(
                    L10n.text(
                        "Miniaturen entstehen bei jedem Import. Größere Vorschauen folgen danach im Hintergrund, sonst beim Öffnen in der Lupe. Ist der Platz für Standard-Vorschauen voll, gehen die am längsten nicht angesehenen. 1:1-Vorschauen bleiben so lange nach dem letzten Ansehen.",
                        en: "Thumbnails are made by every import. Larger previews follow in the background, or else when a photo is opened in the loupe. When the room for standard previews is full, the ones not viewed for longest go. 1:1 previews stay this long after they were last viewed."
                    )
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section {
                Toggle(
                    L10n.text("Fotos analysieren", en: "Analyse photos"),
                    isOn: Binding(get: { model.analysisEnabled }, set: { model.setAnalysisEnabled($0) }))
                if model.analysisEnabled {
                    LabeledContent(L10n.text("Stand", en: "Progress")) {
                        HStack(spacing: 12) {
                            Text(model.analysisStateText)
                                .monospacedDigit()
                            Button(L10n.text("Neu analysieren", en: "Analyse Again")) { model.analyseAgain() }
                                .disabled(model.isAnalysing)
                        }
                    }
                }
            } header: {
                Text(L10n.text("Bildanalyse", en: "Image analysis"))
            } footer: {
                Text(
                    L10n.text(
                        "Folio sieht sich die Miniatur jedes Fotos einmal an und merkt sich, wie es aussieht und ob Gesichter darauf sind. Damit arbeiten „Ähnliche Fotos zeigen“ und der Filter „Personen“. Alles geschieht auf diesem Mac, nichts wird übertragen.",
                        en: "Folio looks at the thumbnail of every photo once and remembers what it looks like and whether there are faces on it. “Show Similar Photos” and the People filter work with that. Everything happens on this Mac; nothing is sent anywhere."
                    )
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section(L10n.text("Belegter Speicherplatz", en: "Disk space used")) {
                ForEach(PreviewLevel.allCases, id: \.self) { level in
                    LabeledContent(Texts.title(for: level)) {
                        HStack(spacing: 12) {
                            Text(usageText(for: level))
                                .monospacedDigit()
                            if level != .thumbnail {
                                Button(L10n.text("Leeren …", en: "Empty …")) {
                                    model.previewLevelPendingClear = level
                                }
                                .disabled((model.previewUsage[level]?.fileCount ?? 0) == 0)
                                .accessibilityLabel(
                                    L10n.text(
                                        "\(Texts.title(for: level)) leeren",
                                        en: "Empty the \(Texts.title(for: level).lowercased())")
                                )
                            }
                        }
                    }
                }
                LabeledContent(L10n.text("Smart-Vorschauen", en: "Smart previews")) {
                    HStack(spacing: 12) {
                        Text(model.smartPreviewUsage.map(Texts.usage) ?? "…")
                            .monospacedDigit()
                        Button(L10n.text("Leeren …", en: "Empty …")) { showsSmartClear = true }
                            .disabled((model.smartPreviewUsage?.fileCount ?? 0) == 0)
                            .accessibilityLabel(L10n.text("Smart-Vorschauen leeren", en: "Empty the smart previews"))
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            model.tidyPreviews()
            model.measureSmartPreviews()
            model.refreshAnalysisState()
        }
        .alert(L10n.text("Smart-Vorschauen leeren?", en: "Empty the smart previews?"), isPresented: $showsSmartClear) {
            Button(L10n.text("Leeren", en: "Empty"), role: .destructive) { model.clearSmartPreviews() }
            Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
        } message: {
            Text(
                L10n.text(
                    "Ohne Smart-Vorschau lässt sich ein Foto nur entwickeln und exportieren, wenn sein Laufwerk angeschlossen ist. Die Originale bleiben.",
                    en: "Without a smart preview a photo can only be developed and exported while its volume is connected. The originals stay."
                )
            )
        }
        .alert(
            L10n.text(
                "\(Texts.title(for: model.previewLevelPendingClear ?? .standard)) leeren?",
                en: "Empty the \(Texts.title(for: model.previewLevelPendingClear ?? .standard).lowercased())?"
            ),
            isPresented: Binding(
                get: { model.previewLevelPendingClear != nil },
                set: { if !$0 { model.previewLevelPendingClear = nil } }
            ),
            presenting: model.previewLevelPendingClear
        ) { level in
            Button(L10n.text("Leeren", en: "Empty"), role: .destructive) { model.clearPreviews(level) }
            Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
        } message: { level in
            Text(
                L10n.text(
                    "\(usageText(for: level)) werden gelöscht. Originale und Miniaturen bleiben. Die Vorschauen entstehen neu, wenn ein Foto in der Lupe geöffnet wird oder über das Menü „Foto“.",
                    en: "\(usageText(for: level)) will be deleted. Originals and thumbnails stay. The previews are made again when a photo is opened in the loupe, or from the Photo menu."
                )
            )
        }
    }

    /// E.g. „1.204 Dateien · 812 MB“.
    private func usageText(for level: PreviewLevel) -> String {
        guard let usage = model.previewUsage[level] else { return "…" }
        let count = usage.fileCount.formatted(.number.locale(L10n.locale))
        let files = L10n.text(
            usage.fileCount == 1 ? "1 Datei" : "\(count) Dateien",
            en: usage.fileCount == 1 ? "1 file" : "\(count) files"
        )
        let size = usage.bytes.formatted(.byteCount(style: .file).locale(L10n.locale))
        return "\(files) · \(size)"
    }
}
