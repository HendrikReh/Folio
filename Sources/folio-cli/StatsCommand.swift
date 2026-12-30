import ArgumentParser
import FolioCatalog
import FolioCore
import Foundation

struct StatsCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "stats",
        abstract: L10n.text("Kennzahlen des Katalogs anzeigen.", en: "Show the catalog's key figures.")
    )

    @OptionGroup var options: CatalogOptions

    func run() async throws {
        let catalog = try options.inspect()
        let (stats, cleanup, edited) = try await catalog.dbPool.read { db in
            (try CatalogStats.fetch(db), try CleanupSummary.fetch(db), try Edit.editedCount(db))
        }
        print("\(L10n.text("Katalog: ", en: "Catalog: ")) \(catalog.url.path)")
        print("Volumes:  \(stats.volumes)")
        print("\(L10n.text("Ordner:  ", en: "Folders: ")) \(stats.folders)")
        print("\(L10n.text("Fotos:   ", en: "Photos:  ")) \(stats.assets)")
        print("\(L10n.text("Abgelehnt:", en: "Rejected:")) \(cleanup.rejectedCount)")
        print("\(L10n.text("Ausgeschlossen:", en: "Excluded:")) \(cleanup.excludedCount)")
        print(
            L10n.text(
                "Duplikate: \(cleanup.duplicateCount) Dateien in \(cleanup.duplicateGroupCount) Gruppen",
                en: "Duplicates: \(cleanup.duplicateCount) files in \(cleanup.duplicateGroupCount) groups"
            )
        )
        print("\(L10n.text("Beschädigte Dateien:", en: "Damaged files:")) \(cleanup.damagedCount)")
        print("\(L10n.text("Entwickelt:", en: "Developed:")) \(edited)")
        print(L10n.text("Vorschauen:", en: "Previews:"))
        for level in PreviewLevel.allCases {
            let usage = catalog.previews.usage(of: level)
            let name =
                switch level {
                case .thumbnail: L10n.text("Miniaturen", en: "Thumbnails")
                case .standard: L10n.text("Standard", en: "Standard")
                case .full: "1:1"
                }
            let size = usage.bytes.formatted(.byteCount(style: .file).locale(L10n.locale))
            print("  \(name): \(usage.fileCount) · \(size)")
        }
        let smart = catalog.previews.smartUsage()
        print(
            "  \(L10n.text("Smart-Vorschauen", en: "Smart previews")): \(smart.fileCount) · \(smart.bytes.formatted(.byteCount(style: .file).locale(L10n.locale)))"
        )
        try await SidecarsCommand.printStatus(catalog)
        let backups = CatalogBackup.list(in: CatalogBackup.directory(of: catalog.url), for: catalog.url)
        print(L10n.text("Backups: \(backups.count)", en: "Backups: \(backups.count)"))
        let (analysed, places, faces, people) = try await catalog.dbPool.read { db in
            (
                try PhotoAnalysis.analysedCount(db),
                try ExifRecord.withPlaceCount(db),
                try People.faceCount(db),
                try People.count(db)
            )
        }
        print("\(L10n.text("Analysiert:", en: "Analysed:")) \(analysed)")
        print(L10n.text("Gesichter: \(faces), Personen: \(people)", en: "Faces: \(faces), people: \(people)"))
        print("\(L10n.text("Mit Ort:", en: "With a place:")) \(places)")
        print(L10n.text("Kameras:", en: "Cameras:"))
        for camera in stats.cameras {
            let model = camera.model ?? L10n.text("unbekannt", en: "unknown")
            print("  \(model): \(camera.count)")
        }
    }
}
