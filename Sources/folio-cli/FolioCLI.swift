import ArgumentParser
import FolioCatalog
import FolioCore
import FolioImport
import Foundation

@main
struct FolioCLI: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "folio-cli",
        abstract: L10n.text(
            "Folio-Katalog von der Kommandozeile füllen und prüfen.",
            en: "Fill and inspect a Folio catalog from the command line."
        ),
        subcommands: [ImportCommand.self, StatsCommand.self]
    )
}

struct CatalogOptions: ParsableArguments {
    @Option(name: .shortAndLong, help: ArgumentHelp(L10n.text("Pfad zum .folio-Katalog.", en: "Path to the .folio catalog.")))
    var catalog: String = Catalog.defaultURL.path

    func open() throws -> Catalog {
        try Catalog(url: URL(filePath: (catalog as NSString).expandingTildeInPath))
    }
}

struct ImportCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "import",
        abstract: L10n.text(
            "Ordner rekursiv zum Katalog hinzufügen (Originale bleiben am Ort).",
            en: "Add a folder and its subfolders to the catalog (originals stay where they are)."
        )
    )

    @OptionGroup var options: CatalogOptions

    @Argument(help: ArgumentHelp(L10n.text("Ordner mit Fotos.", en: "Folder with photos.")))
    var folder: String

    func run() async throws {
        let catalog = try options.open()
        let root = URL(filePath: (folder as NSString).expandingTildeInPath)
        let clock = ContinuousClock()
        let start = clock.now
        let printer = ProgressPrinter()

        let result = try await Importer(catalog: catalog).addFolder(root) { progress in
            printer.print(progress)
        }

        let elapsed = clock.now - start
        let seconds =
            Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        let rate = seconds > 0 ? Double(result.imported + result.updated) / seconds : 0
        print("\r\(result.summary)        ")
        print(
            String(
                format: L10n.text("Dauer: %.1f s, %.1f Bilder/s", en: "Time: %.1f s, %.1f images/s"),
                locale: L10n.locale, seconds, rate
            )
        )
        for failure in result.failures {
            print("  \(L10n.text("Fehler", en: "Error")): \(failure)")
        }
    }
}

struct StatsCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "stats",
        abstract: L10n.text("Kennzahlen des Katalogs anzeigen.", en: "Show the catalog's key figures.")
    )

    @OptionGroup var options: CatalogOptions

    func run() async throws {
        let catalog = try options.open()
        let (stats, cleanup) = try await catalog.dbPool.read { db in
            (try CatalogStats.fetch(db), try CleanupSummary.fetch(db))
        }
        print("\(L10n.text("Katalog: ", en: "Catalog: ")) \(catalog.url.path)")
        print("Volumes:  \(stats.volumes)")
        print("\(L10n.text("Ordner:  ", en: "Folders: ")) \(stats.folders)")
        print("\(L10n.text("Fotos:   ", en: "Photos:  ")) \(stats.assets)")
        print("\(L10n.text("Abgelehnt:", en: "Rejected:")) \(cleanup.rejectedCount)")
        print(
            L10n.text(
                "Duplikate: \(cleanup.duplicateCount) Dateien in \(cleanup.duplicateGroupCount) Gruppen",
                en: "Duplicates: \(cleanup.duplicateCount) files in \(cleanup.duplicateGroupCount) groups"
            )
        )
        print(L10n.text("Kameras:", en: "Cameras:"))
        for camera in stats.cameras {
            print("  \(camera.model): \(camera.count)")
        }
    }
}

/// Prints at most one progress line per half second.
final class ProgressPrinter: @unchecked Sendable {
    private let lock = NSLock()
    private var lastPrint = Date.distantPast

    func print(_ progress: ImportProgress) {
        lock.lock()
        defer { lock.unlock() }
        guard Date.now.timeIntervalSince(lastPrint) > 0.5 else { return }
        lastPrint = .now
        FileHandle.standardOutput.write(Data("\r\(progress.summary)    ".utf8))
    }
}
