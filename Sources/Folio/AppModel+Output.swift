import AppKit
import FolioCatalog
import FolioCore
import FolioImport
import Foundation
import GRDB

/// A line about work that leaves the catalog: an export, smart previews, sidecars,
/// a backup.
struct OutputNote: Equatable {
    var text: String
    var isProblem = false
    var isRunning = false
    /// File names and messages for the tooltip.
    var details: [String] = []
    /// A folder the note can show in the Finder.
    var folder: URL?
}

/// When the catalog is backed up by itself.
enum BackupSchedule: String, CaseIterable, Identifiable {
    case never, daily, weekly, everyQuit

    var id: String { rawValue }

    var title: String {
        switch self {
        case .never: L10n.text("Nie", en: "Never")
        case .daily: L10n.text("Einmal am Tag", en: "Once a day")
        case .weekly: L10n.text("Einmal in der Woche", en: "Once a week")
        case .everyQuit: L10n.text("Bei jedem Beenden", en: "Every time Folio quits")
        }
    }

    /// The least time between two backups.
    var interval: TimeInterval? {
        switch self {
        case .never: nil
        case .daily: 20 * 3600
        case .weekly: 6.5 * 86_400
        case .everyQuit: 0
        }
    }
}

extension AppModel {
    static let exportOptionsKey = "exportOptions"
    static let exportFolderKey = "exportFolder"
    static let backupScheduleKey = "backupSchedule"
    static let backupKeepCountKey = "backupKeepCount"
    static let backupFolderKey = "backupFolder"
    static let backupKeepChoices = [3, 5, 10, 20, 50]
    /// A smart preview command for more photos than this asks first.
    static let unconfirmedSmartPreviewCount = 200
    /// So does a command that makes thumbnails again.
    static let unconfirmedThumbnailCount = 500

    static var storedExportOptions: ExportOptions {
        UserDefaults.standard.data(forKey: exportOptionsKey)
            .flatMap { try? JSONDecoder().decode(ExportOptions.self, from: $0) } ?? ExportOptions()
    }

    /// The spec's default: a backup when the app quits, here at most once a week.
    static var storedBackupSchedule: BackupSchedule {
        UserDefaults.standard.string(forKey: backupScheduleKey).flatMap(BackupSchedule.init(rawValue:)) ?? .weekly
    }

    static var storedBackupKeepCount: Int {
        let value = UserDefaults.standard.integer(forKey: backupKeepCountKey)
        return backupKeepChoices.contains(value) ? value : 10
    }

    /// Called once the catalog is open.
    func startOutputWork() {
        guard let catalog else { return }
        refreshBackups()
        measureSmartPreviews()
        // Sidecars follow the catalog: whenever something lands on the list of
        // sidecars to write, and they are switched on, they are written shortly after.
        sidecars.run = { try await SidecarWriter(catalog: catalog).run() }
        sidecarObservation = Task { [weak self] in
            let observation = ValueObservation.tracking { db in
                (try SidecarQueue.isEnabled(db), try SidecarQueue.pendingCount(db), try SidecarQueue.revision(db))
            }
            do {
                for try await (enabled, pending, revision) in observation.values(in: catalog.dbPool) {
                    guard let self else { return }
                    self.sidecars.update(enabled: enabled, pending: pending, revision: revision)
                }
            } catch { self?.sidecars.report(error) }
        }
    }

    // MARK: Export

    /// Opens the export sheet for the selection, or for every photo shown if nothing
    /// is selected.
    func beginExport() {
        let targets = commandTargets
        exportTargets = targets.isEmpty ? items.map(\.id) : targets
        guard !exportTargets.isEmpty else { return }
        showsExportSheet = true
    }

    /// Asks for the folder and exports the photos of the sheet into it.
    func chooseFolderAndExport() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = L10n.text("Exportieren", en: "Export")
        panel.message = L10n.text(
            "Ordner für die exportierten Fotos wählen", en: "Choose the folder for the exported photos")
        if let last = UserDefaults.standard.string(forKey: Self.exportFolderKey) {
            panel.directoryURL = URL(fileURLWithPath: last, isDirectory: true)
        }
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        UserDefaults.standard.set(folder.path, forKey: Self.exportFolderKey)
        showsExportSheet = false
        export(exportTargets, to: folder)
    }

    func export(_ assetIds: [Int64], to folder: URL) {
        guard let catalog, !assetIds.isEmpty, !isWorkingOnOutput else { return }
        let options = exportOptions
        let total = assetIds.count
        isWorkingOnOutput = true
        outputNote = OutputNote(
            text: L10n.text("Exportiere \(Texts.photoCount(total)) …", en: "Exporting \(Texts.photoCount(total)) …"),
            isRunning: true)
        output.task = Task { [weak self] in
            do {
                let result = try await Exporter(catalog: catalog).run(assetIds: assetIds, options: options, to: folder) {
                    progress in
                    Task { @MainActor in
                        guard let self, self.isWorkingOnOutput else { return }
                        let done = progress.exported + progress.offline + progress.failed
                        self.outputNote = OutputNote(
                            text: L10n.text("Exportiere \(Texts.position(done, of: total)) …", en: "Exporting \(Texts.position(done, of: total)) …"),
                            isRunning: true)
                    }
                }
                self?.isWorkingOnOutput = false
                self?.outputNote = OutputNote(
                    text: result.summary, isProblem: result.failed + result.offline > 0, details: result.failures,
                    folder: result.exported > 0 ? folder : nil)
            } catch is CancellationError {
                self?.isWorkingOnOutput = false
                self?.outputNote = OutputNote(text: L10n.text("Export abgebrochen", en: "Export cancelled"), folder: folder)
            } catch {
                self?.isWorkingOnOutput = false
                self?.outputNote = OutputNote(text: error.localizedDescription, isProblem: true)
            }
        }
    }

    func cancelOutputWork() {
        output.task?.cancel()
    }

    // MARK: Smart previews

    /// A menu command: for the selection, or for every photo shown if nothing is selected.
    func requestSmartPreviews() {
        let targets = commandTargets
        let ids = targets.isEmpty ? items.map(\.id) : targets
        guard !ids.isEmpty else { return }
        if targets.isEmpty || ids.count > Self.unconfirmedSmartPreviewCount {
            smartPreviewsPendingConfirmation = ids
        } else {
            makeSmartPreviews(ids)
        }
    }

    func makeSmartPreviews(_ assetIds: [Int64]) {
        guard let catalog, !assetIds.isEmpty, !isWorkingOnOutput else { return }
        let total = assetIds.count
        isWorkingOnOutput = true
        outputNote = OutputNote(
            text: L10n.text("Erstelle Smart-Vorschauen …", en: "Making smart previews …"), isRunning: true)
        output.task = Task { [weak self] in
            do {
                let result = try await SmartPreviewGenerator(catalog: catalog).run(assetIds: assetIds) { progress in
                    Task { @MainActor in
                        guard let self, self.isWorkingOnOutput else { return }
                        let done = progress.created + progress.existing + progress.offline + progress.failed
                        self.outputNote = OutputNote(
                            text: L10n.text(
                                "Erstelle Smart-Vorschauen: \(Texts.position(done, of: total)) …",
                                en: "Making smart previews: \(Texts.position(done, of: total)) …"),
                            isRunning: true)
                    }
                }
                self?.outputNote = OutputNote(
                    text: result.summary, isProblem: result.failed + result.offline > 0, details: result.failures)
            } catch is CancellationError {
                self?.outputNote = OutputNote(
                    text: L10n.text("Smart-Vorschauen abgebrochen", en: "Smart previews cancelled"))
            } catch {
                self?.outputNote = OutputNote(text: error.localizedDescription, isProblem: true)
            }
            self?.isWorkingOnOutput = false
            self?.measureSmartPreviews()
            // Developed photos that waited for their volume can be rendered now.
            self?.startEditRendering()
        }
    }

    func measureSmartPreviews() {
        guard let previews = catalog?.previews else { return }
        Task { [weak self] in
            let usage = await Task.detached(priority: .utility) { previews.smartUsage() }.value
            self?.smartPreviewUsage = usage
        }
    }

    func clearSmartPreviews() {
        guard let previews = catalog?.previews else { return }
        Task { [weak self] in
            await Task.detached(priority: .utility) { _ = previews.clearSmart() }.value
            self?.measureSmartPreviews()
        }
    }

    // MARK: Thumbnails

    /// A menu command: makes the thumbnails of the selection again, or of every photo
    /// shown if nothing is selected. Large orders and those for the whole view ask first.
    func requestThumbnails() {
        let targets = commandTargets
        let order = PreviewOrder(
            level: .thumbnail, assetIds: targets.isEmpty ? items.map(\.id) : targets, isWholeView: targets.isEmpty)
        guard !order.assetIds.isEmpty else { return }
        if order.isWholeView || order.assetIds.count > Self.unconfirmedThumbnailCount {
            previewsPendingConfirmation = order
        } else {
            rebuildThumbnails(order.assetIds)
        }
    }

    func rebuildThumbnails(_ assetIds: [Int64]) {
        guard let catalog, !assetIds.isEmpty, !isWorkingOnOutput else { return }
        isWorkingOnOutput = true
        outputNote = OutputNote(
            text: L10n.text("Erstelle Miniaturen neu …", en: "Making thumbnails again …"), isRunning: true)
        output.task = Task { [weak self] in
            do {
                let result = try await ThumbnailRebuilder(catalog: catalog).run(assetIds: assetIds) { progress in
                    Task { @MainActor in
                        guard let self, self.isWorkingOnOutput, !progress.isFinished else { return }
                        self.outputNote = OutputNote(text: progress.summary, isRunning: true)
                        // A long run shows what it has done so far every few seconds.
                        if progress.rebuilt > 0, Date.now.timeIntervalSince(self.thumbnailsRefreshedAt) > 3 {
                            self.thumbnailsChanged()
                        }
                    }
                }
                self?.outputNote = OutputNote(
                    text: result.summary, isProblem: result.failed + result.offline > 0, details: result.failures)
            } catch is CancellationError {
                self?.outputNote = OutputNote(
                    text: L10n.text(
                        "Miniaturen abgebrochen. Was fertig ist, bleibt.",
                        en: "Thumbnails cancelled. What is done stays."))
            } catch {
                self?.outputNote = OutputNote(text: error.localizedDescription, isProblem: true)
            }
            self?.isWorkingOnOutput = false
            self?.thumbnailsChanged()
            // The analysis of these photos was forgotten with their old thumbnails.
            self?.startAnalysis()
        }
    }

    /// Thumbnails were written anew under their old names: forgets the ones kept in
    /// memory and has the grid read those it shows again.
    func thumbnailsChanged() {
        ThumbnailLoader.shared.forgetAll()
        thumbnailsRefreshedAt = .now
        thumbnailGeneration += 1
    }

    // MARK: Sidecars

    func setWritesSidecars(_ enabled: Bool) {
        writeCatalog { db in try SidecarQueue.setEnabled(db, enabled) }
    }

    // MARK: Backups

    var backupDirectory: URL? {
        if let backupFolderPath, !backupFolderPath.isEmpty {
            return URL(fileURLWithPath: backupFolderPath, isDirectory: true)
        }
        return catalog.map { CatalogBackup.directory(of: $0.url) }
    }

    var lastBackupDate: Date? {
        backups.first?.date
    }

    /// True if quitting now should write a backup first.
    var isBackupDue: Bool {
        guard catalog != nil, !skipsBackupOnQuit, let interval = backupSchedule.interval else { return false }
        guard let last = lastBackupDate else { return true }
        return Date.now.timeIntervalSince(last) >= interval
    }

    func refreshBackups() {
        guard let catalog, let directory = backupDirectory else { return }
        Task { [weak self] in
            let found = await Task.detached(priority: .utility) {
                CatalogBackup.list(in: directory, for: catalog.url)
            }.value
            guard self?.backupDirectory == directory else { return }
            self?.backups = found
        }
    }

    func chooseBackupFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = L10n.text("Wählen", en: "Choose")
        panel.message = L10n.text("Ordner für die Katalog-Backups wählen", en: "Choose the folder for catalog backups")
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        backupFolderPath = folder.path
    }

    /// Writes a backup and removes the ones beyond the number to keep.
    @discardableResult
    func writeBackup() async -> Bool {
        guard let catalog, let directory = backupDirectory else { return false }
        let keep = backupKeepCount
        do {
            try await Task.detached(priority: .userInitiated) {
                _ = try CatalogBackup.create(catalog, in: directory)
                CatalogBackup.prune(in: directory, for: catalog.url, keep: keep)
            }.value
            return true
        } catch {
            integrityNote = OutputNote(
                text: L10n.text(
                    "Backup fehlgeschlagen: \(error.localizedDescription)",
                    en: "Backup failed: \(error.localizedDescription)"),
                isProblem: true)
            return false
        }
    }

    func backUpNow() {
        guard integrityNote?.isRunning != true else { return }
        integrityNote = OutputNote(text: L10n.text("Schreibe Backup …", en: "Writing backup …"), isRunning: true)
        Task { [weak self] in
            guard let self else { return }
            if await self.writeBackup() {
                self.integrityNote = OutputNote(text: L10n.text("Backup geschrieben", en: "Backup written"))
            }
            self.refreshBackups()
        }
    }

    func backUpBeforeQuitting() async {
        await writeBackup()
    }

    /// Runs SQLite's own check on the catalog.
    func checkCatalog() {
        guard let catalog, integrityNote?.isRunning != true else { return }
        integrityNote = OutputNote(text: L10n.text("Prüfe den Katalog …", en: "Checking the catalog …"), isRunning: true)
        Task { [weak self] in
            do {
                let problems = try await Task.detached(priority: .userInitiated) {
                    try CatalogBackup.problems(of: catalog)
                }.value
                let findings =
                    problems.count == 1
                    ? L10n.text("1 Meldung", en: "1 finding")
                    : L10n.text("\(problems.count) Meldungen", en: "\(problems.count) findings")
                self?.integrityNote =
                    problems.isEmpty
                    ? OutputNote(text: L10n.text("Der Katalog ist in Ordnung.", en: "The catalog is sound."))
                    : OutputNote(
                        text: L10n.text(
                            "Der Katalog ist beschädigt (\(findings)). Stelle ein Backup wieder her.",
                            en: "The catalog is damaged (\(findings)). Restore a backup."),
                        isProblem: true, details: problems)
            } catch {
                self?.integrityNote = OutputNote(text: error.localizedDescription, isProblem: true)
            }
        }
    }

    /// Notes the backup to go back to and quits: it takes the catalog's place when
    /// Folio starts the next time. The catalog as it is now is kept with the backups.
    func restore(_ backup: CatalogBackup.Entry) {
        guard let catalog, !isPreparingRestore, integrityNote?.isRunning != true else { return }
        isPreparingRestore = true
        integrityNote = OutputNote(
            text: L10n.text("Prüfe und kopiere das Backup …", en: "Checking and copying the backup …"),
            isRunning: true)
        Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    try CatalogBackup.stageRestore(of: backup.url, catalogURL: catalog.url)
                }.value
                // The old database will be archived during installation.
                skipsBackupOnQuit = true
                isPreparingRestore = false
                integrityNote = nil
                NSApp.terminate(nil)
            } catch {
                isPreparingRestore = false
                integrityNote = OutputNote(text: error.localizedDescription, isProblem: true)
            }
        }
    }
}
