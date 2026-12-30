import ArgumentParser
import FolioCatalog
import FolioCore
import FolioImport
import Foundation

/// The folders `import --subfolders` takes.
extension CopyDestination.Subfolders: ExpressibleByArgument {}

struct ImportCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "import",
        abstract: L10n.text(
            "Ordner rekursiv zum Katalog hinzufügen (Originale bleiben am Ort, mit --copy-to kommen Kopien in den Katalog).",
            en: "Add a folder and its subfolders to the catalog (originals stay where they are; with --copy-to copies are added)."
        )
    )

    @OptionGroup var options: CatalogOptions

    @Argument(help: ArgumentHelp(L10n.text("Ordner mit Fotos.", en: "Folder with photos.")))
    var folder: String

    @Flag(
        help: ArgumentHelp(
            L10n.text(
                "Holt auch Fotos zurück, die aus dem Katalog ausgeschlossen wurden.",
                en: "Bring back photos that were excluded from the catalog as well.")))
    var includeExcluded = false

    @Option(
        help: ArgumentHelp(
            L10n.text(
                "Stichwörter für alle neu eingelesenen Fotos, durch Komma getrennt; „Orte > Island“ für eine Ebene darunter.",
                en: "Keywords for all photos read, separated by commas; “Places > Iceland” for a level below."),
            valueName: "keywords"))
    var keywords: String?

    @Option(
        help: ArgumentHelp(
            L10n.text(
                "Kopiert die Fotos erst in diesen Ordner und fügt die Kopien hinzu. Folio überspringt Fotos mit einer erreichbaren, bytegleichen Kopie im Katalog.",
                en: "Copy the photos to this folder first and add the copies. Skip photos with an accessible, byte-for-byte match in the catalog."),
            valueName: "folder"))
    var copyTo: String?

    @Option(
        help: ArgumentHelp(
            L10n.text(
                "Unterordner nach Aufnahmetag für --copy-to: year-day (2019/2019-09-29, Vorgabe), day (2019-09-29) oder none.",
                en: "Subfolders by capture day for --copy-to: year-day (2019/2019-09-29, the default), day (2019-09-29) or none.")))
    var subfolders: CopyDestination.Subfolders?

    @Option(
        help: ArgumentHelp(
            L10n.text(
                "Dateiname der Kopien für --copy-to, mit Platzhaltern {name}, {date}, {time}, {seq}. Die Endung bleibt.",
                en: "File name of the copies for --copy-to, with the placeholders {name}, {date}, {time}, {seq}. The extension stays."),
            valueName: "pattern"))
    var rename: String?

    @Option(
        help: ArgumentHelp(
            L10n.text(
                "Erste laufende Nummer für {seq} (Vorgabe: 1). Gibt es im Ordner schon höhere, geht es dahinter weiter.",
                en: "First running number for {seq} (default: 1). If the folder has higher ones, it goes on after them.")))
    var start: Int?

    @Option(
        help: ArgumentHelp(
            L10n.text("Stellenzahl für {seq}, 1 bis 6 (Vorgabe: 4).", en: "Number of digits for {seq}, 1 to 6 (default: 4).")))
    var digits: Int?

    private var names: NamePattern? {
        rename.map { NamePattern($0, start: start ?? 1, digits: digits ?? 4) }
    }

    func validate() throws {
        for (option, isGiven) in [("--subfolders", subfolders != nil), ("--rename", rename != nil)]
        where isGiven && copyTo == nil {
            throw ValidationError(
                L10n.text("\(option) gilt nur zusammen mit --copy-to.", en: "\(option) needs --copy-to."))
        }
        if let problem = names?.problem { throw ValidationError(problem) }
        for (option, value, range) in [
            ("--start", start, NamePattern.starts), ("--digits", digits, NamePattern.digitCounts),
        ] {
            guard let value else { continue }
            guard names?.isNumbered == true else {
                throw ValidationError(
                    L10n.text("\(option) braucht {seq} in --rename.", en: "\(option) needs {seq} in --rename."))
            }
            guard range.contains(value) else {
                throw ValidationError(
                    L10n.text(
                        "\(option) geht von \(range.lowerBound) bis \(range.upperBound).",
                        en: "\(option) goes from \(range.lowerBound) to \(range.upperBound)."))
            }
        }
    }

    func run() async throws {
        let catalog = try options.openForImport()
        let root = URL(typedPath: folder)
        let clock = ContinuousClock()
        let start = clock.now
        let printer = ProgressPrinter()

        var importer = Importer(catalog: catalog)
        importer.includesExcluded = includeExcluded
        importer.keywords = Keyword.splitPaths(keywords ?? "")
        let result: ImportProgress
        if let copyTo {
            try options.requireTrust()
            let destination = CopyDestination(
                folder: URL(typedPath: copyTo), subfolders: subfolders ?? .yearAndDay, names: names)
            result = try await importer.addCopies(ofFolder: root, to: destination) { printer.print($0) }
        } else {
            result = try await importer.addFolder(root) { printer.print($0) }
        }

        printer.finish(result.summary)
        printRate(count: result.imported + result.updated, elapsed: clock.now - start)
        printDamage(result.damaged)
        try finishCommand(incomplete: result.failed > 0 || result.stop != nil, failures: result.failures)
    }
}

struct CheckCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "check",
        abstract: L10n.text(
            "Originale auf Schäden prüfen und die beschädigten im Katalog vermerken.",
            en: "Check originals for damage and note the damaged ones in the catalog."
        ),
        discussion: L10n.text(
            "Die Originale werden nur gelesen. Endet mit einem Fehler, wenn eine Datei beschädigt ist oder nicht geprüft werden konnte.",
            en: "The originals are only read. Ends with an error if a file is damaged or could not be checked."
        )
    )

    @OptionGroup var options: CatalogOptions
    @OptionGroup var selection: SelectionOptions

    @Flag(
        help: ArgumentHelp(
            L10n.text(
                "Nur prüfen, ob die Dateien vollständig sind, ohne die RAW-Daten zu lesen.",
                en: "Only check whether the files are complete, without reading the RAW data.")))
    var quick = false

    func run() async throws {
        let catalog = try options.open()
        let ids = try await selection.assetIds(in: catalog)
        let clock = ContinuousClock()
        let start = clock.now
        let printer = ProgressPrinter()
        var checker = OriginalChecker(catalog: catalog)
        checker.depth = quick ? .structure : .everything
        let result = try await checker.run(assetIds: ids) { progress in
            printer.print(progress.summary)
        }

        printer.finish(result.summary)
        printRate(count: result.checked, elapsed: clock.now - start)
        printDamage(result.damaged)
        try finishCommand(
            incomplete: result.damaged.count > 0 || result.offline > 0 || result.failed > 0, failures: result.failures)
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

        printer.finish(result.summary)
        printRate(count: result.created, elapsed: clock.now - start)
        try finishCommand(
            incomplete: result.failed > 0 || result.offline > 0 || result.stop == .diskFull,
            failures: result.failures)
    }
}

struct ThumbnailsCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "thumbnails",
        abstract: L10n.text(
            "Miniaturen aus den Originalen neu erstellen, auch wenn sich die Dateien nicht geändert haben.",
            en: "Make thumbnails again from the originals, even though the files did not change."
        )
    )

    @OptionGroup var options: CatalogOptions
    @OptionGroup var selection: SelectionOptions

    func run() async throws {
        let catalog = try options.open()
        let ids = try await selection.assetIds(in: catalog)
        let clock = ContinuousClock()
        let start = clock.now
        let printer = ProgressPrinter()
        let result = try await ThumbnailRebuilder(catalog: catalog).run(assetIds: ids) { progress in
            printer.print(progress.summary)
        }

        printer.finish(result.summary)
        printRate(count: result.rebuilt, elapsed: clock.now - start)
        try finishCommand(incomplete: result.failed > 0 || result.offline > 0, failures: result.failures)
    }
}

private func printRate(count: Int, elapsed: Duration) {
    let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
    let rate = seconds > 0 ? Double(count) / seconds : 0
    print(
        String(
            format: L10n.text("Dauer: %.1f s, %.1f Bilder/s", en: "Time: %.1f s, %.1f images/s"),
            locale: L10n.locale, seconds, rate
        )
    )
}
