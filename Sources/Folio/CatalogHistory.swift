import AppKit
import FolioCatalog
import FolioCore
import Observation
import UniformTypeIdentifiers

/// Which catalogs were open, the latest first, and with it which one Folio starts with.
///
/// A start with `FOLIO_CATALOG` is a trial: it neither remembers its catalog nor offers
/// the real ones.
struct CatalogHistory {
    enum Start: Equatable {
        /// The catalog has to be there. If it is not, its volume may be missing, and an
        /// empty one in its place would look like a lost library.
        case open(URL)
        /// Nothing was ever opened here, or a trial says where its catalog goes.
        case create(URL)

        var url: URL {
            switch self {
            case .open(let url), .create(let url): url
            }
        }
    }

    static let key = "recentCatalogs"
    static let limit = 10

    var environment = ProcessInfo.processInfo.environment
    var defaults = UserDefaults.standard
    var defaultURL = Catalog.defaultURL
    var trust = CatalogTrust()

    private var trial: URL? {
        guard let path = environment["FOLIO_CATALOG"], !path.isEmpty else { return nil }
        return URL(filePath: path, directoryHint: .isDirectory)
    }

    var start: Start {
        if let trial { return .create(trial) }
        if let last = recent.first { return .open(last) }
        return Catalog.exists(at: defaultURL) ? .open(defaultURL) : .create(defaultURL)
    }

    var recent: [URL] {
        guard trial == nil else { return [] }
        return (defaults.stringArray(forKey: Self.key) ?? []).map { URL(filePath: $0, directoryHint: .isDirectory) }
    }

    /// Puts the catalog at the top, so the next start opens it.
    func note(_ url: URL) {
        let others = recent.filter { !Self.isSame($0, url) }
        save([url] + others.prefix(Self.limit - 1))
    }

    /// Forgets all but the catalog that is open.
    func clear(keeping url: URL?) {
        save(url.map { [$0] } ?? [])
    }

    func save(_ urls: [URL]) {
        guard trial == nil else { return }
        defaults.set(urls.map(\.path), forKey: Self.key)
    }

    static func isSame(_ first: URL, _ second: URL) -> Bool {
        path(first) == path(second)
    }

    /// As the volume spells it, without symbolic links.
    private static func path(_ url: URL) -> String {
        let target = url.standardizedFileURL.resolvingSymlinksInPath()
        let canonical = try? target.resourceValues(forKeys: [.canonicalPathKey]).canonicalPath
        let path = canonical ?? target.path(percentEncoded: false)
        return path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
    }

    /// The variables another instance needs to go on as this one, with the catalog at `url`.
    /// Started through macOS it would inherit none.
    func environment(for url: URL) -> [String: String] {
        var passed = environment.filter { ["FOLIO_SHARED", "FOLIO_LANGUAGE"].contains($0.key) }
        if trial != nil { passed["FOLIO_CATALOG"] = url.path(percentEncoded: false) }
        return passed
    }
}

/// Why no catalog is open.
struct CatalogProblem: Equatable {
    var url: URL
    var isMissing: Bool
    var message: String
}

extension Catalog {
    /// What the window and the menus call the catalog: its file name without the extension.
    static func name(of url: URL) -> String { url.deletingPathExtension().lastPathComponent }

    static var contentType: UTType { UTType(filenameExtension: "folio", conformingTo: .package) ?? .package }
}

/// Creating, opening and switching catalogs. Everything in the model belongs to one
/// catalog, so switching starts Folio anew.
extension AppModel {
    /// Work that quitting would cut off.
    var preventsSwitching: Bool {
        isFinishing || sidecars.writing || busy
    }

    private var busy: Bool {
        isOpeningCatalog || isImporting || isWorkingOnOutput || isExcluding || isPreparingRestore
            || integrityNote?.isRunning == true || editing.running || isCollecting || checkingDuplicates
            || refreshingCopies || activeHandoffs > 0
    }

    /// Stop cancellable batches at their file boundaries. Observe the actual
    /// job lifetimes, including cleanup and non-cancellable writes.
    func finishForTermination() async -> Bool {
        guard !isFinishing, !isPreparingRestore else { return false }
        isFinishing = true
        switching?.cancel()
        develop.commit()
        cancelImport()
        editing.cancel()
        output.cancel()
        analysisTask?.cancel()
        await analysisTask?.value
        while busy {
            await withCheckedContinuation { done in
                _ = withObservationTracking { busy } onChange: { done.resume() }
            }
        }
        // A completion can enqueue another save behind the one we awaited.
        while let write = pendingWrite {
            await write.value
            if pendingWrite == write { break }
        }
        await editRenderTask?.value
        await sidecars.finish()
        if isBackupDue { await backUpBeforeQuitting() }
        guard await relaunchForNextCatalog() else {
            isFinishing = false
            sidecars.resume()
            startAnalysis()
            followEditedCopies()
            if handoffs.open > 0 { scheduleCollect(after: 1) }
            return false
        }
        await endCatalogSession()
        return true
    }

    /// The recent catalogs other than the open one.
    var otherCatalogs: [URL] {
        recentCatalogs.filter { url in !(catalog.map { CatalogHistory.isSame($0.url, url) } ?? false) }
    }

    /// The name, with the folder if another recent catalog has the same name.
    func menuTitle(of url: URL) -> String {
        let name = Catalog.name(of: url)
        let namesakes = recentCatalogs.filter { Catalog.name(of: $0) == name }
        guard namesakes.count > 1 else { return name }
        let folder = url.deletingLastPathComponent().path(percentEncoded: false) as NSString
        return "\(name) – \(folder.abbreviatingWithTildeInPath)"
    }

    func chooseCatalogToOpen() {
        let panel = NSOpenPanel()
        // Without Folio in Applications macOS takes a catalog for a folder.
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowedContentTypes = [Catalog.contentType]
        panel.directoryURL = (catalog?.url ?? catalogProblem?.url ?? history.defaultURL).deletingLastPathComponent()
        panel.prompt = L10n.text("Öffnen", en: "Open")
        panel.message = L10n.text("Einen Folio-Katalog (.folio) auswählen.", en: "Choose a Folio catalog (.folio).")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        open(catalogAt: url)
    }

    func chooseNewCatalog() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [Catalog.contentType]
        panel.canCreateDirectories = true
        panel.directoryURL = (catalog?.url ?? history.defaultURL).deletingLastPathComponent()
        panel.nameFieldStringValue = L10n.text("Neuer Katalog", en: "New Catalog")
        panel.prompt = L10n.text("Anlegen", en: "Create")
        panel.message = L10n.text(
            "Name und Ort des neuen Katalogs. Deine Fotos bleiben, wo sie sind.",
            en: "Name and place of the new catalog. Your photos stay where they are.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        create(catalogAt: url)
    }

    func create(catalogAt url: URL) {
        guard maySwitch() else { return }
        do {
            try Catalog.create(at: url)
            try history.trust.trust(url)
            open(catalogAt: url)
        } catch {
            errorMessage = L10n.text(
                "Der Katalog konnte nicht angelegt werden: \(error.localizedDescription)",
                en: "Could not create the catalog: \(error.localizedDescription)")
        }
    }

    /// Opens the catalog, from the menu, the Finder or the page shown without a catalog.
    func open(catalogAt url: URL) {
        guard Catalog.exists(at: url) else {
            errorMessage = CatalogError.notACatalog(url).localizedDescription
            return
        }
        guard let catalog else {
            // At launch and while another one is being opened, `openCatalog` takes over.
            requestedCatalog = url
            if catalogProblem != nil { Task { await openCatalog() } }
            return
        }
        guard !CatalogHistory.isSame(catalog.url, url), maySwitch() else { return }
        // The open catalog is given up only for one that can be opened.
        switching?.cancel()
        switching = Task {
            do {
                try await Task.detached(priority: .userInitiated) { try Catalog.check(url) }.value
                // Something may have started in the meantime, or another catalog was chosen.
                guard !Task.isCancelled, maySwitch() else { return }
                nextCatalog = url
                quit()
            } catch {
                if !Task.isCancelled { errorMessage = error.localizedDescription }
            }
        }
    }

    /// Tries the catalog again that could not be opened.
    func retryCatalog() {
        guard let problem = catalogProblem else { return }
        requestedCatalog = problem.url
        Task { await openCatalog() }
    }

    func clearRecentCatalogs() {
        history.clear(keeping: catalog?.url)
        recentCatalogs = history.recent
    }

    private func maySwitch() -> Bool {
        guard preventsSwitching else { return true }
        errorMessage = L10n.text(
            "Folio arbeitet noch. Warte vor dem Katalogwechsel, bis die laufenden Aufträge fertig sind.",
            en: "Folio is still working. Wait for the current jobs to finish before switching catalogs.")
        return false
    }

    /// Starts Folio again for `nextCatalog`. The caller quits afterwards, so if this
    /// fails, the open catalog stays.
    func relaunchForNextCatalog() async -> Bool {
        guard let next = nextCatalog else { return true }
        let before = history.recent
        history.note(next)
        do {
            try await relaunch(history.environment(for: next))
            return true
        } catch {
            history.save(before)
            nextCatalog = nil
            errorMessage = L10n.text(
                "Folio konnte nicht neu starten: \(error.localizedDescription)",
                en: "Folio could not restart: \(error.localizedDescription)")
            return false
        }
    }

    static func startAnotherInstance(_ environment: [String: String]) async throws {
        let bundle = Bundle.main.bundleURL
        if bundle.pathExtension == "app" {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true
            configuration.environment = environment
            _ = try await NSWorkspace.shared.openApplication(at: bundle, configuration: configuration)
        } else if let program = Bundle.main.executableURL {
            // Started from the Terminal with `swift run`.
            let process = Process()
            process.executableURL = program
            process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
            try process.run()
        }
    }
}
