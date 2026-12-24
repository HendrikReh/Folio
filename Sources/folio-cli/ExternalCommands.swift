import ArgumentParser
import FolioCatalog
import FolioCore
import FolioImport
import Foundation

struct ExternalCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "external",
        abstract: L10n.text(
            "Fotos an externe RAW-Entwickler und Bildbearbeitungen übergeben und Ergebnisse abholen.",
            en: "Hand photos to external RAW developers and image editors and collect what they write."
        ),
        subcommands: [ExternalListCommand.self, ExternalSendCommand.self, ExternalCollectCommand.self]
    )
}

extension CatalogOptions {
    /// Opens the catalog with the external developers as they are now, also if they were
    /// changed in the app while another catalog was open.
    fileprivate func openWithDevelopers() async throws -> Catalog {
        let catalog = try open()
        let path = ProcessInfo.processInfo.environment["FOLIO_SHARED", default: ""]
        do {
            try SharedSettings.syncDevelopers(
                ofJoined: catalog, url: path.isEmpty ? SharedSettings.defaultURL : URL(filePath: path))
        } catch {
            // The catalog's own developers still work.
            let note = L10n.text(
                "Die gemeinsamen externen Entwickler konnten nicht gelesen werden. Es gelten die aus dem Katalog: \(error.localizedDescription)",
                en: "Could not read the shared external developers. Using the ones in the catalog: \(error.localizedDescription)")
            FileHandle.standardError.write(Data((note + "\n").utf8))
        }
        try await PureRAW.registerIfNeeded(in: catalog)
        try await ImageEditor.registerIfNeeded(in: catalog)
        return catalog
    }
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
        let catalog = try await options.openWithDevelopers()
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
            if developer.input == .developed {
                print("  \(L10n.text("Bekommt: das entwickelte Foto als TIFF", en: "Gets: the developed photo as a TIFF"))")
                print("  \(L10n.text("TIFF-Kopien:", en: "TIFF copies:")) \(place)")
                continue
            }
            print("  \(L10n.text("Bekommt: das Original", en: "Gets: the original"))")
            print("  \(L10n.text("Ergebnisse:", en: "Results:")) \(place) (\(developer.resultTypes))")
            print("  \(L10n.text("Wartend:", en: "Waiting:")) \(waiting)")
        }
    }
}

struct ExternalSendCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "send",
        abstract: L10n.text(
            "Originale an einen Entwickler übergeben oder entwickelte Fotos als TIFF in einer Bildbearbeitung öffnen.",
            en: "Hand originals to a developer, or open developed photos as TIFFs in an image editor."
        )
    )

    @OptionGroup var options: CatalogOptions

    @Option(
        help: ArgumentHelp(
            L10n.text(
                "Name der App oder ein Teil davon. Entfällt, wenn nur ein RAW-Entwickler eingerichtet ist.",
                en: "The app's name or a part of it. Not needed if only one RAW developer is set up.")))
    var developer: String?

    @OptionGroup var filters: FilterOptions

    @Flag(help: ArgumentHelp(L10n.text("Nur zeigen, was übergeben würde.", en: "Only show what would be handed over.")))
    var dryRun = false

    func run() async throws {
        let catalog = try await options.openWithDevelopers()
        let filter = filters.filter
        guard filter.narrowsWithinScope else {
            throw ValidationError(
                L10n.text(
                    "Bitte mit --search, --min-rating oder --picked eingrenzen, welche Fotos gemeint sind.",
                    en: "Please say which photos are meant with --search, --min-rating or --picked."))
        }
        let wanted = developer
        let (target, ids) = try await catalog.dbPool.read { db in
            // Folio enters an installed Affinity by itself. That must not make the name
            // necessary for those who have one RAW developer.
            let all = try ExternalDeveloper.fetchAll(db).filter { $0.input == .original }
            let target = try wanted.map { try ExternalDeveloper.find(db, named: $0) } ?? (all.count == 1 ? all[0] : nil)
            return (target, try GridPhoto.fetchIds(db, filter: filter))
        }
        guard let target, let developerId = target.id else {
            throw ValidationError(
                L10n.text(
                    "Kein eindeutiger Entwickler. „folio-cli external list“ zeigt, welche eingerichtet sind.",
                    en: "No single developer fits. “folio-cli external list” shows which are set up."))
        }
        if dryRun {
            let photos = try await catalog.dbPool.read { db in try AssetFile.fetch(db, assetIds: ids) }
            for photo in photos { print(photo.fileName) }
            print(
                L10n.text(
                    "\(photos.count) Fotos würden an \(target.name) übergeben.",
                    en: "\(photos.count) photos would be handed to \(target.name)."))
            return
        }
        let result = try await ExternalSender(catalog: catalog).send(assetIds: ids, developerId: developerId)
        print(result.summary)
        for name in result.unreachable {
            print("  \(L10n.text("Nicht erreichbar", en: "Not reachable")): \(name)")
        }
        try finishCommand(incomplete: !result.unreachable.isEmpty, failures: result.failures)
    }
}

struct ExternalCollectCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "collect",
        abstract: L10n.text(
            "Fertige Ergebnisse in den Katalog holen und auf ihr Original stapeln; gesicherte TIFF-Kopien neu einlesen.",
            en: "Bring finished results into the catalog and stack them on their original; read saved TIFF copies again."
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
        let catalog = try await options.openWithDevelopers()
        let collector = ExternalCollector(catalog: catalog)
        let result = try await all ? collector.collectAll() : collector.collect()
        print(result.summary)
        let copies = try await EditedCopyTracker(catalog: catalog).refresh()
        if copies.updated + copies.failed > 0 { print(copies.summary) }
        if copies.young > 0 {
            print(
                L10n.text(
                    "\(copies.young) bearbeitete Kopien werden noch geschrieben",
                    en: "\(copies.young) edited copies still being written"))
        }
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
        try finishCommand(
            incomplete: result.offline > 0 || !result.ambiguous.isEmpty || result.expired > 0 || !result.skippedDevelopers.isEmpty,
            failures: result.failures + copies.failures)
    }
}
