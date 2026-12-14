import FolioCore
import FolioImport
import SwiftUI

/// The line at the bottom of the window while previews are made in the background, and
/// the result once the run is over.
struct PreviewStatusBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let progress = model.previewProgress {
            HStack(spacing: 12) {
                if model.isMakingPreviews {
                    ProgressView(value: progress.fraction)
                        .frame(width: 160)
                } else {
                    Image(systemName: hasProblem(progress) ? "exclamationmark.triangle" : "checkmark.circle")
                }
                Text(progress.summary)
                    .font(.callout)
                    .monospacedDigit()
                    .lineLimit(1)
                    .help(progress.failures.isEmpty ? progress.summary : progress.failures.joined(separator: "\n"))
                Spacer()
                if model.isMakingPreviews {
                    Button(L10n.text("Abbrechen", en: "Cancel")) { model.stopPreviewWork() }
                        .controlSize(.small)
                        .help(
                            L10n.text(
                                "Keine weiteren Vorschauen erstellen. Was fertig ist, bleibt.",
                                en: "Make no more previews. What is done stays."
                            )
                        )
                } else {
                    Button {
                        model.dismissPreviewStatus()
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

    private func hasProblem(_ progress: PreviewProgress) -> Bool {
        progress.failed + progress.offline > 0 || progress.stop != nil
    }
}

extension View {
    /// The question asked before previews are made for a great many photos.
    func previewAlerts() -> some View {
        modifier(PreviewAlerts())
    }
}

private struct PreviewAlerts: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        // In a background of its own: a view shows only one of the alerts attached to it.
        content.background {
            Color.clear
                .alert(
                    title,
                    isPresented: Binding(
                        get: { model.previewsPendingConfirmation != nil },
                        set: { if !$0 { model.previewsPendingConfirmation = nil } }
                    ),
                    presenting: model.previewsPendingConfirmation
                ) { order in
                    Button(
                        order.level == .thumbnail
                            ? L10n.text("Neu erstellen", en: "Make Again") : L10n.text("Erstellen", en: "Make")
                    ) { model.makePreviews(order) }
                    Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
                } message: { order in
                    Text(message(for: order))
                }
        }
    }

    private var title: String {
        guard let order = model.previewsPendingConfirmation else { return "" }
        let photos = Texts.photoCount(order.assetIds.count)
        return switch order.level {
        case .full: L10n.text("1:1-Vorschauen für \(photos) erstellen?", en: "Make 1:1 previews for \(photos)?")
        case .standard:
            L10n.text("Standard-Vorschauen für \(photos) erstellen?", en: "Make standard previews for \(photos)?")
        case .thumbnail:
            L10n.text("Miniaturen für \(photos) neu erstellen?", en: "Make the thumbnails of \(photos) again?")
        }
    }

    private func message(for order: PreviewOrder) -> String {
        var parts: [String] = []
        if order.isWholeView {
            parts.append(
                L10n.text(
                    "Es ist kein Foto ausgewählt, deshalb sind alle gezeigten Fotos gemeint.",
                    en: "No photo is selected, so this means every photo shown."
                )
            )
        }
        guard order.level != .thumbnail else {
            parts.append(
                L10n.text(
                    "Folio liest dazu jedes Original noch einmal; die Originale selbst bleiben unverändert. Fotos, deren Laufwerk nicht angeschlossen ist, behalten ihre Miniatur. Die Arbeit läuft im Hintergrund und lässt sich abbrechen.",
                    en: "Folio reads every original once more for this; the originals themselves stay as they are. Photos whose volume is not connected keep their thumbnail. The work runs in the background and can be cancelled."
                )
            )
            return parts.joined(separator: " ")
        }
        parts.append(
            L10n.text(
                "Vorhandene Vorschauen bleiben. Die Arbeit läuft im Hintergrund und lässt sich abbrechen.",
                en: "Existing previews are kept. The work runs in the background and can be cancelled."
            )
        )
        if order.level == .full {
            let days = Texts.dayCount(model.fullPreviewDays)
            parts.append(
                L10n.text(
                    "1:1-Vorschauen brauchen mehrere Megabyte je Foto. Sie werden gelöscht, wenn sie \(days) nicht angesehen wurden.",
                    en: "1:1 previews take several megabytes per photo. They are deleted once they have not been viewed for \(days)."
                )
            )
        }
        return parts.joined(separator: " ")
    }
}
