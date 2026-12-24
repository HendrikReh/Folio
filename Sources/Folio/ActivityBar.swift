import AppKit
import FolioCore
import SwiftUI

/// Every producer retains its own status until dismissed. Only one line takes
/// space from the grid, with all actions and selectable details in the popover.
struct ActivityBar: View {
    @Environment(AppModel.self) private var model
    @State private var showing = false

    private struct Entry: Identifiable {
        let id: String
        var note: OutputNote
        var fraction: Double?
        var dismiss: (() -> Void)?
        var cancel: (() -> Void)?
    }

    private var entries: [Entry] {
        var list: [Entry] = []
        if let n = model.outputNote {
            list.append(Entry(id: "output", note: n, dismiss: { model.outputNote = nil },
                              cancel: model.cancelOutputWork))
        }
        if let n = model.sidecars.note { list.append(Entry(id: "xmp", note: n)) }
        if let p = model.trashStatus {
            list.append(Entry(id: "trash", note: OutputNote(text: p.summary, isProblem: !p.failures.isEmpty,
                isRunning: model.isTrashing, details: p.failures), fraction: p.fraction, dismiss: model.dismissCleanupStatus))
        }
        if let n = model.cleanupNote {
            list.append(Entry(id: "duplicates", note: OutputNote(text: n, isProblem: !model.duplicateReview.isEmpty,
                isRunning: model.checkingDuplicates, details: model.duplicateReview), dismiss: model.dismissCleanupStatus))
        }
        if let p = model.importProgress {
            list.append(Entry(id: "import", note: OutputNote(text: p.summary, isProblem: p.failed > 0,
                isRunning: model.isImporting, details: p.failures), fraction: p.fraction, dismiss: model.dismissImport))
        }
        if let p = model.previewProgress {
            list.append(Entry(id: "previews", note: OutputNote(text: p.summary,
                isProblem: p.failed + p.offline > 0 || p.stop != nil, isRunning: model.isMakingPreviews,
                details: p.failures), fraction: p.fraction, dismiss: model.dismissPreviewStatus, cancel: model.stopPreviewWork))
        }
        if let n = model.externalNote {
            list.append(Entry(id: "external", note: n, dismiss: model.dismissExternalNote))
        }
        if let n = model.editing.note {
            list.append(Entry(id: "editing", note: n, dismiss: { model.editing.note = nil }, cancel: model.editing.cancel))
        }
        if model.handoffs.waiting > 0 {
            let count = model.handoffs.waiting
            list.append(Entry(id: "waiting", note: OutputNote(text: L10n.text(
                "Warte auf \(count) externe Ergebnisse", en: "Waiting for external results (\(count))"),
                isRunning: model.isCollecting)))
        }
        if let n = model.editNote {
            list.append(Entry(id: "edits", note: n, dismiss: { model.editNote = nil }))
        }
        if model.isAnalysing, let p = model.analysisProgress {
            list.append(Entry(id: "analysis", note: OutputNote(text: p.summary, isRunning: true), fraction: p.fraction))
        } else if let n = model.insightNote {
            list.append(Entry(id: "analysis", note: OutputNote(text: n), dismiss: { model.insightNote = nil }))
        }
        return list
    }

    var body: some View {
        let jobs = entries
        if let first = jobs.first(where: { $0.note.isRunning }) ?? jobs.first(where: { $0.note.isProblem }) ?? jobs.first {
            HStack {
                progress(first)
                Text(first.note.text).lineLimit(1).monospacedDigit()
                Spacer()
                if first.note.isRunning, let cancel = first.cancel {
                    Button(L10n.text("Abbrechen", en: "Cancel"), action: cancel)
                }
                Button {
                    showing.toggle()
                } label: {
                    Label(L10n.text("Aktivität (\(jobs.count))", en: "Activity (\(jobs.count))"),
                          systemImage: jobs.contains { $0.note.isProblem } ? "exclamationmark.triangle" : "list.bullet")
                }
                .popover(isPresented: $showing, arrowEdge: .top) {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            ForEach(jobs) { entry in
                                Text(entry.note.text).font(.headline).textSelection(.enabled)
                                ForEach(entry.note.details.indices, id: \.self) { i in
                                    Text(entry.note.details[i]).textSelection(.enabled)
                                }
                                actions(entry)
                                Divider()
                            }
                        }.padding()
                    }
                    .frame(width: 420, height: 320)
                }
            }
            .font(.callout)
            .controlSize(.small)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(.bar)
        }
    }

    @ViewBuilder private func progress(_ entry: Entry) -> some View {
        if entry.note.isRunning {
            if let value = entry.fraction { ProgressView(value: value).frame(width: 100) }
            else { ProgressView() }
        } else {
            Image(systemName: entry.note.isProblem ? "exclamationmark.triangle" : "checkmark.circle")
        }
    }

    private func actions(_ entry: Entry) -> some View {
        HStack {
            if entry.id == "waiting" {
                Button(L10n.text("Jetzt abholen", en: "Collect Now")) { model.collectExternalResults() }
                    .disabled(model.isCollecting)
                Button(L10n.text("Nicht mehr warten", en: "Stop Waiting")) { model.stopWaitingForResults() }
            }
            if entry.id == "xmp" && !entry.note.isRunning {
                Button(L10n.text("Erneut versuchen", en: "Retry")) { model.sidecars.schedule(after: .zero) }
            }
            if let folder = entry.note.folder {
                Button(L10n.text("Im Finder zeigen", en: "Show in Finder")) {
                    NSWorkspace.shared.activateFileViewerSelecting([folder])
                }
            }
            if entry.note.isRunning {
                if let cancel = entry.cancel { Button(L10n.text("Abbrechen", en: "Cancel"), action: cancel) }
            } else if let dismiss = entry.dismiss {
                Button(L10n.text("Meldung schließen", en: "Dismiss"), action: dismiss)
            }
        }
    }
}
