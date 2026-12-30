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
        subcommands: [
            ImportCommand.self, CheckCommand.self, PreviewsCommand.self, ThumbnailsCommand.self, ExternalCommand.self,
            ExportCommand.self,
            SmartCommand.self,
            SidecarsCommand.self, BackupCommand.self, AnalyzeCommand.self, SimilarCommand.self, PeopleCommand.self,
            CaptionCommand.self, StatsCommand.self,
        ]
    )
}

struct CatalogOptions: ParsableArguments {
    @Option(name: .shortAndLong, help: ArgumentHelp(L10n.text("Pfad zum .folio-Katalog.", en: "Path to the .folio catalog.")))
    var catalog: String = Catalog.defaultURL.path

    @Flag(help: ArgumentHelp(L10n.text(
        "Diesem Katalog nur für diesen Aufruf externe Schreibzugriffe und Programme erlauben.",
        en: "Allow external writes and apps for this catalog for this invocation only.")))
    var trustCatalog = false

    private var trust: CatalogTrust {
        if let path = ProcessInfo.processInfo.environment["FOLIO_TRUST_DIR"], !path.isEmpty {
            return CatalogTrust(directory: URL(filePath: path, directoryHint: .isDirectory))
        }
        return CatalogTrust()
    }

    func requireTrust() throws {
        guard trustCatalog || trust.mode(for: url) == .trusted else {
            throw CatalogError.restricted
        }
    }

    var url: URL { URL(typedPath: catalog) }

    func openForImport() throws -> Catalog { try trust.openOrCreate(at: url) }
    func open() throws -> Catalog { try Catalog.open(existing: url) }
    func inspect() throws -> Catalog { try Catalog.inspect(at: url) }
}

extension URL {
    /// A path as someone typed it. The shell leaves a `~` alone inside quotes and
    /// after `--option=`.
    init(typedPath path: String) {
        self.init(filePath: (path as NSString).expandingTildeInPath)
    }
}

/// Shared by the selection commands and external send, which always requires a filter.
struct FilterOptions: ParsableArguments {
    @Option(
        help: ArgumentHelp(
            L10n.text(
                "Durchsucht Dateinamen, Ordner, Kameras, Objektive, Stichwörter, Personen, Titel und Beschreibung.",
                en: "Search file name, folder, camera, lens, keywords, people, title and description.")))
    var search: String = ""

    @Option(help: ArgumentHelp(L10n.text("Nur Fotos mit mindestens so vielen Sternen.", en: "Only photos with at least this many stars.")))
    var minRating: Int = 0

    @Flag(help: ArgumentHelp(L10n.text("Nur als ausgewählt markierte Fotos.", en: "Only photos flagged as picked.")))
    var picked = false

    var filter: PhotoFilter {
        PhotoFilter(text: search, minimumRating: minRating, flag: picked ? .picked : nil)
    }
}

/// Which photos a command is about.
struct SelectionOptions: ParsableArguments {
    @OptionGroup var filters: FilterOptions

    @Flag(help: ArgumentHelp(L10n.text("Alle Fotos des Katalogs.", en: "Every photo in the catalog.")))
    var all = false

    func assetIds(in catalog: Catalog) async throws -> [Int64] {
        let filter = filters.filter
        guard all || filter.narrowsWithinScope else {
            throw ValidationError(
                L10n.text(
                    "Bitte mit --search, --min-rating, --picked oder --all sagen, welche Fotos gemeint sind.",
                    en: "Please say which photos are meant with --search, --min-rating, --picked or --all."))
        }
        return try await catalog.dbPool.read { db in try GridPhoto.fetchIds(db, filter: filter) }
    }
}

/// Prints at most one progress line per half second, and the summary over the last one.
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

    /// Ends the progress line with what came of the run.
    func finish(_ summary: String) {
        Swift.print("\r\(summary)        ")
    }
}

/// Names damaged originals on the error output, where a script does not take them for a result.
func printDamage(_ damaged: BatchErrors) {
    for message in damaged.messages {
        FileHandle.standardError.write(Data("  \(L10n.text("Beschädigt", en: "Damaged")): \(message)\n".utf8))
    }
}

/// Report errors after the summary, then signal partial work to scripts even
/// when the worker only returns a count or caps its detailed error messages.
func finishCommand(incomplete: Bool, failures: [String] = []) throws {
    for failure in failures {
        let line = "  \(L10n.text("Fehler", en: "Error")): \(failure)\n"
        FileHandle.standardError.write(Data(line.utf8))
    }
    if incomplete || !failures.isEmpty { throw ExitCode.failure }
}
