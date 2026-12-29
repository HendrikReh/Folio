import FolioCatalog
import FolioCore
import FolioImport
import SwiftUI

/// The sidebar's entries for cleaning up: every rejected photo of the catalog, every photo
/// whose file is in the catalog more than once and, if there are any, those whose file is
/// damaged.
struct CleanupRows: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Label(Texts.title(for: .rejected), systemImage: "xmark.circle")
            .countBadge(model.cleanup.rejectedCount)
            .help(
                L10n.text(
                    "Alle abgelehnten Fotos des Katalogs, zum Sichten vor dem Ausschließen",
                    en: "Every rejected photo of the catalog, to look through before excluding them"
                )
            )
            .tag(SidebarSelection.rejected)
            .listRowSeparator(.hidden)
        Label(L10n.text("Duplikate", en: "Duplicates"), systemImage: "square.on.square")
            .countBadge(model.cleanup.duplicateCount)
            .help(
                L10n.text(
                    "Fotos, deren Datei mehrfach im Katalog liegt",
                    en: "Photos whose file is in the catalog more than once"
                )
            )
            .tag(SidebarSelection.duplicates)
            .listRowSeparator(.hidden)
        if model.cleanup.damagedCount > 0 || model.selection == .damaged {
            Label(Texts.damagedFiles, systemImage: "exclamationmark.triangle")
                .countBadge(model.cleanup.damagedCount)
                .help(
                    L10n.text(
                        "Fotos, deren Datei unvollständig ist oder beschädigte RAW-Daten hat",
                        en: "Photos whose file is incomplete or has damaged RAW data"
                    )
                )
                .tag(SidebarSelection.damaged)
                .listRowSeparator(.hidden)
        }
    }
}

/// The bar above the filters while one of the clean-up entries is selected. It says
/// what the grid shows and holds the one command that goes with it.
struct CleanupBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        switch model.selection {
        case .rejected:
            bar(
                icon: "xmark.circle",
                text: L10n.text(
                    "Abgelehnte Fotos aus dem ganzen Katalog. U nimmt eine Ablehnung zurück.",
                    en: "Rejected photos from the whole catalog. U takes a rejection back."
                )
            ) {
                if model.cleanup.excludedCount > 0 {
                    Button(Texts.addExcluded) { model.showsAddExcludedConfirmation = true }
                        .disabled(!model.canAddExcluded)
                }
                Button(
                    model.items.isEmpty
                        ? L10n.text("Aus dem Katalog ausschließen …", en: "Exclude from the Catalog …")
                        : L10n.text(
                            "\(Texts.photoCount(model.items.count)) aus dem Katalog ausschließen …",
                            en: "Exclude \(Texts.photoCount(model.items.count)) from the Catalog …"
                        )
                ) {
                    model.askToExcludeRejected()
                }
                .disabled(!model.canExcludeRejected)
            }
        case .duplicates:
            bar(icon: "square.on.square", text: duplicatesText) {
                Button(L10n.text("Überzählige ablehnen …", en: "Reject Surplus Copies …")) {
                    model.showsSurplusConfirmation = true
                }
                .disabled(model.cleanup.surplusCount == 0 || model.checkingDuplicates)
                .help(
                    L10n.text(
                        "Vergleicht zuerst die ganzen Dateien. Verschiedene bleiben stehen.",
                        en: "Compares the whole files first. Different ones stay."))
            }
        case .damaged:
            bar(
                icon: "exclamationmark.triangle",
                text: L10n.text(
                    "Hole diese Dateien aus einem Backup. Zu sehen ist oft nur noch ihre Vorschau.",
                    en: "Get these files back from a backup. What you see is often only their preview."
                )
            ) {
                Button(L10n.text("Erneut prüfen", en: "Check Again")) { model.checkOriginals() }
                    .disabled(model.items.isEmpty || model.isWorkingOnOutput)
            }
        default:
            EmptyView()
        }
    }

    private var duplicatesText: String {
        let summary = model.cleanup
        guard summary.duplicateGroupCount > 0 else {
            return L10n.text("Mögliche Duplikate.", en: "Possible duplicates.")
        }
        let found = Texts.duplicateGroups(files: summary.duplicateCount, groups: summary.duplicateGroupCount)
        return summary.surplusCount == 0
            ? L10n.text(
                "\(found). Alle überzähligen Kopien sind abgelehnt.",
                en: "\(found). Every surplus copy is rejected.")
            : L10n.text(
                "\(found): Größe, Anfang und Ende gleich.",
                en: "\(found): same size, start and end.")
    }

    private func bar(icon: String, text: String, @ViewBuilder action: () -> some View) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
            Text(text)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .help(text)
            Spacer()
            action()
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.quaternary.opacity(0.5))
    }
}

extension View {
    /// The questions asked before cleaning up changes anything.
    func cleanupAlerts() -> some View {
        modifier(CleanupAlerts())
    }
}

private struct CleanupAlerts: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        @Bindable var model = model
        let count = model.photosPendingExclusion?.count ?? 0
        let excludedCount = model.cleanup.excludedCount
        let summary = model.cleanup

        content
            .alert(
                L10n.text(
                    "\(Texts.photoCount(count)) aus dem Katalog ausschließen?",
                    en: "Exclude \(Texts.photoCount(count)) from the catalog?"
                ),
                isPresented: $model.photosPendingExclusion.isPresent(),
                presenting: model.photosPendingExclusion
            ) { ids in
                Button(L10n.text("Ausschließen", en: "Exclude"), role: .destructive) {
                    model.excludeRejected(ids)
                }
                Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
            } message: { _ in
                Text(
                    L10n.text(
                        "Die Dateien bleiben unverändert auf dem Laufwerk. Aus dem Katalog verschwinden die Fotos samt Bewertungen, Stichwörtern, Sammlungen und Entwicklungen. Auch wenn du ihren Ordner erneut hinzufügst, bleiben sie draußen. „Ausgeschlossene wieder hinzufügen …“ holt sie zurück, aber nur mit dem, was in den Dateien und ihren XMP-Dateien steht.",
                        en: "The files stay on the drive unchanged. The photos leave the catalog with their ratings, keywords, collections and edits. They stay out even if you add their folder again. “Add Excluded Photos Again …” brings them back, but only with what their files and XMP files say."
                    )
                )
            }
            .background {
                Color.clear
                    .alert(
                        L10n.text(
                            "\(Texts.photoCount(excludedCount)) wieder hinzufügen?",
                            en: "Add \(Texts.photoCount(excludedCount)) again?"
                        ),
                        isPresented: $model.showsAddExcludedConfirmation
                    ) {
                        Button(L10n.text("Hinzufügen", en: "Add")) { model.addExcluded() }
                        Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
                    } message: {
                        Text(
                            L10n.text(
                                "Folio liest alle ausgeschlossenen Fotos neu ein. Was du ihnen vorher nur in Folio gegeben hast, kommt nicht zurück. Fotos auf nicht angeschlossenen Laufwerken bleiben ausgeschlossen.",
                                en: "Folio reads all excluded photos in again. What you had given them only in Folio does not come back. Photos on volumes that are not connected stay excluded."
                            )
                        )
                    }
            }
            .background {
                Color.clear
                    .alert(
                        L10n.text("Überzählige Kopien ablehnen?", en: "Reject surplus copies?"),
                        isPresented: $model.showsSurplusConfirmation
                    ) {
                        Button(L10n.text("Ablehnen", en: "Reject")) { model.rejectSurplusDuplicates() }
                        Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
                    } message: {
                        let found = Texts.duplicateGroups(
                            files: summary.duplicateCount, groups: summary.duplicateGroupCount)
                        let copies = Texts.photoCount(summary.surplusCount)
                        Text(
                            L10n.text(
                                "\(found). Folio vergleicht zuerst die ganzen Dateien. Höchstens \(copies) werden abgelehnt. Gruppen mit fehlenden oder verschiedenen Dateien, Texten, Entwicklungen oder Personen bleiben zur Prüfung erhalten. Es bleibt die Kopie mit Markierung, bester Bewertung oder den meisten Stichwörtern, sonst die zuerst importierte. Sie übernimmt Stichwörter, Sammlungen und Bewertung der anderen. Gelöscht wird dabei nichts.",
                                en: "\(found). Folio compares the whole files first. Up to \(copies) will be rejected. Groups with missing or different files, captions, edits or people stay for review. The copy that stays is the one that is picked, rated best or has the most keywords, else the one imported first. It takes over the keywords, collections and rating of the others. Nothing is deleted."
                            )
                        )
                    }
            }
    }
}
