import ArgumentParser
import FolioCatalog
import FolioCore
import FolioImport
import Foundation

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

    static func write(_ catalog: Catalog) async throws {
        let result = try await SidecarWriter(catalog: catalog).run()
        print(result.summary)
        let pending = try await catalog.dbPool.read(SidecarQueue.pendingCount)
        if pending > 0 {
            print(L10n.text("Noch zu schreiben: \(pending)", en: "Still to write: \(pending)"))
        }
        try finishCommand(incomplete: result.failed > 0 || result.offline > 0 || pending > 0, failures: result.failures)
    }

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
        try await SidecarsCommand.printStatus(try options.inspect())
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
        try options.requireTrust()
        try await catalog.dbPool.write { db in try SidecarQueue.setEnabled(db, true) }
        try await SidecarsCommand.write(catalog)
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
        try options.requireTrust()
        let all = all
        let enabled = try await catalog.dbPool.write { db in
            guard try SidecarQueue.isEnabled(db) else { return false }
            if all { try SidecarQueue.queueAll(db) }
            return true
        }
        guard enabled else {
            throw ValidationError(
                L10n.text(
                    "Sidecars sind ausgeschaltet. „folio-cli sidecars on“ schaltet sie ein.",
                    en: "Sidecars are switched off. “folio-cli sidecars on” switches them on."))
        }
        try await SidecarsCommand.write(catalog)
    }
}
