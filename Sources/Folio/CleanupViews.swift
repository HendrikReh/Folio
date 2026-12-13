import FolioCatalog
import FolioCore
import FolioImport
import SwiftUI

/// The sidebar's two entries for cleaning up: every rejected photo of the catalog, and
/// every photo whose file is in the catalog more than once.
struct CleanupRows: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Label(Texts.title(for: .rejected), systemImage: "xmark.circle")
            .badge(model.cleanup.rejectedCount)
            .help(
                L10n.text(
                    "Alle abgelehnten Fotos des Katalogs, zum Sichten vor dem Papierkorb",
                    en: "Every rejected photo of the catalog, to look through before the Trash"
                )
            )
            .tag(SidebarSelection.rejected)
        Label(L10n.text("Duplikate", en: "Duplicates"), systemImage: "square.on.square")
            .badge(model.cleanup.duplicateCount)
            .help(
                L10n.text(
                    "Fotos, deren Datei mehrfach im Katalog liegt",
                    en: "Photos whose file is in the catalog more than once"
                )
            )
            .tag(SidebarSelection.duplicates)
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
                icon: "trash",
                text: L10n.text(
                    "Abgelehnte Fotos aus dem ganzen Katalog. U nimmt eine Ablehnung zurück.",
                    en: "Rejected photos from the whole catalog. U takes a rejection back."
                )
            ) {
                Button(
                    model.items.isEmpty
                        ? L10n.text("In den Papierkorb legen …", en: "Move to the Trash …")
                        : L10n.text(
                            "\(Texts.photoCount(model.items.count)) in den Papierkorb legen …",
                            en: "Move \(Texts.photoCount(model.items.count)) to the Trash …"
                        )
                ) {
                    model.askToTrashRejected()
                }
                .disabled(!model.canTrashRejected)
            }
        case .duplicates:
            bar(icon: "square.on.square", text: duplicatesText) {
                Button(L10n.text("Überzählige ablehnen …", en: "Reject Surplus Copies …")) {
                    model.showsSurplusConfirmation = true
                }
                .disabled(model.cleanup.surplusCount == 0)
            }
        default:
            EmptyView()
        }
    }

    private var duplicatesText: String {
        let summary = model.cleanup
        guard summary.duplicateGroupCount > 0 else {
            return L10n.text("Dateien mit gleichem Inhalt.", en: "Files with the same content.")
        }
        let found = Texts.duplicateGroups(files: summary.duplicateCount, groups: summary.duplicateGroupCount)
        return summary.surplusCount == 0
            ? L10n.text(
                "\(found). Alle überzähligen Kopien sind abgelehnt.",
                en: "\(found). Every surplus copy is rejected.")
            : "\(found)."
    }

    private func bar(icon: String, text: String, @ViewBuilder action: () -> some View) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
            Text(text)
                .foregroundStyle(.secondary)
                .lineLimit(1)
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

/// The line at the bottom that follows the way to the Trash and keeps its outcome.
struct CleanupStatusBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let status = model.trashStatus {
            row(
                text: status.summary,
                icon: status.failed + status.offline > 0 ? "exclamationmark.triangle" : "checkmark.circle",
                fraction: model.isTrashing ? status.fraction : nil
            )
        } else if let note = model.cleanupNote {
            row(text: note, icon: "checkmark.circle", fraction: nil)
        }
    }

    private func row(text: String, icon: String, fraction: Double?) -> some View {
        HStack(spacing: 12) {
            if let fraction {
                ProgressView(value: fraction)
                    .frame(width: 160)
            } else {
                Image(systemName: icon)
            }
            Text(text)
                .font(.callout)
                .monospacedDigit()
                .lineLimit(1)
            Spacer()
            if fraction == nil {
                Button {
                    model.dismissCleanupStatus()
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .help(L10n.text("Meldung schließen", en: "Dismiss"))
                .accessibilityLabel(L10n.text("Meldung schließen", en: "Dismiss"))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
    }
}

extension View {
    /// The two questions asked before cleaning up changes anything.
    func cleanupAlerts() -> some View {
        modifier(CleanupAlerts())
    }
}

private struct CleanupAlerts: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        let trashCount = model.photosPendingTrash?.count ?? 0
        let summary = model.cleanup

        content
            .alert(
                L10n.text(
                    "\(Texts.photoCount(trashCount)) in den Papierkorb legen?",
                    en: "Move \(Texts.photoCount(trashCount)) to the Trash?"
                ),
                isPresented: Binding(
                    get: { model.photosPendingTrash != nil },
                    set: { if !$0 { model.photosPendingTrash = nil } }
                ),
                presenting: model.photosPendingTrash
            ) { ids in
                Button(L10n.text("In den Papierkorb legen", en: "Move to Trash"), role: .destructive) {
                    model.trashRejected(ids)
                }
                Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
            } message: { _ in
                Text(
                    L10n.text(
                        "Die Originaldateien und ihre XMP-Begleitdateien kommen in den Papierkorb von macOS, die Fotos verschwinden aus dem Katalog. Im Finder lassen sich die Dateien zurücklegen. In den Katalog kommen sie nur durch erneutes Hinzufügen zurück, ohne Bewertungen, Stichwörter und Sammlungen.",
                        en: "The original files and their XMP sidecars go to the macOS Trash, and the photos leave the catalog. The Finder can put the files back. They only return to the catalog by adding them again, without ratings, keywords and collections."
                    )
                )
            }
            .background {
                Color.clear
                    .alert(
                        L10n.text("Überzählige Kopien ablehnen?", en: "Reject surplus copies?"),
                        isPresented: Binding(
                            get: { model.showsSurplusConfirmation },
                            set: { model.showsSurplusConfirmation = $0 }
                        )
                    ) {
                        Button(L10n.text("Ablehnen", en: "Reject")) { model.rejectSurplusDuplicates() }
                        Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
                    } message: {
                        let found = Texts.duplicateGroups(
                            files: summary.duplicateCount, groups: summary.duplicateGroupCount)
                        let copies = Texts.photoCount(summary.surplusCount)
                        Text(
                            L10n.text(
                                "\(found). Aus jeder Gruppe bleibt eine Kopie, \(copies) werden als abgelehnt markiert. Es bleibt die Kopie mit Markierung, bester Bewertung oder den meisten Stichwörtern, sonst die zuerst importierte. Sie übernimmt Stichwörter, Sammlungen und Bewertung der anderen. Gelöscht wird dabei nichts.",
                                en: "\(found). One copy of each group stays, \(copies) will be flagged as rejected. The copy that stays is the one that is picked, rated best or has the most keywords, else the one imported first. It takes over the keywords, collections and rating of the others. Nothing is deleted."
                            )
                        )
                    }
            }
    }
}
