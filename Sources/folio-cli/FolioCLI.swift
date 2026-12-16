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
            ImportCommand.self, PreviewsCommand.self, ThumbnailsCommand.self, ExternalCommand.self, ExportCommand.self,
            SmartCommand.self,
            SidecarsCommand.self, BackupCommand.self, AnalyzeCommand.self, SimilarCommand.self, PeopleCommand.self,
            CaptionCommand.self, StatsCommand.self,
        ]
    )
}

struct CatalogOptions: ParsableArguments {
    @Option(name: .shortAndLong, help: ArgumentHelp(L10n.text("Pfad zum .folio-Katalog.", en: "Path to the .folio catalog.")))
    var catalog: String = Catalog.defaultURL.path

    func open() throws -> Catalog {
        try Catalog(url: URL(filePath: (catalog as NSString).expandingTildeInPath))
    }
}

/// Which photos a command is about.
struct SelectionOptions: ParsableArguments {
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

    @Flag(help: ArgumentHelp(L10n.text("Alle Fotos des Katalogs.", en: "Every photo in the catalog.")))
    var all = false

    func assetIds(in catalog: Catalog) async throws -> [Int64] {
        let filter = PhotoFilter(text: search, minimumRating: minRating, flag: picked ? .picked : nil)
        guard all || filter.narrowsWithinScope else {
            throw ValidationError(
                L10n.text(
                    "Bitte mit --search, --min-rating, --picked oder --all sagen, welche Fotos gemeint sind.",
                    en: "Please say which photos are meant with --search, --min-rating, --picked or --all."))
        }
        return try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db, filter: filter).map(\.id) }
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

        let elapsed = clock.now - start
        let seconds =
            Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        let rate = seconds > 0 ? Double(result.rebuilt) / seconds : 0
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

struct ExportCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "export",
        abstract: L10n.text(
            "Fotos entwickelt als neue Dateien in einen Ordner schreiben.",
            en: "Write photos, developed, as new files into a folder."
        )
    )

    @OptionGroup var options: CatalogOptions
    @OptionGroup var selection: SelectionOptions

    @Option(help: ArgumentHelp(L10n.text("Zielordner.", en: "Destination folder.")))
    var to: String

    @Option(help: ArgumentHelp("jpeg, heic, tiff, png, dng"))
    var format: ExportOptions.Format = .jpeg

    @Option(help: ArgumentHelp(L10n.text("Lange Kante in Pixeln. Ohne Angabe die volle Größe.", en: "Long edge in pixels. Full size if left out.")))
    var longEdge: Int?

    @Option(help: ArgumentHelp(L10n.text("Qualität 1 bis 100 für JPEG und HEIC.", en: "Quality 1 to 100 for JPEG and HEIC.")))
    var quality: Int = 90

    @Option(help: ArgumentHelp("sRGB, displayP3"))
    var profile: ExportOptions.ColorProfile = .sRGB

    @Option(help: ArgumentHelp(L10n.text("Nachschärfen 0 bis 100.", en: "Output sharpening 0 to 100.")))
    var sharpen: Double = 0

    @Option(
        help: ArgumentHelp(
            L10n.text(
                "Dateiname mit Platzhaltern {name}, {date}, {time}, {seq}, {rating}.",
                en: "File name with the placeholders {name}, {date}, {time}, {seq}, {rating}.")))
    var name: String = "{name}"

    @Option(help: ArgumentHelp(L10n.text("Text unten rechts im Bild.", en: "Text in the lower right corner.")))
    var watermark: String = ""

    @Flag(help: ArgumentHelp(L10n.text("Keine Metadaten mitgeben.", en: "Include no metadata.")))
    var noMetadata = false

    @Flag(help: ArgumentHelp(L10n.text("Den Aufnahmeort weglassen.", en: "Leave out the location.")))
    var noLocation = false

    @Flag(help: ArgumentHelp(L10n.text("Die Namen der Personen weglassen.", en: "Leave out the names of people.")))
    var noPeople = false

    func run() async throws {
        let catalog = try options.open()
        let ids = try await selection.assetIds(in: catalog)
        var export = ExportOptions()
        export.format = format
        export.longEdge = longEdge
        export.quality = Double(min(max(quality, 1), 100)) / 100
        export.colorProfile = profile
        export.sharpening = min(max(sharpen, 0), 100)
        export.nameTemplate = name
        export.watermark = watermark
        export.includesMetadata = !noMetadata
        export.includesLocation = !noLocation
        export.includesPeople = !noPeople
        let folder = URL(filePath: (to as NSString).expandingTildeInPath)
        let printer = ProgressPrinter()
        let result = try await Exporter(catalog: catalog).run(assetIds: ids, options: export, to: folder) { progress in
            printer.print("\(progress.exported + progress.offline + progress.failed)/\(progress.total)")
        }
        print("\r\(result.summary)        ")
        for failure in result.failures {
            print("  \(L10n.text("Fehler", en: "Error")): \(failure)")
        }
    }
}

extension ExportOptions.Format: ExpressibleByArgument {}
extension ExportOptions.ColorProfile: ExpressibleByArgument {}

struct SmartCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "smart",
        abstract: L10n.text(
            "Smart-Vorschauen erstellen, um ohne angeschlossenes Laufwerk zu entwickeln.",
            en: "Make smart previews, to develop while a volume is not connected."
        )
    )

    @OptionGroup var options: CatalogOptions
    @OptionGroup var selection: SelectionOptions

    func run() async throws {
        let catalog = try options.open()
        let ids = try await selection.assetIds(in: catalog)
        let printer = ProgressPrinter()
        let result = try await SmartPreviewGenerator(catalog: catalog).run(assetIds: ids) { progress in
            printer.print("\(progress.created + progress.existing + progress.offline + progress.failed)/\(progress.total)")
        }
        print("\r\(result.summary)        ")
        for failure in result.failures {
            print("  \(L10n.text("Fehler", en: "Error")): \(failure)")
        }
    }
}

struct AnalyzeCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "analyze",
        abstract: L10n.text(
            "Die Miniaturen aller Fotos ansehen, um ähnliche Fotos und Gesichter zu finden.",
            en: "Look at the thumbnails of all photos, to find similar photos and faces."
        )
    )

    @OptionGroup var options: CatalogOptions

    @Flag(name: .long, help: ArgumentHelp(L10n.text("Alle Fotos neu ansehen.", en: "Look at all photos again.")))
    var again = false

    func run() async throws {
        let catalog = try options.open()
        let again = again
        try await catalog.dbPool.write { db in
            try PhotoAnalysis.setEnabled(db, true)
            if again { try PhotoAnalysis.removeAll(db) }
        }
        let printer = ProgressPrinter()
        let result = try await PhotoAnalyzer(catalog: catalog).run { progress in
            printer.print("\(progress.analysed + progress.failed)/\(progress.total)")
        }
        print("\r\(result.summary)        ")
        let (faces, places) = try await catalog.dbPool.read { db in
            (
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM analysis WHERE faceCount > 0") ?? 0,
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM exif WHERE gpsLatitude IS NOT NULL") ?? 0
            )
        }
        print("\(L10n.text("Fotos mit Gesichtern:", en: "Photos with faces:")) \(faces)")
        print("\(L10n.text("Fotos mit Ort:", en: "Photos with a place:")) \(places)")
    }
}

struct SimilarCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "similar",
        abstract: L10n.text(
            "Die Fotos nennen, die einem Foto ähnlich sehen. Braucht vorher „analyze“.",
            en: "List the photos that look like a photo. Needs “analyze” first."
        )
    )

    @OptionGroup var options: CatalogOptions

    @Argument(help: ArgumentHelp(L10n.text("Dateiname des Fotos.", en: "The photo's file name.")))
    var name: String

    @Option(name: .long, help: ArgumentHelp(L10n.text("Höchstens so viele Fotos.", en: "At most this many photos.")))
    var limit = 20

    @Option(
        name: .long,
        help: ArgumentHelp(
            L10n.text(
                "Wie ähnlich ein Foto mindestens sein muss, in Prozent.",
                en: "How similar a photo must be at least, in percent.")))
    var threshold = Int(PhotoAnalysis.defaultMinimumSimilarity * 100)

    func run() async throws {
        let catalog = try options.open()
        let (name, limit, minimum) = (name, limit, Double(threshold) / 100)
        let lines: [String]? = try await catalog.dbPool.read { db in
            guard
                let assetId = try Int64.fetchOne(
                    db,
                    sql: "SELECT asset.id FROM asset JOIN file ON file.id = asset.fileId WHERE file.name = ? ORDER BY asset.id",
                    arguments: [name])
            else { return nil }
            return try PhotoAnalysis.similar(db, to: assetId, limit: limit, minimumSimilarity: minimum).map { match in
                let other =
                    try String.fetchOne(
                        db, sql: "SELECT file.name FROM asset JOIN file ON file.id = asset.fileId WHERE asset.id = ?",
                        arguments: [match.assetId]) ?? "?"
                return "\(Int((match.similarity * 100).rounded())) %  \(other)"
            }
        }
        guard let lines else {
            throw ValidationError(L10n.text("Kein Foto heißt „\(name)“.", en: "No photo is called “\(name)”."))
        }
        if lines.isEmpty {
            print(L10n.text("Kein ähnliches Foto gefunden.", en: "No similar photo found."))
        }
        lines.forEach { print($0) }
    }
}

struct PeopleCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "people",
        abstract: L10n.text(
            "Personen und Gesichter: auflisten, benennen, Vorschläge zeigen. Braucht vorher „analyze“.",
            en: "People and faces: list, name, show suggestions. Needs “analyze” first."
        ),
        subcommands: [PeopleList.self, PeopleFaces.self, PeopleName.self, PeopleSuggest.self]
    )

    static func noPhoto(_ fileName: String) -> ValidationError {
        ValidationError(L10n.text("Kein Foto heißt „\(fileName)“.", en: "No photo is called “\(fileName)”."))
    }

    /// Where a face is, in percent of the picture: left, top, width.
    static func place(_ face: FaceInfo) -> String {
        "\(Int((face.x * 100).rounded()))/\(Int((face.y * 100).rounded())) \(Int((face.w * 100).rounded())) %"
    }
}

struct PeopleList: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list", abstract: L10n.text("Alle Personen mit ihrer Zahl Fotos.", en: "Everyone, with their number of photos."))

    @OptionGroup var options: CatalogOptions

    func run() async throws {
        let catalog = try options.open()
        let (people, faces, unnamed) = try await catalog.dbPool.read { db in
            (
                try PersonSummary.fetchAll(db),
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM face") ?? 0,
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM face WHERE personId IS NULL") ?? 0
            )
        }
        for person in people {
            print("\(person.name): \(person.photoCount)")
        }
        print(
            L10n.text(
                "\(faces) Gesichter, \(unnamed) davon ohne Namen", en: "\(faces) faces, \(unnamed) of them without a name"))
    }
}

struct PeopleFaces: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "faces",
        abstract: L10n.text(
            "Die Gesichter eines Fotos, von links nach rechts nummeriert.",
            en: "The faces of a photo, numbered from left to right."))

    @OptionGroup var options: CatalogOptions

    @Argument(help: ArgumentHelp(L10n.text("Dateiname des Fotos.", en: "The photo's file name.")))
    var name: String

    func run() async throws {
        let catalog = try options.open()
        let name = name
        let lines = try await catalog.dbPool.read { db in
            guard let assetId = try People.assetId(db, fileName: name) else { throw PeopleCommand.noPhoto(name) }
            return try FaceInfo.fetch(db, assetId: assetId).enumerated().map { index, face in
                let guess = face.personId == nil ? try People.guess(db, faceId: face.id) : nil
                let who =
                    face.personName
                    ?? guess.map { L10n.text("vielleicht \($0.personName)", en: "maybe \($0.personName)") + " (\(Int(($0.similarity * 100).rounded())) %)" }
                    ?? L10n.text("ohne Namen", en: "no name")
                return "\(index + 1)  \(PeopleCommand.place(face))  \(who)"
            }
        }
        if lines.isEmpty { print(L10n.text("Keine Gesichter gefunden.", en: "No faces found.")) }
        lines.forEach { print($0) }
    }
}

struct PeopleName: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "name",
        abstract: L10n.text("Ein Gesicht eines Fotos benennen.", en: "Name a face of a photo."))

    @OptionGroup var options: CatalogOptions

    @Argument(help: ArgumentHelp(L10n.text("Dateiname des Fotos.", en: "The photo's file name.")))
    var file: String

    @Argument(help: ArgumentHelp(L10n.text("Nummer des Gesichts, wie „faces“ sie zeigt.", en: "Number of the face, as “faces” shows it.")))
    var face: Int

    @Argument(help: ArgumentHelp(L10n.text("Name der Person.", en: "The person's name.")))
    var person: String

    func run() async throws {
        let catalog = try options.open()
        let (file, number, person) = (file, face, person)
        try await catalog.dbPool.write { db in
            guard let assetId = try People.assetId(db, fileName: file) else { throw PeopleCommand.noPhoto(file) }
            let faces = try FaceInfo.fetch(db, assetId: assetId)
            guard (1...max(faces.count, 1)).contains(number), number <= faces.count else {
                throw ValidationError(
                    L10n.text("Das Foto hat \(faces.count) Gesichter.", en: "The photo has \(faces.count) faces."))
            }
            try People.name(db, faceId: faces[number - 1].id, as: person)
        }
    }
}

struct CaptionCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "caption",
        abstract: L10n.text(
            "Titel und Beschreibung eines Fotos zeigen oder setzen.",
            en: "Show or set the title and description of a photo."))

    @OptionGroup var options: CatalogOptions

    @Argument(help: ArgumentHelp(L10n.text("Dateiname des Fotos.", en: "The photo's file name.")))
    var file: String

    @Option(help: ArgumentHelp(L10n.text("Neuer Titel, leer zum Entfernen.", en: "New title, empty to remove it.")))
    var title: String?

    @Option(
        help: ArgumentHelp(
            L10n.text("Neue Beschreibung, leer zum Entfernen.", en: "New description, empty to remove it.")))
    var description: String?

    func run() async throws {
        let catalog = try options.open()
        let (file, title, description) = (file, title, description)
        let summary = try await catalog.dbPool.write { db in
            guard let assetId = try People.assetId(db, fileName: file) else { throw PeopleCommand.noPhoto(file) }
            if let title { try Asset.setTitle(db, assetIds: [assetId], title: title) }
            if let description { try Asset.setCaption(db, assetIds: [assetId], caption: description) }
            return try CaptionSummary.fetch(db, assetIds: [assetId])
        }
        print(L10n.text("Titel: ", en: "Title: ") + (summary.title ?? "–"))
        print(L10n.text("Beschreibung: ", en: "Description: ") + (summary.caption ?? "–"))
    }
}

struct PeopleSuggest: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "suggest",
        abstract: L10n.text(
            "Gesichter ohne Namen, die einer Person am ähnlichsten sehen.",
            en: "Faces without a name that look most like a person."))

    @OptionGroup var options: CatalogOptions

    @Argument(help: ArgumentHelp(L10n.text("Name der Person.", en: "The person's name.")))
    var person: String

    @Option(name: .long, help: ArgumentHelp(L10n.text("Höchstens so viele Gesichter.", en: "At most this many faces.")))
    var limit = 20

    func run() async throws {
        let catalog = try options.open()
        let (person, limit) = (person, limit)
        let lines = try await catalog.dbPool.read { db -> [String] in
            guard
                let id = try PersonSummary.fetchAll(db).first(where: {
                    $0.name.compare(person, options: .caseInsensitive) == .orderedSame
                })?.id
            else {
                throw ValidationError(L10n.text("Niemand heißt „\(person)“.", en: "Nobody is called “\(person)”."))
            }
            return try People.suggestions(db, for: id, limit: limit).map { suggestion in
                let faces = try FaceInfo.fetch(db, assetId: suggestion.face.assetId)
                let number = (faces.firstIndex { $0.id == suggestion.face.id } ?? 0) + 1
                return "\(Int((suggestion.similarity * 100).rounded())) %  "
                    + "\(try People.fileName(db, assetId: suggestion.face.assetId) ?? "?") #\(number)"
            }
        }
        if lines.isEmpty { print(L10n.text("Kein Vorschlag.", en: "No suggestion.")) }
        lines.forEach { print($0) }
    }
}

struct SidecarsCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "sidecars",
        abstract: L10n.text(
            "XMP-Sidecars neben den Originalen ein- und ausschalten und schreiben.",
            en: "Switch XMP sidecars next to the originals on and off, and write them."
        ),
        subcommands: [SidecarsStatus.self, SidecarsOn.self, SidecarsOff.self, SidecarsWrite.self],
        defaultSubcommand: SidecarsStatus.self
    )

    static func printStatus(_ catalog: Catalog) async throws {
        let (enabled, pending) = try await catalog.dbPool.read { db in
            (try SidecarQueue.isEnabled(db), try SidecarQueue.pendingCount(db))
        }
        print(
            enabled
                ? L10n.text("Sidecars: eingeschaltet", en: "Sidecars: on")
                : L10n.text("Sidecars: ausgeschaltet", en: "Sidecars: off"))
        print(L10n.text("Noch zu schreiben: \(pending)", en: "Still to write: \(pending)"))
    }
}

struct SidecarsStatus: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "status", abstract: L10n.text("Zeigen, ob Sidecars geschrieben werden.", en: "Show whether sidecars are written."))
    @OptionGroup var options: CatalogOptions

    func run() async throws {
        try await SidecarsCommand.printStatus(try options.open())
    }
}

struct SidecarsOn: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "on",
        abstract: L10n.text(
            "Sidecars einschalten und alle auf den Stand bringen.", en: "Switch sidecars on and bring all up to date."))
    @OptionGroup var options: CatalogOptions

    func run() async throws {
        let catalog = try options.open()
        try await catalog.dbPool.write { db in try SidecarQueue.setEnabled(db, true) }
        let result = try await SidecarWriter(catalog: catalog).run()
        print(result.summary)
        for failure in result.failures {
            print("  \(L10n.text("Fehler", en: "Error")): \(failure)")
        }
    }
}

struct SidecarsOff: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "off",
        abstract: L10n.text(
            "Sidecars ausschalten. Vorhandene bleiben, wie sie sind.", en: "Switch sidecars off. Existing ones stay as they are."))
    @OptionGroup var options: CatalogOptions

    func run() async throws {
        let catalog = try options.open()
        try await catalog.dbPool.write { db in try SidecarQueue.setEnabled(db, false) }
        try await SidecarsCommand.printStatus(catalog)
    }
}

struct SidecarsWrite: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "write",
        abstract: L10n.text(
            "Die Sidecars schreiben, die nicht auf dem Stand sind.", en: "Write the sidecars that are out of date."))
    @OptionGroup var options: CatalogOptions

    @Flag(help: ArgumentHelp(L10n.text("Alle Sidecars neu schreiben.", en: "Write every sidecar again.")))
    var all = false

    func run() async throws {
        let catalog = try options.open()
        let all = all
        let enabled = try await catalog.dbPool.write { db in
            if all { try SidecarQueue.queueAll(db) }
            return try SidecarQueue.isEnabled(db)
        }
        guard enabled else {
            throw ValidationError(
                L10n.text(
                    "Sidecars sind ausgeschaltet. „folio-cli sidecars on“ schaltet sie ein.",
                    en: "Sidecars are switched off. “folio-cli sidecars on” switches them on."))
        }
        let result = try await SidecarWriter(catalog: catalog).run()
        print(result.summary)
        for failure in result.failures {
            print("  \(L10n.text("Fehler", en: "Error")): \(failure)")
        }
    }
}

struct BackupCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "backup",
        abstract: L10n.text(
            "Katalog sichern, prüfen und aus einem Backup wiederherstellen.",
            en: "Back up the catalog, check it and restore it from a backup."
        ),
        subcommands: [BackupCreate.self, BackupList.self, BackupVerify.self, BackupRestore.self]
    )
}

struct BackupFolderOption: ParsableArguments {
    @Option(
        help: ArgumentHelp(
            L10n.text(
                "Ordner der Backups. Ohne Angabe der Ordner „backups“ im Katalog.",
                en: "The backups' folder. The folder “backups” inside the catalog if left out.")))
    var folder: String?

    func directory(for catalogURL: URL) -> URL {
        folder.map { URL(filePath: ($0 as NSString).expandingTildeInPath) } ?? CatalogBackup.directory(of: catalogURL)
    }
}

struct BackupCreate: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "create", abstract: L10n.text("Ein Backup schreiben.", en: "Write a backup."))
    @OptionGroup var options: CatalogOptions
    @OptionGroup var folder: BackupFolderOption

    @Option(help: ArgumentHelp(L10n.text("So viele Backups behalten, ältere löschen.", en: "Keep this many backups, delete older ones.")))
    var keep: Int?

    func run() async throws {
        let catalog = try options.open()
        let directory = folder.directory(for: catalog.url)
        let url = try CatalogBackup.create(catalog, in: directory)
        print(L10n.text("Backup geschrieben: \(url.path)", en: "Backup written: \(url.path)"))
        if let keep {
            let removed = CatalogBackup.prune(in: directory, keep: keep)
            if removed > 0 {
                print(L10n.text("\(removed) ältere Backups gelöscht", en: "\(removed) older backups deleted"))
            }
        }
    }
}

struct BackupList: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list", abstract: L10n.text("Die vorhandenen Backups zeigen.", en: "Show the existing backups."))
    @OptionGroup var options: CatalogOptions
    @OptionGroup var folder: BackupFolderOption

    func run() async throws {
        let catalogURL = URL(filePath: (options.catalog as NSString).expandingTildeInPath)
        let backups = CatalogBackup.list(in: folder.directory(for: catalogURL))
        if backups.isEmpty {
            print(L10n.text("Noch kein Backup.", en: "No backup yet."))
        }
        for backup in backups {
            let date = backup.date.formatted(Date.FormatStyle(date: .numeric, time: .shortened).locale(L10n.locale))
            let size = backup.bytes.formatted(.byteCount(style: .file).locale(L10n.locale))
            print("\(date)  \(size)  \(backup.url.path)")
        }
    }
}

struct BackupVerify: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "verify",
        abstract: L10n.text(
            "Den Katalog oder ein Backup mit SQLites Integritätsprüfung prüfen.",
            en: "Check the catalog or a backup with SQLite's integrity check."))
    @OptionGroup var options: CatalogOptions

    @Argument(help: ArgumentHelp(L10n.text("Backup-Datei. Ohne Angabe der Katalog selbst.", en: "Backup file. The catalog itself if left out.")))
    var file: String?

    func run() async throws {
        let problems: [String]
        if let file {
            problems = try CatalogBackup.problems(inDatabaseAt: URL(filePath: (file as NSString).expandingTildeInPath))
        } else {
            let catalog = try options.open()
            problems = try CatalogBackup.problems(of: catalog)
        }
        guard problems.isEmpty else {
            for problem in problems.prefix(20) { print("  \(problem)") }
            throw ValidationError(L10n.text("Die Datenbank ist beschädigt.", en: "The database is damaged."))
        }
        print(L10n.text("In Ordnung.", en: "Sound."))
    }
}

struct BackupRestore: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "restore",
        abstract: L10n.text(
            "Ein Backup an die Stelle des Katalogs setzen. Folio darf dabei nicht laufen.",
            en: "Put a backup in the catalog's place. Folio must not be running."))
    @OptionGroup var options: CatalogOptions

    @Argument(help: ArgumentHelp(L10n.text("Backup-Datei.", en: "Backup file.")))
    var file: String

    func run() async throws {
        let catalogURL = URL(filePath: (options.catalog as NSString).expandingTildeInPath)
        try CatalogBackup.stageRestore(of: URL(filePath: (file as NSString).expandingTildeInPath), catalogURL: catalogURL)
        // Opening the catalog puts the staged backup in place and runs the migrations.
        let catalog = try Catalog(url: catalogURL)
        let stats = try await catalog.dbPool.read { db in try CatalogStats.fetch(db) }
        print(
            L10n.text(
                "Wiederhergestellt: \(stats.assets) Fotos. Der vorige Katalog liegt bei den Backups.",
                en: "Restored: \(stats.assets) photos. The previous catalog is kept with the backups."))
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
        let smart = catalog.previews.smartUsage()
        print(
            "  \(L10n.text("Smart-Vorschauen", en: "Smart previews")): \(smart.fileCount) · \(smart.bytes.formatted(.byteCount(style: .file).locale(L10n.locale)))"
        )
        try await SidecarsCommand.printStatus(catalog)
        print("Backups: \(CatalogBackup.list(in: CatalogBackup.directory(of: catalog.url)).count)")
        let (analysed, places, faces, people) = try await catalog.dbPool.read { db in
            (
                try PhotoAnalysis.analysedCount(db),
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM exif WHERE gpsLatitude IS NOT NULL") ?? 0,
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM face") ?? 0,
                try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM person") ?? 0
            )
        }
        print("\(L10n.text("Analysiert:", en: "Analysed:")) \(analysed)")
        print(L10n.text("Gesichter: \(faces), Personen: \(people)", en: "Faces: \(faces), people: \(people)"))
        print("\(L10n.text("Mit Ort:", en: "With a place:")) \(places)")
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
