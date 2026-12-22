import FolioCore
import Testing

@testable import FolioImport

/// Here and not beside the importer: the test changes the language of the process.
extension WindowTests {
    @Test func summariesNameTheErrorsInBothLanguages() {
        let language = L10n.language
        defer { L10n.language = language }

        func summaries(_ count: Int) -> [String] {
            var errors = BatchErrors()
            for _ in 0..<count { errors.add("x") }
            var sidecars = SidecarWriteResult(), edits = EditRenderResult(), imported = ImportProgress()
            var exported = ExportResult(), previews = PreviewProgress(), thumbnails = ThumbnailRebuildResult()
            var smart = SmartPreviewResult(), collected = CollectResult()
            sidecars.errors = errors
            edits.errors = errors
            imported.errors = errors
            imported.discovered = count
            imported.isScanning = false
            exported.errors = errors
            previews.errors = errors
            previews.isFinished = true
            thumbnails.errors = errors
            thumbnails.isFinished = true
            smart.errors = errors
            collected.errors = errors
            return [
                sidecars.summary, edits.summary, imported.summary, exported.summary, previews.summary,
                thumbnails.summary, smart.summary, collected.summary,
            ]
        }

        L10n.language = .german
        #expect(
            summaries(2) == [
                "0 Sidecars geschrieben · 2 Fehler", "2 Fehler", "2 von 2 · 0 neu · 2 Fehler",
                "0 Fotos exportiert · 2 Fehler", "2 Fehler", "2 Fehler", "0 Smart-Vorschauen erstellt · 2 Fehler",
                "0 Ergebnisse abgeholt · 2 Fehler",
            ])
        L10n.language = .english
        #expect(
            summaries(1) == [
                "0 sidecars written · 1 error", "1 error", "1 of 1 · 0 new · 1 error", "0 photos exported · 1 error",
                "1 error", "1 error", "0 smart previews made · 1 error", "0 results collected · 1 error",
            ])
        #expect(
            summaries(0) == [
                "0 sidecars written", "", "0 of 0 · 0 new", "0 photos exported", "Previews made for 0 photos",
                "Thumbnails made again for 0 photos", "0 smart previews made", "0 results collected",
            ])
        #expect(summaries(2).allSatisfy { $0.hasSuffix("2 errors") })
    }
}
