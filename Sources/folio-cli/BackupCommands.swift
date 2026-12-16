import ArgumentParser
import FolioCatalog
import FolioCore
import Foundation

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

    @Option(help: ArgumentHelp(L10n.text("So viele Backups dieses Katalogs behalten.", en: "Keep this many backups of this catalog.")))
    var keep: Int?

    func run() async throws {
        let catalog = try options.open()
        let directory = folder.directory(for: catalog.url)
        let url = try CatalogBackup.create(catalog, in: directory)
        print(L10n.text("Backup geschrieben: \(url.path)", en: "Backup written: \(url.path)"))
        if let keep {
            let removed = CatalogBackup.prune(in: directory, for: catalog.url, keep: keep)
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
        let backups = CatalogBackup.list(in: folder.directory(for: catalogURL), for: catalogURL)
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
            "Integrität und Folio-Schema des Katalogs oder eines Backups prüfen.",
            en: "Check the integrity and Folio schema of the catalog or a backup."))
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
            throw ValidationError(L10n.text("Prüfung fehlgeschlagen.", en: "Verification failed."))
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
        let catalog = try CatalogBackup.restore(
            of: URL(filePath: (file as NSString).expandingTildeInPath), catalogURL: catalogURL)
        let stats = try await catalog.dbPool.read { db in try CatalogStats.fetch(db) }
        print(
            L10n.text(
                "Wiederhergestellt: \(stats.assets) Fotos. Der vorige Katalog liegt bei den Backups.",
                en: "Restored: \(stats.assets) photos. The previous catalog is kept with the backups."))
    }
}
