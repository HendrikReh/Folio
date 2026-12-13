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
        subcommands: [ImportCommand.self, PreviewsCommand.self, StatsCommand.self]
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

/// The levels `previews --level` takes. The thumbnail is not among them: the import
/// makes it.
enum RequestedLevel: String, ExpressibleByArgument, CaseIterable {
    case standard
    case full

    var level: PreviewLevel {
        switch self {
        case .standard: .standard
        case .full: .full
        }
    }
}

struct PreviewsCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "previews",
        abstract: L10n.text(
            "Fehlende Vorschauen für den ganzen Katalog erstellen.",
            en: "Make the missing previews for the whole catalog."
        )
    )

    @OptionGroup var options: CatalogOptions

    @Option(
        help: ArgumentHelp(
            L10n.text(
                "standard: 2560 px. full: zusätzlich die volle Auflösung.",
                en: "standard: 2560 px. full: the full resolution as well.")))
    var level: RequestedLevel = .standard

    @Option(
        help: ArgumentHelp(
            L10n.text(
                "Wie viele GB Standard-Vorschauen der Lauf höchstens schreibt. 0 hebt die Grenze auf.",
                en: "The most GB of standard previews the run writes. 0 lifts the limit.")))
    var limit: Int = 20

    func run() async throws {
        let catalog = try options.open()
        let level = level.level
        try await catalog.dbPool.write { db in try PreviewRequest.addAll(db, level: level) }

        var generator = PreviewGenerator(catalog: catalog)
        generator.standardByteLimit = limit > 0 ? Int64(limit) * 1_000_000_000 : nil
        let clock = ContinuousClock()
        let start = clock.now
        let printer = ProgressPrinter()
        let result = try await generator.run { progress in
            printer.print(progress.summary)
        }

        let elapsed = clock.now - start
        let seconds =
            Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        let rate = seconds > 0 ? Double(result.created) / seconds : 0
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
        print(progress.summary)
    }

    func print(_ line: String) {
        lock.lock()
        defer { lock.unlock() }
        guard Date.now.timeIntervalSince(lastPrint) > 0.5 else { return }
        lastPrint = .now
        FileHandle.standardOutput.write(Data("\r\(line)    ".utf8))
    }
}
