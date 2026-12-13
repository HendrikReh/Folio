import AppKit
import FolioCatalog
import FolioCore
import FolioImport
import GRDB
import Observation

enum SidebarSelection: Hashable {
    case all
    case folder(Int64)
    case collection(Int64)
}

/// What the alert that asks for a collection's name is for.
enum CollectionPrompt: Equatable {
    case newManual
    case newSmart
    case rename(Int64)
}

enum ViewMode: Hashable {
    case grid
    case loupe
}

@MainActor
@Observable
final class AppModel {
    private(set) var catalog: Catalog?
    private(set) var folders: [FolderSummary] = []
    private(set) var collections: [CollectionSummary] = []
    private(set) var items: [GridPhoto] = []
    private(set) var importProgress: ImportProgress?
    private(set) var isImporting = false
    var errorMessage: String?

    /// The language of the interface, chosen in the settings window and remembered.
    var language: AppLanguage = AppModel.startLanguage {
        didSet {
            guard oldValue != language else { return }
            L10n.language = language
            UserDefaults.standard.set(language.rawValue, forKey: Self.languageKey)
        }
    }

    /// The photos selected in the grid. Ratings and flags set in the grid go to these.
    private(set) var selectedIDs: Set<Int64> = []
    /// The photo the loupe shows, and the one clicked last in the grid.
    private(set) var focusedID: Int64? {
        didSet {
            guard oldValue != focusedID else { return }
            if let focusedID, let index = indexByID[focusedID] { lastFocusedIndex = index }
            loadFocusedDetail()
        }
    }
    private(set) var focusedDetail: PhotoDetail?
    private(set) var viewMode = ViewMode.grid

    private(set) var timeline: [TimelineBucket] = []
    private(set) var facets = FilterFacets()
    var showsTimeline = true

    var selection: SidebarSelection? = .all {
        didSet {
            guard oldValue != selection else { return }
            // A selection made elsewhere must not carry over: the delete key would take
            // those photos out of the collection the user has just opened. The loupe
            // keeps its photo and moves on by itself if the new scope lacks it.
            if viewMode == .grid {
                selectedIDs = []
                focusedID = nil
            }
            applyScope()
        }
    }

    /// What the grid shows. The sidebar sets the scope (folder, collection or the rule of
    /// a smart collection), the filter bar and the timeline set the rest.
    var filter = PhotoFilter() {
        didSet {
            guard oldValue != filter else { return }
            observeItems()
            if oldValue.withoutCaptureRange != filter.withoutCaptureRange { observeTimeline() }
            if oldValue.scope != filter.scope { observeFacets() }
        }
    }

    /// The name alert for collections, and the text typed into it.
    var collectionPrompt: CollectionPrompt?
    var collectionNameDraft = ""
    /// The collection the delete confirmation asks about.
    var collectionPendingDeletion: CollectionSummary?

    /// The text field's content. It reaches `filter.text` after a short pause in typing,
    /// so the grid is not fetched again for every keystroke.
    var searchText = "" {
        didSet {
            guard oldValue != searchText else { return }
            searchTask?.cancel()
            let text = searchText
            searchTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                self?.filter.text = text
            }
        }
    }

    var totalCount: Int { folders.reduce(0) { $0 + $1.assetCount } }

    /// Number of photos in the selected folder or collection, or in the whole catalog.
    var scopeCount: Int {
        switch selection {
        case .folder(let id): folders.first { $0.id == id }?.assetCount ?? 0
        case .collection(let id): collections.first { $0.id == id }?.photoCount ?? 0
        case .all, .none: totalCount
        }
    }

    @ObservationIgnored private var foldersTask: Task<Void, Never>?
    @ObservationIgnored private var collectionsTask: Task<Void, Never>?
    @ObservationIgnored private var itemsTask: Task<Void, Never>?
    @ObservationIgnored private var timelineTask: Task<Void, Never>?
    @ObservationIgnored private var facetsTask: Task<Void, Never>?
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var detailTask: Task<Void, Never>?
    @ObservationIgnored private var indexByID: [Int64: Int] = [:]
    /// Where the focused photo was in the grid, to pick a neighbour when it disappears.
    @ObservationIgnored private var lastFocusedIndex = 0

    init() {
        L10n.language = language
        do {
            catalog = try Catalog(url: Self.catalogURL)
            observeFolders()
            observeCollections()
            observeItems()
            observeTimeline()
            observeFacets()
        } catch {
            errorMessage = L10n.text(
                "Katalog konnte nicht geöffnet werden: \(error.localizedDescription)",
                en: "Could not open the catalog: \(error.localizedDescription)"
            )
        }
    }

    private static let languageKey = "language"

    /// `FOLIO_LANGUAGE` for this launch, else the language chosen earlier, else the
    /// system language.
    private static var startLanguage: AppLanguage {
        AppLanguage.fromEnvironment
            ?? UserDefaults.standard.string(forKey: languageKey).flatMap(AppLanguage.init(rawValue:))
            ?? AppLanguage.system
    }

    /// The default catalog, or the one named by the `FOLIO_CATALOG` environment variable.
    /// The variable does for the app what `--catalog` does for folio-cli.
    static var catalogURL: URL {
        if let path = ProcessInfo.processInfo.environment["FOLIO_CATALOG"], !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return Catalog.defaultURL
    }

    /// Clears everything the filter bar and the timeline set. The folder or collection
    /// stays selected.
    func resetFilter() {
        searchTask?.cancel()
        searchText = ""
        searchTask?.cancel()
        filter = filter.scope
    }

    /// Points the filter at what the sidebar has selected. What the filter bar set stays.
    private func applyScope() {
        let scope: PhotoFilter =
            switch selection {
            case .folder(let id): PhotoFilter(folderId: id)
            case .collection(let id):
                collections.first { $0.id == id }?.scope ?? PhotoFilter(collectionId: id)
            case .all, .none: PhotoFilter()
            }
        var next = filter
        next.folderId = scope.folderId
        next.collectionId = scope.collectionId
        next.within = scope.within
        filter = next
    }

    // MARK: Collections

    var selectedCollection: CollectionSummary? {
        guard case .collection(let id) = selection else { return nil }
        return collections.first { $0.id == id }
    }

    var manualCollections: [CollectionSummary] { collections.filter { $0.kind == .manual } }

    /// A smart collection needs a rule, so there must be something in the filter bar.
    var canCreateSmartCollection: Bool { filter.narrowsWithinScope }

    var canRemoveFromCollection: Bool { selectedCollection?.kind == .manual && canRate }

    /// How many photos a new collection would start with: the selection in the grid, or
    /// the photo the loupe shows.
    var commandTargetCount: Int { commandTargets.count }

    func promptForNewCollection() {
        collectionNameDraft = ""
        collectionPrompt = .newManual
    }

    func promptForNewSmartCollection() {
        guard canCreateSmartCollection else { return }
        collectionNameDraft = ""
        collectionPrompt = .newSmart
    }

    func promptToRename(_ collection: CollectionSummary) {
        collectionNameDraft = collection.name
        collectionPrompt = .rename(collection.id)
    }

    /// Carries out what the name alert was opened for. An empty name does nothing.
    func confirm(_ prompt: CollectionPrompt) {
        let name = collectionNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        switch prompt {
        case .newManual:
            let ids = commandTargets
            writeCatalog { db in
                let id = try PhotoCollection.create(db, name: name)
                try PhotoCollection.add(db, assetIds: ids, to: id)
            }
        case .newSmart:
            // The whole view as it is now becomes the rule: the scope and the filter bar.
            let rule = filter
            writeCatalog { db in try PhotoCollection.create(db, name: name, rule: rule) }
        case .rename(let id):
            writeCatalog { db in try PhotoCollection.rename(db, id: id, name: name) }
        }
    }

    func deleteCollection(_ id: Int64) {
        writeCatalog { db in try PhotoCollection.delete(db, id: id) }
    }

    /// Puts the selected photos, or the one in the loupe, into a manual collection.
    func addTargets(toCollection id: Int64) {
        write { db, ids in try PhotoCollection.add(db, assetIds: ids, to: id) }
    }

    private func removeTargetsFromCollection() {
        guard let collection = selectedCollection, collection.kind == .manual else { return }
        let id = collection.id
        write { db, ids in try PhotoCollection.remove(db, assetIds: ids, from: id) }
    }

    /// Describes a rule in words, for the sidebar's tooltip and the name alert.
    func ruleSummary(_ rule: PhotoFilter) -> String {
        var parts: [String] = []
        if let folderId = rule.folderId {
            let name = folders.first { $0.id == folderId }?.displayName ?? "?"
            parts.append(L10n.text("Ordner „\(name)“", en: "folder “\(name)”"))
        }
        if let collectionId = rule.collectionId {
            let name = collections.first { $0.id == collectionId }?.name ?? "?"
            parts.append(L10n.text("Sammlung „\(name)“", en: "collection “\(name)”"))
        }
        parts += rule.within.map(ruleSummary).filter { !$0.isEmpty }
        if !rule.text.trimmingCharacters(in: .whitespaces).isEmpty {
            parts.append(L10n.text("Text „\(rule.text)“", en: "text “\(rule.text)”"))
        }
        if let camera = rule.cameraModel { parts.append(camera) }
        if let lens = rule.lens { parts.append(lens) }
        if let range = rule.captureRange { parts.append(CaptureRangeFormat.string(for: range)) }
        if rule.minimumRating > 0 {
            parts.append("≥ " + RatingText.stars(rule.minimumRating))
        }
        if let flag = rule.flag { parts.append(Texts.title(for: flag)) }
        return parts.joined(separator: " · ")
    }

    // MARK: Selection, loupe, ratings

    var focusedPhoto: GridPhoto? {
        guard let focusedID, let index = indexByID[focusedID] else { return nil }
        return items[index]
    }

    /// 1-based position of the focused photo in the grid.
    var focusedPosition: Int? {
        guard let focusedID, let index = indexByID[focusedID] else { return nil }
        return index + 1
    }

    /// The grid reports its selection here. `clicked` is the photo selected last, if any.
    func select(_ ids: Set<Int64>, clicked: Int64?) {
        selectedIDs = ids
        if let clicked {
            focusedID = clicked
        } else if let current = focusedID, !ids.contains(current) {
            focusedID = ids.min { (indexByID[$0] ?? 0) < (indexByID[$1] ?? 0) }
        }
    }

    func perform(_ command: PhotoCommand) {
        switch command {
        case .rate(let rating): setRating(rating)
        case .flag(let flag): setFlag(flag)
        case .showLoupe: showLoupe()
        case .showGrid: viewMode = .grid
        case .next: moveFocus(by: 1)
        case .previous: moveFocus(by: -1)
        case .removeFromCollection: removeTargetsFromCollection()
        }
    }

    /// Opens the loupe on the focused photo, or on the first one if nothing is selected.
    func showLoupe() {
        if focusedPhoto == nil, let first = items.first {
            focusedID = first.id
            selectedIDs = [first.id]
        }
        guard focusedPhoto != nil else { return }
        viewMode = .loupe
    }

    func setViewMode(_ mode: ViewMode) {
        switch mode {
        case .grid: viewMode = .grid
        case .loupe: showLoupe()
        }
    }

    private func moveFocus(by offset: Int) {
        guard let focusedID, let index = indexByID[focusedID], !items.isEmpty else { return }
        let target = items[min(max(index + offset, 0), items.count - 1)].id
        self.focusedID = target
        selectedIDs = [target]
    }

    /// The loupe rates the photo it shows, the grid rates its selection.
    private var commandTargets: [Int64] {
        switch viewMode {
        case .loupe: focusedID.map { [$0] } ?? []
        case .grid: Array(selectedIDs)
        }
    }

    var canRate: Bool { !commandTargets.isEmpty }

    private func setRating(_ rating: Int) {
        write { db, ids in try Asset.setRating(db, assetIds: ids, rating: rating) }
    }

    private func setFlag(_ flag: PhotoFlag) {
        write { db, ids in try Asset.setFlag(db, assetIds: ids, flag: flag) }
    }

    /// Runs a change on the command targets. The grid picks it up through its observation.
    private func write(_ change: @escaping @Sendable (Database, [Int64]) throws -> Void) {
        let ids = commandTargets
        guard !ids.isEmpty else { return }
        writeCatalog { db in try change(db, ids) }
    }

    private func writeCatalog(_ change: @escaping @Sendable (Database) throws -> Void) {
        guard let catalog else { return }
        Task { [weak self] in
            do {
                try await catalog.dbPool.write { db in try change(db) }
            } catch {
                self?.errorMessage = L10n.text(
                    "Änderung konnte nicht gespeichert werden: \(error.localizedDescription)",
                    en: "Could not save the change: \(error.localizedDescription)"
                )
            }
        }
    }

    private func loadFocusedDetail() {
        detailTask?.cancel()
        guard let catalog, let id = focusedID else {
            focusedDetail = nil
            return
        }
        if focusedDetail?.id != id { focusedDetail = nil }
        detailTask = Task { [weak self] in
            let detail = try? await catalog.dbPool.read { db in
                try PhotoDetail.fetch(db, assetId: id)
            }
            guard !Task.isCancelled else { return }
            self?.focusedDetail = detail
        }
    }

    /// Takes a new grid from the observation and keeps selection and focus valid. A photo
    /// can leave the grid while the loupe shows it, e.g. when it is rated below the
    /// rating filter. The loupe then moves on to the photo that took its place.
    private func itemsDidChange(_ newItems: [GridPhoto]) {
        items = newItems
        indexByID = Dictionary(
            newItems.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first }
        )

        let remaining = selectedIDs.filter { indexByID[$0] != nil }
        if remaining.count != selectedIDs.count { selectedIDs = remaining }

        guard let focusedID else { return }
        if let index = indexByID[focusedID] {
            lastFocusedIndex = index
        } else if viewMode == .loupe, !newItems.isEmpty {
            let neighbour = newItems[min(lastFocusedIndex, newItems.count - 1)].id
            self.focusedID = neighbour
            selectedIDs = [neighbour]
        } else {
            // In the grid nothing has to stay in view, e.g. after switching folders.
            self.focusedID = nil
            viewMode = .grid
        }
    }

    func chooseFolderToImport() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = L10n.text("Hinzufügen", en: "Add")
        panel.message = L10n.text(
            "Ordner mit Fotos auswählen. Die Dateien bleiben, wo sie sind.",
            en: "Choose a folder with photos. The files stay where they are."
        )
        guard panel.runModal() == .OK, let url = panel.url else { return }
        startImport(url)
    }

    func startImport(_ folder: URL) {
        guard let catalog, !isImporting else { return }
        isImporting = true
        importProgress = ImportProgress()

        Task { [self] in
            let importer = Importer(catalog: catalog)
            do {
                let result = try await importer.addFolder(folder) { [weak self] progress in
                    Task { @MainActor in
                        guard let self, self.isImporting else { return }
                        self.importProgress = progress
                    }
                }
                importProgress = result
            } catch {
                errorMessage = L10n.text(
                    "Import fehlgeschlagen: \(error.localizedDescription)",
                    en: "Import failed: \(error.localizedDescription)"
                )
            }
            isImporting = false
        }
    }

    private func observeFolders() {
        guard let catalog else { return }
        foldersTask?.cancel()
        foldersTask = Task { [weak self] in
            let observation = ValueObservation.tracking(FolderSummary.fetchSummaries)
            do {
                for try await folders in observation.values(in: catalog.dbPool) {
                    self?.folders = folders
                }
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    private func observeCollections() {
        guard let catalog else { return }
        collectionsTask?.cancel()
        collectionsTask = Task { [weak self] in
            let observation = ValueObservation
                .tracking(CollectionSummary.fetchSummaries)
                .removeDuplicates()
            do {
                for try await collections in observation.values(in: catalog.dbPool) {
                    self?.collectionsDidChange(collections)
                }
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    private func collectionsDidChange(_ newCollections: [CollectionSummary]) {
        collections = newCollections
        guard case .collection(let id) = selection else { return }
        if newCollections.contains(where: { $0.id == id }) {
            // The list may have arrived after the selection, or the rule has changed.
            applyScope()
        } else {
            selection = .all
        }
    }

    private func observeItems() {
        guard let catalog else { return }
        let filter = filter

        itemsTask?.cancel()
        itemsTask = Task { [weak self] in
            let observation = ValueObservation
                .tracking { db in try GridPhoto.fetchGrid(db, filter: filter) }
                .removeDuplicates()
            do {
                for try await items in observation.values(in: catalog.dbPool) {
                    self?.itemsDidChange(items)
                }
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    private func observeTimeline() {
        guard let catalog else { return }
        let filter = filter

        timelineTask?.cancel()
        timelineTask = Task { [weak self] in
            let observation = ValueObservation
                .tracking { db in try TimelineBucket.fetchTimeline(db, filter: filter) }
                .removeDuplicates()
            do {
                for try await timeline in observation.values(in: catalog.dbPool) {
                    self?.timeline = timeline
                }
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    private func observeFacets() {
        guard let catalog else { return }
        let scope = filter.scope

        facetsTask?.cancel()
        facetsTask = Task { [weak self] in
            let observation = ValueObservation
                .tracking { db in try FilterFacets.fetch(db, scope: scope) }
                .removeDuplicates()
            do {
                for try await facets in observation.values(in: catalog.dbPool) {
                    self?.facets = facets
                }
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }
}
