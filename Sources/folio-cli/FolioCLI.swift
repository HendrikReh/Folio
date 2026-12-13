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
        subcommands: [ImportCommand.self, PreviewsCommand.self, ExternalCommand.self, StatsCommand.self]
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

struct ExternalCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "external",
        abstract: L10n.text(
            "Originale an externe RAW-Entwickler übergeben und Ergebnisse abholen.",
            en: "Hand originals to external RAW developers and collect their results."
        ),
        subcommands: [ExternalListCommand.self, ExternalSendCommand.self, ExternalCollectCommand.self]
    )
}

struct ExternalListCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: L10n.text(
            "Eingerichtete Entwickler und wartende Übergaben anzeigen.",
            en: "Show the developers set up and the hand-overs that wait."
        )
    )

    @OptionGroup var options: CatalogOptions

    func run() async throws {
        let catalog = try options.open()
        try await PureRAW.registerIfNeeded(in: catalog)
        let (developers, handoffs) = try await catalog.dbPool.read { db in
            (try ExternalDeveloper.fetchAll(db), try ExternalHandoff.fetchAll(db))
        }
        if developers.isEmpty {
            print(
                L10n.text(
                    "Kein externer Entwickler eingerichtet. Das geht in Folio unter Einstellungen › Externe Entwickler.",
                    en: "No external developer is set up. Do that in Folio under Settings › External Developers."))
        }
        for developer in developers {
            let place =
                switch developer.outputKind {
                case .subfolder:
                    L10n.text("Unterordner „\(developer.outputPath)“ beim Original", en: "subfolder “\(developer.outputPath)” next to the original")
                case .besideOriginal: L10n.text("neben dem Original", en: "beside the original")
                case .fixedFolder: developer.outputPath
                }
            let waiting = handoffs.filter { $0.developerId == developer.id && $0.collectedAt == nil }.count
            print("\(developer.name)")
            print("  App: \(developer.appPath)")
            print("  \(L10n.text("Ergebnisse:", en: "Results:")) \(place) (\(developer.resultTypes))")
            print("  \(L10n.text("Wartend:", en: "Waiting:")) \(waiting)")
        }
    }
}

struct ExternalSendCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "send",
        abstract: L10n.text(
            "Originale an einen Entwickler übergeben (wie „Öffnen mit“ im Finder).",
            en: "Hand originals to a developer (like “Open With” in the Finder)."
        )
    )

    @OptionGroup var options: CatalogOptions

    @Option(
        help: ArgumentHelp(
            L10n.text(
                "Name des Entwicklers oder ein Teil davon. Entfällt, wenn nur einer eingerichtet ist.",
                en: "The developer's name or a part of it. Not needed if only one is set up.")))
    var developer: String?

    @Option(
        help: ArgumentHelp(
            L10n.text(
                "Suchtext wie im Suchfeld: Dateiname, Ordner, Kamera, Objektiv, Stichwort.",
                en: "Search text as in the search field: file name, folder, camera, lens, keyword.")))
    var search: String = ""

    @Option(help: ArgumentHelp(L10n.text("Nur Fotos mit mindestens so vielen Sternen.", en: "Only photos with at least this many stars.")))
    var minRating: Int = 0

    @Flag(help: ArgumentHelp(L10n.text("Nur als ausgewählt markierte Fotos.", en: "Only photos flagged as picked.")))
    var picked = false

    @Flag(help: ArgumentHelp(L10n.text("Nur zeigen, was übergeben würde.", en: "Only show what would be handed over.")))
    var dryRun = false

    func run() async throws {
        let catalog = try options.open()
        try await PureRAW.registerIfNeeded(in: catalog)
        let filter = PhotoFilter(text: search, minimumRating: minRating, flag: picked ? .picked : nil)
        guard filter.narrowsWithinScope else {
            throw ValidationError(
                L10n.text(
                    "Bitte mit --search, --min-rating oder --picked eingrenzen, welche Fotos gemeint sind.",
                    en: "Please say which photos are meant with --search, --min-rating or --picked."))
        }
        let wanted = developer
        let (target, photos) = try await catalog.dbPool.read { db in
            let all = try ExternalDeveloper.fetchAll(db)
            let target = try wanted.map { try ExternalDeveloper.find(db, named: $0) } ?? (all.count == 1 ? all[0] : nil)
            return (target, try GridPhoto.fetchGrid(db, filter: filter))
        }
        guard let target, let developerId = target.id else {
            throw ValidationError(
                L10n.text(
                    "Kein eindeutiger Entwickler. „folio-cli external list“ zeigt, welche eingerichtet sind.",
                    en: "No single developer fits. “folio-cli external list” shows which are set up."))
        }
        if dryRun {
            for photo in photos { print(photo.fileName) }
            print(
                L10n.text(
                    "\(photos.count) Fotos würden an \(target.name) übergeben.",
                    en: "\(photos.count) photos would be handed to \(target.name)."))
            return
        }
        let result = try await ExternalSender(catalog: catalog).send(assetIds: photos.map(\.id), developerId: developerId)
        print(result.summary)
        for name in result.unreachable {
            print("  \(L10n.text("Nicht erreichbar", en: "Not reachable")): \(name)")
        }
    }
}

struct ExternalCollectCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "collect",
        abstract: L10n.text(
            "Fertige Ergebnisse in den Katalog holen und auf ihr Original stapeln.",
            en: "Bring finished results into the catalog and stack them on their original."
        )
    )

    @OptionGroup var options: CatalogOptions

    @Flag(
        help: ArgumentHelp(
            L10n.text(
                "Die ganzen Ausgabeordner mit dem Katalog abgleichen, auch ohne wartende Übergabe.",
                en: "Compare the whole output folders with the catalog, also without a waiting hand-over.")))
    var all = false

    func run() async throws {
        let catalog = try options.open()
        try await PureRAW.registerIfNeeded(in: catalog)
        let collector = ExternalCollector(catalog: catalog)
        let result = try await all ? collector.collectAll() : collector.collect()
        print(result.summary)
        for name in result.ambiguous {
            print("  \(L10n.text("Nicht eindeutig", en: "Fits several originals")): \(name)")
        }
        for name in result.skippedDevelopers {
            print(
                "  "
                    + L10n.text(
                        "\(name) ausgelassen: Ergebnisse neben dem Original lassen sich nicht sicher erkennen.",
                        en: "\(name) left out: results beside the original cannot be told apart safely."))
        }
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
        let (stats, cleanup, edited) = try await catalog.dbPool.read { db in
            (try CatalogStats.fetch(db), try CleanupSummary.fetch(db), try Edit.editedCount(db))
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
