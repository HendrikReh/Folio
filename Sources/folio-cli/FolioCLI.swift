import ArgumentParser
import FolioCatalog
import FolioImport
import Foundation

@main
struct FolioCLI: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "folio-cli",
        abstract: "Folio-Katalog von der Kommandozeile füllen und prüfen.",
        subcommands: [ImportCommand.self, StatsCommand.self]
    )
}

struct CatalogOptions: ParsableArguments {
    @Option(name: .shortAndLong, help: "Pfad zum .folio-Katalog.")
    var catalog: String = Catalog.defaultURL.path

    func open() throws -> Catalog {
        try Catalog(url: URL(filePath: (catalog as NSString).expandingTildeInPath))
    }
}

struct ImportCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "import",
        abstract: "Ordner rekursiv zum Katalog hinzufügen (Originale bleiben am Ort)."
    )

    @OptionGroup var options: CatalogOptions

    @Argument(help: "Ordner mit Fotos.")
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
        print(String(format: "Dauer: %.1f s, %.1f Bilder/s", seconds, rate))
        for failure in result.failures {
            print("  Fehler: \(failure)")
        }
    }
}

struct StatsCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "stats",
        abstract: "Kennzahlen des Katalogs anzeigen."
    )

    @OptionGroup var options: CatalogOptions

    func run() async throws {
        let catalog = try options.open()
        let stats = try await catalog.dbPool.read(CatalogStats.fetch)
        print("Katalog:  \(catalog.url.path)")
        print("Volumes:  \(stats.volumes)")
        print("Ordner:   \(stats.folders)")
        print("Fotos:    \(stats.assets)")
        print("Kameras:")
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
