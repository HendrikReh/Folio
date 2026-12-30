import ArgumentParser
import FolioCatalog
import FolioCore
import FolioImport
import Foundation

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

    @Option(help: ArgumentHelp(L10n.text("Bit je Farbkanal für PNG.", en: "Bits per channel for PNG.")))
    var pngDepth: ExportOptions.PNGDepth = .eight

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

    @Flag(
        name: .customLong("private"),
        help: ArgumentHelp(
            L10n.text(
                "Dateien nummerieren, Metadaten aus Foto und Katalog weglassen und --name und --watermark ignorieren. Bildinhalte bleiben erkennbar.",
                en: "Number files, omit photo and catalog metadata and ignore --name and --watermark. Picture content remains visible.")))
    var sharesPrivately = false

    @Flag(help: ArgumentHelp(L10n.text("Keine Metadaten mitgeben.", en: "Include no metadata.")))
    var noMetadata = false

    @Flag(help: ArgumentHelp(L10n.text("Den Aufnahmeort weglassen.", en: "Leave out the location.")))
    var noLocation = false

    @Flag(help: ArgumentHelp(L10n.text("Die Namen der Personen weglassen.", en: "Leave out the names of people.")))
    var noPeople = false

    func run() async throws {
        let catalog = try options.inspect()
        try options.requireTrust()
        let ids = try await selection.assetIds(in: catalog)
        var export = ExportOptions()
        export.format = format
        export.longEdge = longEdge
        export.quality = Double(min(max(quality, 1), 100)) / 100
        export.pngDepth = pngDepth
        export.colorProfile = profile
        export.sharpening = min(max(sharpen, 0), 100)
        export.nameTemplate = name
        export.watermark = watermark
        export.includesMetadata = !noMetadata
        export.includesLocation = !noLocation
        export.includesPeople = !noPeople
        export.sharesPrivately = sharesPrivately
        let folder = URL(typedPath: to)
        let printer = ProgressPrinter()
        let result = try await Exporter(catalog: catalog).run(assetIds: ids, options: export, to: folder) { progress in
            printer.print("\(progress.exported + progress.offline + progress.failed)/\(progress.total)")
        }
        printer.finish(result.summary)
        try finishCommand(incomplete: result.failed > 0 || result.offline > 0, failures: result.failures)
    }
}

extension ExportOptions.Format: ExpressibleByArgument {}
extension ExportOptions.ColorProfile: ExpressibleByArgument {}
extension ExportOptions.PNGDepth: ExpressibleByArgument {}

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
        printer.finish(result.summary)
        try finishCommand(incomplete: result.failed > 0 || result.offline > 0, failures: result.failures)
    }
}
