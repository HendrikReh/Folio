import AppKit
import FolioCatalog
import FolioCore
import FolioImport
import GRDB
import UniformTypeIdentifiers

/// Stacks and external developers: stacking by hand, handing originals to a developer,
/// bringing its results back and keeping the list of developers.
extension AppModel {
    /// A hand-over of more photos than this asks first.
    private static let unconfirmedHandoffCount = 50

    // MARK: Stacks

    var canStack: Bool { viewMode == .grid && selectedIDs.count >= 2 }

    var canUnstack: Bool {
        commandTargets.contains { (photo(withID: $0)?.stackCount ?? 0) > 1 }
    }

    /// Puts the selected photos into one stack. A stack among them keeps its cover;
    /// otherwise the first of the photos goes on top.
    func stackTargets() {
        guard canStack else { return }
        let ids = inGridOrder(Array(selectedIDs))
        writeCatalog { db in _ = try PhotoStack.group(db, assetIds: ids) }
    }

    func unstackTargets() {
        guard canUnstack else { return }
        write { db, ids in try PhotoStack.ungroup(db, assetIds: ids) }
    }

    // MARK: Handing out

    /// Hands the originals of the selection, or of the photo in the loupe, to the
    /// developer. Many photos ask first: the app on the other side starts working at once.
    func sendTargets(to developer: ExternalDeveloper) {
        let ids = commandTargets
        guard !ids.isEmpty else { return }
        let order = HandoffOrder(developer: developer, assetIds: ids)
        if ids.count > Self.unconfirmedHandoffCount {
            handoffPendingConfirmation = order
        } else {
            send(order)
        }
    }

    func send(_ order: HandoffOrder) {
        guard let catalog, let developerId = order.developer.id else { return }
        Task { [weak self] in
            do {
                let result = try await ExternalSender(catalog: catalog)
                    .send(assetIds: order.assetIds, developerId: developerId)
                self?.externalNote = ExternalNote(
                    text: result.summary, isProblem: !result.unreachable.isEmpty, details: result.unreachable)
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    // MARK: Bringing results back

    /// Looks for results now. `quiet` is for the looks the folder watcher starts:
    /// they only speak up when there is news.
    func collectExternalResults(quiet: Bool = false) {
        guard let catalog else { return }
        guard !isCollecting else {
            collectWasAsked = true
            return
        }
        isCollecting = true
        var collector = ExternalCollector(catalog: catalog)
        collector.previewLevel = importPreviewLevel

        Task { [self] in
            do {
                let result = try await collector.collect()
                if !quiet || result.hasNews {
                    externalNote = ExternalNote(
                        text: result.summary,
                        isProblem: !result.ambiguous.isEmpty || !result.failures.isEmpty,
                        details: result.ambiguous + result.failures)
                }
                if result.collected > 0 { finishImport() }
                // Files that were still being written get a second look.
                if result.young > 0 { scheduleCollect(after: collector.settleTime + 1) }
            } catch {
                errorMessage = L10n.text(
                    "Ergebnisse konnten nicht abgeholt werden: \(error.localizedDescription)",
                    en: "Could not collect the results: \(error.localizedDescription)"
                )
            }
            isCollecting = false
            refreshWatcher()
            if collectWasAsked {
                collectWasAsked = false
                scheduleCollect(after: 1)
            }
        }
    }

    /// Stops waiting for anything that is out. Results can still be brought in later
    /// with `folio-cli external collect --all`.
    func stopWaitingForResults() {
        writeCatalog { db in try ExternalHandoff.removeAll(db) }
    }

    func dismissExternalNote() {
        externalNote = nil
    }

    func scheduleCollect(after seconds: TimeInterval) {
        collectTask?.cancel()
        collectTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.collectExternalResults(quiet: true)
        }
    }

    /// Called when the number of originals that are out changed.
    func handoffsDidChange(hadOpen: Bool) {
        // Results may have come in while Folio was not running.
        if handoffs.open > 0, !hadOpen { scheduleCollect(after: 1) }
        refreshWatcher()
    }

    /// Watches the folders where results are expected for as long as originals are out.
    func refreshWatcher() {
        watchTask?.cancel()
        guard let catalog, handoffs.open > 0 else {
            folderWatcher = nil
            return
        }
        watchTask = Task { [weak self] in
            let folders = (try? await ExternalCollector(catalog: catalog).watchFolders()) ?? []
            guard !Task.isCancelled, let self else { return }
            let paths = folders.map(\.path)
            guard paths != self.folderWatcher?.paths else { return }
            self.folderWatcher = paths.isEmpty
                ? nil
                : FolderWatcher(paths: paths) { [weak self] in
                    Task { @MainActor in self?.scheduleCollect(after: 2) }
                }
        }
    }

    // MARK: The list of developers

    /// Enters an installed PureRAW the first time a catalog is opened.
    func registerPureRAW() {
        writeDevelopers { catalog in _ = try await PureRAW.registerIfNeeded(in: catalog) }
    }

    /// Changes the developers in the catalog, then the list all catalogs share.
    private func writeDevelopers(_ change: @escaping @Sendable (Catalog) async throws -> Void) {
        guard let catalog else { return }
        let shared = shared
        enqueueWrite {
            try await change(catalog)
            try await Task.detached { try shared?.syncDevelopers(with: catalog) }.value
        }
    }

    func addDeveloper() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications", directoryHint: .isDirectory)
        panel.allowsMultipleSelection = false
        panel.prompt = L10n.text("Hinzufügen", en: "Add")
        panel.message = L10n.text(
            "App auswählen, die Originale entwickelt, z. B. DxO PureRAW.",
            en: "Choose an app that develops originals, e.g. DxO PureRAW."
        )
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let name = url.deletingPathExtension().lastPathComponent
        writeDevelopers { catalog in
            try await catalog.dbPool.write { db in
                var developer = ExternalDeveloper(name: name, appPath: url.path)
                try developer.insert(db)
            }
        }
    }

    func save(_ developer: ExternalDeveloper) {
        writeDevelopers { catalog in try await catalog.dbPool.write { db in try developer.update(db) } }
    }

    func removeDeveloper(_ developer: ExternalDeveloper) {
        writeDevelopers { catalog in try await catalog.dbPool.write { db in _ = try developer.delete(db) } }
    }

    /// Asks for the folder the developer writes everything to.
    func chooseOutputFolder(for developer: ExternalDeveloper) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = L10n.text("Auswählen", en: "Choose")
        panel.message = L10n.text(
            "Ordner, in den \(developer.name) seine Ergebnisse schreibt.",
            en: "The folder \(developer.name) writes its results to."
        )
        guard panel.runModal() == .OK, let url = panel.url else { return }
        var changed = developer
        changed.outputKind = .fixedFolder
        changed.outputPath = url.path
        save(changed)
    }

    // MARK: The grid's context menu

    /// The menu for a right-click on a photo in the grid. The grid has selected the
    /// photo under the pointer before it asks.
    func makeGridContextMenu() -> NSMenu? {
        guard !commandTargets.isEmpty else { return nil }
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(ActionMenuItem(L10n.text("In der Lupe öffnen", en: "Open in Loupe")) { [weak self] in
            self?.perform(.showLoupe)
        })
        menu.addItem(.separator())

        for turn in DevelopSettings.QuarterTurn.allCases {
            menu.addItem(ActionMenuItem(turn.title) { [weak self] in self?.perform(.rotate(turn)) })
        }
        menu.addItem(.separator())

        let colors = NSMenu()
        for label in PhotoColor.allCases {
            colors.addItem(ActionMenuItem(label.title) { [weak self] in self?.perform(.colorLabel(label)) })
        }
        menu.addItem(withTitle: PhotoColor.menuTitle, action: nil, keyEquivalent: "").submenu = colors
        let editIn = NSMenuItem(title: L10n.text("Bearbeiten in", en: "Edit In"), action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        submenu.autoenablesItems = false
        for developer in developers {
            submenu.addItem(ActionMenuItem(developer.name) { [weak self] in self?.sendTargets(to: developer) })
        }
        editIn.submenu = submenu
        editIn.isEnabled = !developers.isEmpty
        menu.addItem(editIn)
        menu.addItem(.separator())

        menu.addItem(ActionMenuItem(L10n.text("Stapeln", en: "Stack"), enabled: canStack) { [weak self] in
            self?.perform(.stack)
        })
        menu.addItem(ActionMenuItem(L10n.text("Stapel auflösen", en: "Unstack"), enabled: canUnstack) { [weak self] in
            self?.perform(.unstack)
        })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(L10n.text("Stichwörter …", en: "Keywords …")) { [weak self] in
            self?.perform(.editKeywords)
        })
        menu.addItem(ActionMenuItem(L10n.text("Titel und Beschreibung …", en: "Title and Description …")) {
            [weak self] in
            self?.perform(.editCaption)
        })
        return menu
    }
}

/// A menu item that runs a closure.
final class ActionMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, enabled: Bool = true, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
        isEnabled = enabled
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    @objc private func run() {
        handler()
    }
}

/// Tells when something changes in a set of folders, with FSEvents. Changes within a
/// second arrive as one call, on the main queue.
final class FolderWatcher {
    let paths: [String]
    private let onChange: () -> Void
    private var stream: FSEventStreamRef?

    init(paths: [String], onChange: @escaping () -> Void) {
        self.paths = paths
        self.onChange = onChange

        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil,
            copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue().onChange()
        }
        stream = FSEventStreamCreate(
            nil, callback, &context, paths as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer))
        if let stream {
            FSEventStreamSetDispatchQueue(stream, .main)
            FSEventStreamStart(stream)
        }
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
