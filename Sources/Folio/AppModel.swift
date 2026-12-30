import AppKit
import FolioCatalog
import FolioCore
import FolioImport
import GRDB
import Observation
import UniformTypeIdentifiers

enum SidebarSelection: Hashable {
    case all
    case folder(Int64)
    case collection(Int64)
    /// Every photo of the collections in this group.
    case collectionGroup(Int64)
    case keyword(Int64)
    /// Every photo with a face named as this person.
    case person(Int64)
    /// Every rejected photo of the catalog.
    case rejected
    /// Every photo whose file is in the catalog more than once.
    case duplicates
    /// Every photo whose original is damaged.
    case damaged
}

/// What the alert that asks for a name is for.
enum NamePrompt: Equatable {
    case newCollection(in: Int64?)
    case renameCollection(Int64)
    case newCollectionGroup(in: Int64?)
    case renameCollectionGroup(Int64)
    case renameKeyword(Int64)
    /// A keyword without photos, under the given one or at the top.
    case newKeyword(parent: Int64?)
    case renamePerson(Int64)
    case newPreset
}

enum ViewMode: CaseIterable, Hashable {
    case grid
    case loupe
    case develop
    /// The photos the filter matches, on a map.
    case map
}

/// Photos to hand to an external developer or an image editor, waiting for the user's
/// go-ahead.
struct HandoffOrder: Equatable {
    var developer: ExternalDeveloper
    var assetIds: [Int64]
    var available = 0
    var newCopies = 0
    var unreachable = 0
}

/// Previews the user asked for with a menu command.
struct PreviewOrder: Equatable {
    var level: PreviewLevel
    var assetIds: [Int64]
    /// True if nothing was selected, so the order is for every photo shown.
    var isWholeView: Bool
}

@MainActor
@Observable
final class AppModel {
    private(set) var isOpeningCatalog = false
    private(set) var catalogAccess: CatalogTrust.Mode = .restricted
    var permitsExternalWork: Bool { catalogAccess == .trusted }

    func requireTrust() -> Bool {
        guard permitsExternalWork else {
            errorMessage = CatalogError.restricted.localizedDescription
            return false
        }
        return true
    }

    /// Called only by the confirmation button. Opening a restored catalog
    /// starts a new session and re-evaluates the replacement database.
    func trustCurrentCatalog() async {
        guard let catalog, !permitsExternalWork else { return }
        do {
            try history.trust.trust(catalog.url)
            catalogAccess = .trusted
            await openSharedSettings(for: catalog)
            registerKnownApps()
            startOutputWork()
            followEditedCopies()
            handoffsDidChange(hadOpen: false)
        } catch { errorMessage = error.localizedDescription }
    }

    private(set) var catalog: Catalog?
    /// Where the presets and external developers are kept that every catalog shares.
    /// Without it, the catalog's own are used.
    @ObservationIgnored private(set) var shared: SharedSettings?
    private(set) var folders: [FolderSummary] = []
    /// Every collection, whatever group it is in.
    private(set) var collections: [CollectionSummary] = []
    private(set) var collectionGroups = NameTree<CollectionGroupSummary>([])
    /// Every keyword of the catalog with the number of photos that carry it.
    private(set) var keywords: [KeywordSummary] = []
    /// The same keywords as a tree.
    private(set) var keywordTree = KeywordTree([])
    let library = LibraryWindow()
    @ObservationIgnored weak var undoManager: UndoManager?
    @ObservationIgnored var pendingWrite: Task<Void, Never>?
    @ObservationIgnored var importCompletion: Task<Void, Never>?
    var items: [GridPhoto] { library.grid.rows }
    private var indexByID: [Int64: Int] { library.grid.order.positions }
    /// How many photos are rejected, how many are duplicates and how many are damaged.
    private(set) var cleanup = CleanupSummary()
    private(set) var importProgress: ImportProgress?
    private(set) var isImporting = false
    @ObservationIgnored private var importTask: Task<Void, Never>?
    /// There for the tests.
    @ObservationIgnored var isOnMemoryCard: (URL) -> Bool = MemoryCard.holds
    /// There for the tests.
    @ObservationIgnored var photoLibrary = PhotoLibraryAccess.applePhotos
    /// While Apple Photos is asked for access or its picker is open.
    var isChoosingFromLibrary = false
    /// Photos opened with Folio that wait for a catalog or for the import under way.
    @ObservationIgnored var openedPhotos: [URL] = []
    /// Photos to select once the grid shows them, see `show(_:in:)`.
    @ObservationIgnored private var photosToSelect: [ImportedPhotos.Photo] = []
    var errorMessage: String?

    /// The language of the interface, chosen in the settings window and remembered.
    var language: AppLanguage = AppModel.startLanguage {
        didSet {
            guard oldValue != language else { return }
            L10n.language = language
            UserDefaults.standard.set(language.rawValue, forKey: Self.languageKey)
        }
    }

    /// The largest preview an import makes for the photos it reads.
    var importPreviewLevel: PreviewLevel = AppModel.storedImportPreviewLevel {
        didSet {
            guard oldValue != importPreviewLevel else { return }
            UserDefaults.standard.set(importPreviewLevel.rawValue, forKey: Self.importPreviewLevelKey)
        }
    }
    /// How much room the standard previews may take, in GB. Beyond it the ones used
    /// longest ago go.
    var standardPreviewLimitGB: Int = AppModel.stored(
        standardPreviewLimitKey, among: standardPreviewLimitChoices, default: 20)
    {
        didSet {
            guard oldValue != standardPreviewLimitGB else { return }
            UserDefaults.standard.set(standardPreviewLimitGB, forKey: Self.standardPreviewLimitKey)
            tidyPreviews()
        }
    }
    /// How many days a full-size preview stays after it was last used.
    var fullPreviewDays: Int = AppModel.stored(fullPreviewDaysKey, among: fullPreviewDayChoices, default: 7) {
        didSet {
            guard oldValue != fullPreviewDays else { return }
            UserDefaults.standard.set(fullPreviewDays, forKey: Self.fullPreviewDaysKey)
            tidyPreviews()
        }
    }
    /// The run that makes previews in the background, while it runs and its result after.
    private(set) var previewProgress: PreviewProgress?
    private(set) var isMakingPreviews = false
    /// What each level of the preview cache holds, for the settings window.
    private(set) var previewUsage: [PreviewLevel: PreviewStore.Usage] = [:]
    /// A preview command that waits for the user's go-ahead. With the level
    /// `thumbnail` it is the command that makes thumbnails again.
    var previewsPendingConfirmation: PreviewOrder?
    /// Counts up whenever thumbnails were written anew under their old names, so the
    /// grid reads the ones it shows again.
    var thumbnailGeneration = 0
    @ObservationIgnored var thumbnailsRefreshedAt = Date.distantPast
    /// The level the settings window is asked to empty.
    var previewLevelPendingClear: PreviewLevel?

    /// True while every stack shows all of its photos (S). Otherwise a stack shows as
    /// one photo.
    var stacksExpanded: Bool = UserDefaults.standard.bool(forKey: AppModel.stacksExpandedKey) {
        didSet {
            guard oldValue != stacksExpanded else { return }
            UserDefaults.standard.set(stacksExpanded, forKey: Self.stacksExpandedKey)
            observeItems()
        }
    }
    /// The external developers set up in this catalog.
    private(set) var developers: [ExternalDeveloper] = []
    /// How many originals are out at a developer.
    private(set) var handoffs = HandoffSummary()
    var externalNote: OutputNote?
    var isCollecting = false
    var activeHandoffs = 0
    var refreshingCopies = false
    var isFinishing = false
    /// A hand-over of many photos that waits for the user's go-ahead.
    var handoffPendingConfirmation: HandoffOrder?
    @ObservationIgnored var folderWatcher: FolderWatcher?
    @ObservationIgnored var collectTask: Task<Void, Never>?
    @ObservationIgnored var watchTask: Task<Void, Never>?
    /// True if results were asked for while a look was under way, so another follows.
    @ObservationIgnored var collectWasAsked = false
    /// Making TIFFs for an image editor, and what came of them.
    let editing = OutputJob()
    @ObservationIgnored let copyFollower = EditedCopyFollower()
    @ObservationIgnored var followTask: Task<Void, Never>?
    /// The tests hand in a sender that starts no app.
    @ObservationIgnored var makeSender: (Catalog) -> ExternalSender = { ExternalSender(catalog: $0) }
    /// New TIFFs for an image editor by the photo each was made from, until the grid
    /// shows them. See `replaceInSelection`.
    @ObservationIgnored private var successors: [Int64: Int64] = [:]

    /// The photos selected in the grid. Ratings and flags set in the grid go to these.
    private(set) var selectedIDs: Set<Int64> {
        get { library.selectedIDs }
        set {
            library.selectedIDs = newValue
        }
    }
    /// The photo the loupe shows, and the one clicked last in the grid.
    private(set) var focusedID: Int64? {
        get { library.focusedID }
        set {
            let oldValue = library.focusedID
            library.focusedID = newValue
            guard oldValue != focusedID else { return }
            loupeZoom = nil
            if let focusedID, let index = indexByID[focusedID] { lastFocusedIndex = index }
            loadFocusedDetail()
            prepareNeighbourPreviews()
        }
    }
    private(set) var focusedDetail: PhotoDetail? {
        get { library.focusedDetail }
        set {
            library.focusedDetail = newValue
        }
    }
    private(set) var viewMode = ViewMode.grid {
        didSet {
            guard oldValue != viewMode else { return }
            loupeZoom = nil
            prepareNeighbourPreviews()
            if oldValue == .develop { leaveDevelop() }
            if viewMode == .develop { developFocusChanged() }
            if viewMode == .map { loadMapPoints() }
            if viewMode == .loupe || oldValue == .loupe { loadFocusedFaces() }
        }
    }

    /// The analysis that finds similar photos and faces: whether the catalog asks for
    /// it, how far it has got, and what it has to say.
    var analysisEnabled = false
    var analysisProgress: AnalysisResult?
    var isAnalysing = false
    var insightNote: String?
    /// Asks whether to switch the analysis on, when a command needs it.
    var showsAnalysisOffer = false
    /// Where the photos the filter matches were taken, while the map shows.
    var mapPoints: [GeoPoint] = []
    var isLoadingMap = false
    var analysisCounts: (analysed: Int, pending: Int)?
    @ObservationIgnored var analysisTask: Task<Void, Never>?

    /// Everyone whose face was named, with their number of photos.
    var people: [PersonSummary] = []
    /// The faces of the photo in the loupe, from left to right, and whom the unnamed
    /// ones look like.
    var focusedFaces: [FaceInfo] = []
    var faceGuesses: [Int64: FaceSuggestion] = [:]
    var personPendingDeletion: PersonSummary?
    /// The person whose suggested faces the sheet shows, and those faces.
    var suggestionsPerson: PersonSummary?
    var suggestions: [FaceSuggestion] = []
    @ObservationIgnored var peopleTask: Task<Void, Never>?
    @ObservationIgnored var facesTask: Task<Void, Never>?
    @ObservationIgnored var mapTask: Task<Void, Never>?

    /// The develop view's state. It lives as long as the app, the photo in it changes.
    let develop = DevelopModel()
    private(set) var loupeZoom: LoupeZoomRequest?
    /// Develop settings copied with ⇧⌘C, to paste onto other photos.
    var copiedSettings: DevelopSettings?
    private(set) var presets: [DevelopPreset] = []
    /// What the last run that rendered developed photos again has to say, if anything.
    var editNote: OutputNote?
    @ObservationIgnored var editRenderTask: Task<Void, Never>?
    @ObservationIgnored var editRenderWasAsked = false

    // Export, smart previews, sidecars and backups, see AppModel+Output.swift.
    var exportOptions = AppModel.storedExportOptions {
        didSet {
            guard oldValue != exportOptions, let data = try? JSONEncoder().encode(exportOptions) else { return }
            UserDefaults.standard.set(data, forKey: AppModel.exportOptionsKey)
        }
    }
    var showsExportSheet = false
    /// The photos the export sheet is about: the command targets when it opened.
    var exportTargets: [Int64] = []
    /// What export, smart previews, sidecars and backups have to say.
    let output = OutputJob()
    var outputNote: OutputNote? {
        get { output.note }
        set { output.note = newValue }
    }
    var isWorkingOnOutput: Bool { output.running }
    /// The photos a smart preview command for the whole view asks about.
    var smartPreviewsPendingConfirmation: [Int64]?
    var smartPreviewUsage: PreviewStore.Usage?
    /// Whether Folio writes XMP sidecars. The catalog keeps this, so folio-cli follows it.
    let sidecars = SidecarJob()
    var backupSchedule = AppModel.storedBackupSchedule {
        didSet { UserDefaults.standard.set(backupSchedule.rawValue, forKey: AppModel.backupScheduleKey) }
    }
    var backupKeepCount = AppModel.storedBackupKeepCount {
        didSet { UserDefaults.standard.set(backupKeepCount, forKey: AppModel.backupKeepCountKey) }
    }
    /// Where backups go, nil for the catalog's own folder.
    var backupFolderPath = UserDefaults.standard.string(forKey: AppModel.backupFolderKey) {
        didSet {
            UserDefaults.standard.set(backupFolderPath, forKey: AppModel.backupFolderKey)
            backups = []
            refreshBackups()
        }
    }
    var backups: [CatalogBackup.Entry] = []
    var isPreparingRestore = false
    var backupPendingRestore: CatalogBackup.Entry?
    /// What the last check of the catalog found.
    var integrityNote: OutputNote?
    @ObservationIgnored var skipsBackupOnQuit = false

    // Which catalog is open, see CatalogHistory.swift.
    @ObservationIgnored let history: CatalogHistory
    var recentCatalogs: [URL] = []
    /// Why there is no catalog, while the window asks which one to open.
    private(set) var catalogProblem: CatalogProblem?
    /// The catalog to open instead of the last one.
    @ObservationIgnored var requestedCatalog: URL?
    /// The catalog Folio starts again with when it quits.
    @ObservationIgnored var nextCatalog: URL?
    /// Checks the catalog that was chosen, then quits for it.
    @ObservationIgnored var switching: Task<Void, Never>?
    /// Through the run loop: `terminate` waits for a task on the main actor, which could
    /// never run if a task on the main actor were the one to call it.
    @ObservationIgnored var quit: () -> Void = {
        RunLoop.main.perform { MainActor.assumeIsolated { NSApp.terminate(nil) } }
    }
    @ObservationIgnored var relaunch: ([String: String]) async throws -> Void = AppModel.startAnotherInstance
    @ObservationIgnored var sidecarObservation: Task<Void, Never>?
    /// The app's model, for the app delegate.
    @ObservationIgnored nonisolated(unsafe) static weak var current: AppModel?

    private(set) var timeline: [TimelineBucket] = []
    private(set) var facets = FilterFacets()

    var selection: SidebarSelection? {
        get { library.selection }
        set {
            let oldValue = library.selection
            library.selection = newValue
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
    var filter: PhotoFilter {
        get { library.filter }
        set {
            let oldValue = library.filter
            library.filter = newValue
            guard oldValue != filter else { return }
            observeItems()
            if oldValue.withoutCaptureRange != filter.withoutCaptureRange { observeTimeline() }
            if oldValue.scope != filter.scope { observeFacets() }
            if viewMode == .map, oldValue.withoutArea != filter.withoutArea { loadMapPoints() }
        }
    }

    /// The name alert for collections, their groups and keywords, and the text typed into it.
    var namePrompt: NamePrompt?
    var nameDraft = ""
    /// The collection, group or keyword a delete confirmation asks about.
    var collectionPendingDeletion: CollectionSummary?
    var collectionGroupPendingDeletion: CollectionGroupSummary?
    var keywordPendingDeletion: KeywordSummary?

    /// The smart collection in the rule editor, while that is open.
    var ruleDraft: RuleDraft?

    /// The photos of the folders chosen for import, while the user picks among them.
    var importPreview: ImportPreview?

    /// The rejected photos the confirmation asks about: those shown when it opened.
    var photosPendingExclusion: [Int64]?
    var showsAddExcludedConfirmation = false
    var showsSurplusConfirmation = false
    private(set) var checkingDuplicates = false
    private(set) var duplicateReview: [String] = []
    private(set) var isExcluding = false
    /// What the last clean-up step did.
    private(set) var cleanupNote: String?

    /// The keyword sheet. It works on the photos that were the command targets when it
    /// opened: the selection in the grid, or the photo in the loupe.
    var showsKeywordEditor = false
    private(set) var keywordEditorTargets: [Int64] = []
    /// The keywords on those photos. `photoCount` says how many of them carry each.
    private(set) var targetKeywords: [KeywordSummary] = []
    var keywordDraft = ""

    /// The sheet for title and description, on the command targets when it opened.
    var showsCaptionEditor = false
    var captionEditorTargets: [Int64] = []
    /// What those photos had when the sheet opened.
    var captionSummary = CaptionSummary()

    /// The text field's content. It reaches `filter.text` after a short pause in typing,
    /// so the grid is not fetched again for every keystroke.
    var searchText: String {
        get { library.searchText }
        set {
            let oldValue = library.searchText
            library.searchText = newValue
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

    /// The list of keyboard shortcuts.
    var showsShortcuts = false

    /// What the sidebar has selected, for the window's title.
    var scopeTitle: String {
        guard catalogProblem == nil else { return AppInfo.name }
        return switch selection {
        case .folder(let id): folders.first { $0.id == id }?.displayName ?? AppInfo.name
        case .collection(let id): collections.first { $0.id == id }?.name ?? AppInfo.name
        case .collectionGroup(let id): collectionGroups[id]?.name ?? AppInfo.name
        case .keyword(let id): keywords.first { $0.id == id }?.name ?? AppInfo.name
        case .person(let id): people.first { $0.id == id }?.name ?? AppInfo.name
        case .rejected: Texts.title(for: .rejected)
        case .duplicates: L10n.text("Duplikate", en: "Duplicates")
        case .damaged: Texts.damagedFiles
        case .all, .none: L10n.text("Alle Fotos", en: "All Photos")
        }
    }

    /// How many photos the view holds, how many of the scope the filters let through, and
    /// the catalog's name.
    var scopeSubtitle: String {
        guard let catalog else { return "" }
        let count =
            filter.narrowsWithinScope
            ? Texts.photoCount(items.count, of: scopeCount)
            : Texts.photoCount(items.count)
        return "\(count) · \(Catalog.name(of: catalog.url))"
    }

    /// Set to put the cursor into the search field. The filter bar takes it back.
    var searchFieldWantsFocus = false

    /// Shows the grid, where the search field is, and puts the cursor into it.
    func focusSearchField() {
        viewMode = .grid
        searchFieldWantsFocus = true
    }

    var totalCount: Int { folders.reduce(0) { $0 + $1.assetCount } }

    /// Number of photos in the selected folder or collection, or in the whole catalog.
    var scopeCount: Int {
        switch selection {
        case .folder(let id): folders.first { $0.id == id }?.assetCount ?? 0
        case .collection(let id): collections.first { $0.id == id }?.photoCount ?? 0
        case .collectionGroup(let id): collectionGroups[id]?.photoCount ?? 0
        case .keyword(let id): keywords.first { $0.id == id }?.shownCount ?? 0
        case .person(let id): people.first { $0.id == id }?.photoCount ?? 0
        case .rejected: cleanup.rejectedCount
        case .duplicates: cleanup.duplicateCount
        case .damaged: cleanup.damagedCount
        case .all, .none: totalCount
        }
    }

    @ObservationIgnored private var foldersTask: Task<Void, Never>?
    @ObservationIgnored private var collectionsTask: Task<Void, Never>?
    @ObservationIgnored private var keywordsTask: Task<Void, Never>?
    @ObservationIgnored private var cleanupTask: Task<Void, Never>?
    @ObservationIgnored private var developersTask: Task<Void, Never>?
    @ObservationIgnored private var handoffsTask: Task<Void, Never>?
    @ObservationIgnored private var editedCopiesTask: Task<Void, Never>?
    @ObservationIgnored private var targetKeywordsTask: Task<Void, Never>?
    @ObservationIgnored private var itemsTask: Task<Void, Never>?
    @ObservationIgnored private var timelineTask: Task<Void, Never>?
    @ObservationIgnored private var facetsTask: Task<Void, Never>?
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var detailTask: Task<Void, Never>?
    @ObservationIgnored private(set) var previewTask: Task<Void, Never>?
    @ObservationIgnored private var presetsTask: Task<Void, Never>?
    @ObservationIgnored private var tidyTask: Task<Void, Never>?
    @ObservationIgnored private var neighbourTask: Task<Void, Never>?
    /// Lets the tiles of the grid make few previews at once, so the loupe stays quick.
    @ObservationIgnored private let gridPreviewGate = PictureWork.Gate(limit: PictureWork.backgroundLimit)
    /// True if previews were asked for while a run was under way, so another follows.
    @ObservationIgnored private var previewWorkWasAdded = false
    private var lastFocusedIndex: Int {
        get { library.lastFocusedIndex }
        set { library.lastFocusedIndex = newValue }
    }

    init(catalog supplied: Catalog? = nil, shared: SharedSettings? = nil, history: CatalogHistory = CatalogHistory()) {
        self.history = history
        L10n.language = language
        catalog = supplied
        if supplied != nil { catalogAccess = .trusted }
        self.shared = shared
        if supplied != nil { observeItems() }
        else { AppModel.current = self }
        develop.save = { [weak self] assetId, settings in
            self?.writeCatalog { db in try Edit.save(db, assetId: assetId, settings: settings) }
        }
    }

    func openCatalog() async {
        guard catalog == nil, !isOpeningCatalog else { return }
        isOpeningCatalog = true
        catalogProblem = nil
        recentCatalogs = history.recent
        let start = requestedCatalog.map(CatalogHistory.Start.open) ?? history.start
        requestedCatalog = nil
        await open(start)
        isOpeningCatalog = false
        // Asked for in the meantime, e.g. by a double-click in the Finder.
        if let next = requestedCatalog {
            requestedCatalog = nil
            open(catalogAt: next)
        }
    }

    private func open(_ start: CatalogHistory.Start) async {
        do {
            let trust = history.trust
            let opened = try await Task.detached(priority: .userInitiated) {
                switch start {
                case .open(let url): try Catalog.open(existing: url)
                case .create(let url): try trust.openOrCreate(at: url)
                }
            }.value
            catalogAccess = trust.mode(for: opened)
            if permitsExternalWork { await openSharedSettings(for: opened) }
            catalog = opened
            history.note(opened.url)
            recentCatalogs = history.recent
            observeCatalog()
            if permitsExternalWork { registerKnownApps() }
            // Resume edits before analysis can read stale previews.
            finishImport()
            startOutputWork()
            startInsightWork()
            tidyPreviews()
            importOpenedPhotos()
        } catch CatalogError.notACatalog(let url) {
            catalogProblem = CatalogProblem(
                url: url, isMissing: true,
                message: L10n.text(
                    "Vielleicht ist sein Laufwerk nicht angeschlossen, oder er wurde verschoben oder umbenannt.",
                    en: "Its volume may not be connected, or it was moved or renamed."))
        } catch {
            catalogProblem = CatalogProblem(url: start.url, isMissing: false, message: error.localizedDescription)
        }
    }

    /// Without the shared list Folio goes on with the copy in the catalog. What changes
    /// there is added to the list once it can be opened again.
    private func openSharedSettings(for catalog: Catalog) async {
        guard let url = Self.sharedSettingsURL(history.environment) else { return }
        do {
            shared = try await Task.detached(priority: .userInitiated) {
                let shared = try SharedSettings(url: url)
                try shared.join(catalog)
                return shared
            }.value
        } catch {
            errorMessage = L10n.text(
                "Die gemeinsamen Vorgaben und externen Entwickler konnten nicht geöffnet werden. Folio verwendet die aus dem Katalog: \(error.localizedDescription)",
                en: "Could not open the shared presets and external developers. Folio uses the ones in the catalog: \(error.localizedDescription)"
            )
        }
    }

    deinit {
        // Observations retain database readers even when their callbacks use weak self.
        for task in [foldersTask, collectionsTask, keywordsTask, cleanupTask, developersTask,
                     handoffsTask, editedCopiesTask, targetKeywordsTask, itemsTask, timelineTask, facetsTask,
                     detailTask, presetsTask, peopleTask, facesTask, sidecarObservation] {
            task?.cancel()
        }
    }

    private static let languageKey = "language"
    private static let stacksExpandedKey = "stacksExpanded"
    private static let importPreviewLevelKey = "importPreviewLevel"
    private static let standardPreviewLimitKey = "standardPreviewLimitGB"
    private static let fullPreviewDaysKey = "fullPreviewDays"

    static let standardPreviewLimitChoices = [5, 10, 20, 50, 100, 200]
    static let fullPreviewDayChoices = [1, 7, 30]
    /// A preview or thumbnail command for more photos than this asks first.
    private static let unconfirmedPreviewCount = 500

    /// The spec's default is the standard preview.
    private static var storedImportPreviewLevel: PreviewLevel {
        (UserDefaults.standard.object(forKey: importPreviewLevelKey) as? Int).flatMap(PreviewLevel.init(rawValue:))
            ?? .standard
    }

    private static func stored(_ key: String, among choices: [Int], default fallback: Int) -> Int {
        let value = UserDefaults.standard.integer(forKey: key)
        return choices.contains(value) ? value : fallback
    }

    /// `FOLIO_LANGUAGE` for this launch, else the language chosen earlier, else the
    /// system language.
    private static var startLanguage: AppLanguage {
        AppLanguage.fromEnvironment
            ?? UserDefaults.standard.string(forKey: languageKey).flatMap(AppLanguage.init(rawValue:))
            ?? AppLanguage.system
    }

    /// The file named by `FOLIO_SHARED`, else the list for all catalogs of this Mac. Nil
    /// for a catalog named by `FOLIO_CATALOG`: a trial must not touch the real list.
    static func sharedSettingsURL(
        _ environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL? {
        if let path = environment["FOLIO_SHARED"], !path.isEmpty { return URL(filePath: path) }
        return environment["FOLIO_CATALOG", default: ""].isEmpty ? SharedSettings.defaultURL : nil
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
            // One that is not there shows nothing, as no collection has the number 0.
            case .collectionGroup(let id): collectionGroups[id]?.scope ?? PhotoFilter(collectionId: 0)
            // As a rule, so the filter bar can narrow it by a second keyword.
            case .keyword(let id): PhotoFilter(within: [PhotoFilter(keywordId: id)])
            case .person(let id): PhotoFilter(within: [PhotoFilter(personId: id)])
            // As rules too, so the flag menu of the filter bar stays free.
            case .rejected: PhotoFilter(within: [PhotoFilter(flag: .rejected)])
            case .duplicates: PhotoFilter(within: [PhotoFilter(duplicatesOnly: true)])
            case .damaged: PhotoFilter(within: [PhotoFilter(damagedOnly: true)])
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

    var canRemoveFromCollection: Bool { selectedCollection?.kind == .manual && canRate }

    /// How many photos a new collection would start with: the selection in the grid, or
    /// the photo the loupe shows.
    var commandTargetCount: Int { commandTargets.count }

    func promptForNewCollection(in group: Int64?) {
        nameDraft = ""
        namePrompt = .newCollection(in: group)
    }

    func promptToRename(_ collection: CollectionSummary) {
        nameDraft = collection.name
        namePrompt = .renameCollection(collection.id)
    }

    /// Carries out what the name alert was opened for. An empty name does nothing.
    func confirm(_ prompt: NamePrompt) {
        let name = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        switch prompt {
        case .newCollection(let group):
            let ids = commandTargets
            writeCatalog { db in
                let id = try PhotoCollection.create(db, name: name, groupId: group)
                try PhotoCollection.add(db, assetIds: ids, to: id)
            }
        case .renameCollection(let id):
            writeCatalog { db in try PhotoCollection.rename(db, id: id, name: name) }
        case .newCollectionGroup(let parent):
            createCollectionGroup(named: name, in: parent)
        case .renameCollectionGroup(let id):
            renameCollectionGroup(id, to: name)
        case .renameKeyword(let id):
            renameKeyword(id, to: name)
        case .newKeyword(let parent):
            createKeyword(named: name, under: parent)
        case .renamePerson(let id):
            renamePerson(id, to: name)
        case .newPreset:
            savePreset(named: name)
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

    // MARK: Cleaning up

    /// Only what the view of rejected photos shows is excluded, no more: what the filter
    /// bar hides stays.
    var canExcludeRejected: Bool {
        selection == .rejected && library.isCurrent && !items.isEmpty && !isExcluding && !isImporting
    }

    func askToExcludeRejected() {
        guard canExcludeRejected else { return }
        photosPendingExclusion = items.map(\.id)
    }

    /// Takes these photos out of the catalog. Their files stay where they are. A photo whose
    /// rejection was taken back since is left alone.
    @discardableResult
    func excludeRejected(_ ids: [Int64]) -> Task<Void, Never>? {
        guard let catalog, !isExcluding, !ids.isEmpty else { return nil }
        isExcluding = true
        duplicateReview = []
        cleanupNote = L10n.text("Schließe Fotos aus …", en: "Excluding photos …")
        return Task { [self] in
            defer { isExcluding = false }
            do {
                let count = try await catalog.excludeRejected(assetIds: ids)
                cleanupNote = L10n.text(
                    "\(Texts.photoCount(count)) aus dem Katalog ausgeschlossen. Die Dateien bleiben, wo sie sind.",
                    en: "\(Texts.photoCount(count)) excluded from the catalog. The files stay where they are.")
            } catch {
                cleanupNote = nil
                reportFailedWrite(error)
            }
        }
    }

    var canAddExcluded: Bool { cleanup.excludedCount > 0 && !isImporting && !isExcluding }

    /// Reads every excluded photo in again, as far as its volume is connected.
    @discardableResult
    func addExcluded() -> Task<Void, Never>? {
        guard canAddExcluded else { return nil }
        // It may still say how many photos were excluded.
        cleanupNote = nil
        return runImport { importer, report in try await importer.addExcluded(progress: report) }
    }

    func rejectSurplusDuplicates() {
        guard let catalog, !checkingDuplicates, !isExcluding else { return }
        checkingDuplicates = true
        duplicateReview = []
        cleanupNote = L10n.text("Vergleiche Originale …", en: "Comparing originals …")
        Task {
            defer { checkingDuplicates = false }
            do {
                let result = try await Duplicates.rejectVerified(in: catalog)
                duplicateReview = result.review
                cleanupNote = L10n.text(
                    "\(result.rejected) abgelehnt, \(result.review.count) Gruppen zu prüfen",
                    en: "\(result.rejected) rejected, \(result.review.count) groups to review")
            } catch {
                cleanupNote = nil
                reportFailedWrite(error)
            }
        }
    }

    func dismissCleanupStatus() {
        guard !isExcluding, !checkingDuplicates else { return }
        duplicateReview = []
        cleanupNote = nil
    }

    // MARK: Previews

    var canMakePreviews: Bool { !items.isEmpty }

    /// A preview or thumbnail command from the menu: for the selection, or for every photo
    /// shown if nothing is selected. Large orders and those for the whole view ask first.
    func requestPreviews(_ level: PreviewLevel) {
        let (ids, isWholeView) = targetsOrAll
        let order = PreviewOrder(level: level, assetIds: ids, isWholeView: isWholeView)
        guard !order.assetIds.isEmpty else { return }
        if order.isWholeView || order.assetIds.count > Self.unconfirmedPreviewCount {
            previewsPendingConfirmation = order
        } else {
            makePreviews(order)
        }
    }

    func makePreviews(_ order: PreviewOrder) {
        guard order.level != .thumbnail else {
            rebuildThumbnails(order.assetIds)
            return
        }
        guard let catalog else { return }
        Task { [weak self] in
            do {
                try await catalog.dbPool.write { db in
                    try PreviewRequest.add(db, assetIds: order.assetIds, level: order.level)
                }
                self?.startPreviewWork()
            } catch {
                self?.reportFailedWrite(error)
            }
        }
    }

    /// Works off the catalog's list of requested previews in the background: the second
    /// pass of an import, a menu command, or what was left when the app last quit.
    func startPreviewWork() {
        guard let catalog else { return }
        guard !isMakingPreviews else {
            previewWorkWasAdded = true
            return
        }
        isMakingPreviews = true
        var generator = PreviewGenerator(catalog: catalog)
        generator.standardByteLimit = standardPreviewLimitBytes

        previewTask = Task { [self] in
            do {
                repeat {
                    previewWorkWasAdded = false
                    let result = try await generator.run { [weak self] progress in
                        Task { @MainActor in
                            guard let self, self.isMakingPreviews, progress.total > 0 else { return }
                            self.previewProgress = progress
                        }
                    }
                    // An empty list is the normal case at launch and needs no message.
                    if result.total > 0 { previewProgress = result }
                } while previewWorkWasAdded
            } catch {
                previewProgress = nil
                if !(error is CancellationError), !Task.isCancelled {
                    errorMessage = L10n.text(
                        "Vorschauen konnten nicht erstellt werden: \(error.localizedDescription)",
                        en: "Could not make previews: \(error.localizedDescription)"
                    )
                }
            }
            isMakingPreviews = false
            tidyPreviews()
        }
    }

    /// Keep persisted requests for the next launch. Only tear down readers
    /// after a possible relaunch succeeded so a failed one leaves them usable.
    func stopBackgroundReads() {
        importPreview?.close()
        previewTask?.cancel()
        neighbourTask?.cancel()
        mapTask?.cancel()
        facesTask?.cancel()
        followTask?.cancel()
        watchTask?.cancel()
        collectTask?.cancel()
    }

    /// Stops the run and empties the list, so the work does not start again by itself.
    /// Previews that are made already stay.
    func stopPreviewWork() {
        guard isMakingPreviews else { return }
        previewWorkWasAdded = false
        previewTask?.cancel()
        writeCatalog { db in try PreviewRequest.removeAll(db) }
    }

    func dismissPreviewStatus() {
        guard !isMakingPreviews else { return }
        previewProgress = nil
    }

    /// Empties one level of the preview cache.
    func clearPreviews(_ level: PreviewLevel) {
        guard let previews = catalog?.previews else { return }
        Task { [weak self] in
            await Task.detached(priority: .utility) { _ = previews.clear(level) }.value
            self?.tidyPreviews()
        }
    }

    /// Keeps the preview cache within the bounds from the settings and measures it:
    /// standard previews by size, the ones used longest ago first, full-size previews
    /// by the days since their last use. Thumbnails always stay.
    func tidyPreviews() {
        guard let previews = catalog?.previews else { return }
        let limit = standardPreviewLimitBytes
        let cutoff = Date.now.addingTimeInterval(-Double(fullPreviewDays) * 86_400)
        tidyTask?.cancel()
        tidyTask = Task { [weak self] in
            let usage = await Task.detached(priority: .utility) {
                previews.shrink(.standard, toBytes: limit)
                previews.removeUnused(.full, since: cutoff)
                return Dictionary(
                    uniqueKeysWithValues: PreviewLevel.allCases.map { ($0, previews.usage(of: $0)) })
            }.value
            guard !Task.isCancelled else { return }
            self?.previewUsage = usage
        }
    }

    private var standardPreviewLimitBytes: Int64 { Int64(standardPreviewLimitGB) * 1_000_000_000 }

    /// Makes the standard previews of the photos next to the one the loupe shows, so
    /// the arrow keys find them ready.
    private func prepareNeighbourPreviews() {
        neighbourTask?.cancel()
        guard viewMode == .loupe, let catalog, let focusedID, let index = indexByID[focusedID] else { return }
        let ids = [index + 1, index - 1].filter { items.indices.contains($0) }.map { items[$0].id }
        guard !ids.isEmpty else { return }
        neighbourTask = Task.detached(priority: .utility) {
            // The photo that is showing goes first, and holding an arrow key down must
            // not start a decode for every photo passed.
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await PreviewGenerator(catalog: catalog).ensure(.standard, assetIds: ids)
        }
    }

    /// Fills a missing thumbnail or the standard preview of a large tile.
    /// The tile gives up when it scrolls away, so photos passed quickly cost nothing.
    func makeGridPreview(of id: Int64, level: PreviewLevel = .standard) async {
        guard let catalog else { return }
        try? await Task.sleep(for: .milliseconds(300))
        await gridPreviewGate.enter()
        defer { gridPreviewGate.leave() }
        guard !Task.isCancelled else { return }
        await PreviewGenerator(catalog: catalog).ensure(level, assetIds: [id])
    }

    // MARK: Keywords

    var selectedKeyword: KeywordSummary? {
        guard case .keyword(let id) = selection else { return nil }
        return keywords.first { $0.id == id }
    }

    /// Opens the keyword sheet for the selection in the grid or the photo in the loupe.
    func openKeywordEditor() {
        let ids = commandTargets
        guard catalog != nil, !ids.isEmpty else { return }
        keywordEditorTargets = ids
        keywordDraft = ""
        targetKeywords = []
        showsKeywordEditor = true

        observe(\.targetKeywordsTask, { db in try KeywordSummary.fetch(db, assetIds: ids) }) { $0.targetKeywords = $1 }
    }

    func keywordEditorDidClose() {
        targetKeywordsTask?.cancel()
        targetKeywordsTask = nil
        keywordEditorTargets = []
        targetKeywords = []
        keywordDraft = ""
    }

    /// Gives the sheet's photos every keyword typed into the field. "Places > Iceland"
    /// puts Iceland under Places.
    func addDraftKeywords() {
        let paths = Keyword.splitPaths(keywordDraft)
        let ids = keywordEditorTargets
        keywordDraft = ""
        guard !paths.isEmpty else { return }
        writeCatalog { db in try Keyword.assign(db, paths: paths, to: ids) }
    }

    /// Gives the sheet's photos an existing keyword: one suggested below the field, or
    /// one that only some of them carry so far.
    func addKeywordToTargets(_ id: Int64, replacingTypedToken: Bool = false) {
        if replacingTypedToken {
            keywordDraft = Self.withoutLastKeyword(keywordDraft)
        }
        let ids = keywordEditorTargets
        writeCatalog { db in try Keyword.assign(db, keywordId: id, to: ids) }
    }

    func removeKeywordFromTargets(_ id: Int64) {
        let ids = keywordEditorTargets
        writeCatalog { db in try Keyword.remove(db, keywordId: id, from: ids) }
    }

    /// Gives a keyword to the selection without opening the sheet.
    func assignKeywordToTargets(_ id: Int64) {
        write { db, ids in try Keyword.assign(db, keywordId: id, to: ids) }
    }

    /// Keywords to offer below the field: those that match what is being typed, or the
    /// most used ones while nothing is typed. Keywords all photos carry are left out.
    var keywordSuggestions: [KeywordSummary] {
        let complete = Set(
            targetKeywords.filter { $0.photoCount >= keywordEditorTargets.count }.map(\.id))
        return Array(matches(for: keywordDraft, among: keywords.filter { !complete.contains($0.id) }).prefix(8))
    }

    /// The same for the field of the import preview. Keywords typed already are left out, and
    /// those whose name could not be typed there.
    func keywordSuggestions(for preview: ImportPreview) -> [KeywordSummary] {
        let typed = Set(Keyword.splitPaths(preview.keywordDraft).compactMap { $0.last.map(Keyword.fold) })
        let tree = keywordTree
        let found = matches(
            for: preview.keywordDraft, among: keywords.filter { !typed.contains(Keyword.fold($0.name)) })
        return Array(found.lazy.filter { Keyword.typed(tree.path(of: $0.id)) != nil }.prefix(8))
    }

    /// Puts a suggested keyword into the field of the import preview, with those above it.
    func addKeyword(_ id: Int64, to preview: ImportPreview) {
        guard let text = Keyword.typed(keywordTree.path(of: id)) else { return }
        preview.keywordDraft = Self.withoutLastKeyword(preview.keywordDraft) + text + ", "
    }

    /// The text without the keyword being typed, which only served to find a suggestion.
    private static func withoutLastKeyword(_ draft: String) -> String {
        guard let separator = draft.lastIndex(where: { $0 == "," || $0 == ";" }) else { return "" }
        return String(draft[...separator]) + " "
    }

    /// The keywords that fit what is typed last in `draft`, the best first.
    private func matches(for draft: String, among candidates: [KeywordSummary]) -> [KeywordSummary] {
        let typed = draft.split(
            omittingEmptySubsequences: false, whereSeparator: { $0 == "," || $0 == ";" || $0 == ">" }
        ).last ?? ""
        let token = Keyword.clean(String(typed)).lowercased()

        if token.isEmpty {
            return candidates.sorted { $0.photoCount > $1.photoCount }
        }
        let matches = candidates.filter { $0.name.lowercased().contains(token) }
        // Names that start with the text come before names that only contain it.
        let (starting, containing) = (
            matches.filter { $0.name.lowercased().hasPrefix(token) },
            matches.filter { !$0.name.lowercased().hasPrefix(token) }
        )
        return starting + containing
    }

    func promptToRename(_ keyword: KeywordSummary) {
        nameDraft = keyword.name
        namePrompt = .renameKeyword(keyword.id)
    }

    private func renameKeyword(_ id: Int64, to name: String) {
        guard let catalog else { return }
        let wasSelected = selection == .keyword(id)
        Task { [weak self] in
            do {
                let remaining = try await catalog.dbPool.write { db in
                    try Keyword.rename(db, id: id, name: name)
                }
                // Merged into another keyword: follow the photos there.
                if remaining != id, wasSelected { self?.selection = .keyword(remaining) }
            } catch {
                self?.reportFailedWrite(error)
            }
        }
    }

    func deleteKeyword(_ id: Int64) {
        writeCatalog { db in try Keyword.delete(db, id: id) }
    }

    func promptForNewKeyword(under parent: Int64?) {
        nameDraft = ""
        namePrompt = .newKeyword(parent: parent)
    }

    /// A keyword without photos, to build the tree before assigning. A name that exists
    /// already is moved under `parent` instead.
    private func createKeyword(named name: String, under parent: Int64?) {
        writeCatalog { db in
            guard let id = try Keyword.findOrCreate(db, name: name) else { return }
            try Keyword.setParent(db, id: id, parentId: parent)
        }
    }

    /// Puts a keyword under another one, or at the top with nil. The menu offers no
    /// place below the keyword itself, and the catalog refuses one.
    func moveKeyword(_ id: Int64, under parent: Int64?) {
        writeCatalog { db in try Keyword.setParent(db, id: id, parentId: parent) }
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
        case .colorLabel(let label):
            guard canRate else { return }
            performChange(.colorLabel(Dictionary(uniqueKeysWithValues: commandTargets.map { ($0, label) })),
                          name: PhotoColor.menuTitle)
        case .showLoupe: setViewMode(.loupe)
        case .zoom(let action):
            if viewMode == .develop {
                develop.zoom = action.scale(from: develop.zoom, fit: 1, limits: 0.25...8)
            } else {
                if viewMode == .grid { setViewMode(.loupe) }
                if viewMode == .loupe { loupeZoom = LoupeZoomRequest(action: action) }
            }
        case .showGrid: viewMode = .grid
        case .showMap: viewMode = .map
        case .showSimilar: showSimilar()
        case .showShortcuts: showsShortcuts = true
        case .andNext(let command):
            // With several photos selected there is no next one. The focus moves before the
            // grid hears of the change: a filter may hide the photo then.
            let isOnePhoto = commandTargets.count == 1 && commandTargets.first == focusedID
            perform(command)
            if isOnePhoto { moveFocus(by: 1) }
        case .next: moveFocus(by: 1)
        case .previous: moveFocus(by: -1)
        case .removeFromCollection: removeTargetsFromCollection()
        case .editKeywords: openKeywordEditor()
        case .editCaption: openCaptionEditor()
        case .toggleStacks: stacksExpanded.toggle()
        case .stack: stackTargets()
        case .unstack: unstackTargets()
        case .showDevelop: setViewMode(.develop)
        case .rotate(let direction):
            if viewMode == .develop {
                develop.apply(direction.title) { $0.rotate(direction) }
            } else if canRate {
                performChange(.rotate(commandTargets, direction), name: direction.title)
            }
        case .copySettings: copySettings()
        case .pasteSettings: pasteSettings()
        case .resetSettings: resetSettings()
        }
    }

    /// The loupe and the develop view open on the focused photo, or on the first one if
    /// nothing is selected. Without a photo they stay closed.
    func setViewMode(_ mode: ViewMode) {
        if mode == .loupe || mode == .develop {
            if focusedPhoto == nil, let first = items.first {
                focusedID = first.id
                selectedIDs = [first.id]
            }
            guard focusedPhoto != nil else { return }
        }
        viewMode = mode
    }

    /// Shows the grid with a filter of the caller's making.
    func showInGrid(_ change: (inout PhotoFilter) -> Void) {
        var next = filter
        change(&next)
        filter = next
        viewMode = .grid
    }

    /// Shows a folder or all photos in the grid, without filters, and selects these photos.
    /// One that is hidden in a closed stack is stood for by the photo on top.
    func show(_ photos: [ImportedPhotos.Photo], in scope: SidebarSelection) {
        viewMode = .grid
        resetFilter()
        selection = scope
        // Also if nothing else changed: only a new look is sure to have the photos.
        observeItems()
        photosToSelect = photos
    }

    private func selectShownPhotos() {
        guard !photosToSelect.isEmpty else { return }
        let ids = photosToSelect.compactMap { photo in
            [photo.id, photo.coverId].compactMap { $0 }.first { indexByID[$0] != nil }
        }
        photosToSelect = []
        guard let first = inGridOrder(ids).first else { return }
        select(Set(ids), clicked: first)
    }

    private func moveFocus(by offset: Int) {
        guard let focusedID, let index = indexByID[focusedID], !items.isEmpty else { return }
        let target = items[min(max(index + offset, 0), items.count - 1)].id
        self.focusedID = target
        selectedIDs = [target]
    }

    /// The photo with this id, if the grid shows it.
    func photo(withID id: Int64) -> GridPhoto? {
        indexByID[id].map { items[$0] }
    }

    /// The ids in the order the grid shows them.
    func inGridOrder(_ ids: [Int64]) -> [Int64] {
        ids.sorted { (indexByID[$0] ?? .max) < (indexByID[$1] ?? .max) }
    }

    /// In the clean-up views every photo shows by itself: excluding takes what is
    /// shown, and a stack must not hide a rejected photo or a copy.
    var collapsesStacks: Bool {
        !stacksExpanded && selection != .rejected && selection != .duplicates && selection != .damaged
    }

    /// The loupe rates the photo it shows, the grid rates its selection.
    var commandTargets: [Int64] {
        switch viewMode {
        case .loupe, .develop: focusedID.map { [$0] } ?? []
        case .grid, .map: Array(selectedIDs)
        }
    }

    /// What a command for many photos works on: its targets, or every photo shown if
    /// nothing is selected.
    var targetsOrAll: (ids: [Int64], isWholeView: Bool) {
        let targets = commandTargets
        return targets.isEmpty ? (items.map(\.id), true) : (targets, false)
    }

    var canRate: Bool { !commandTargets.isEmpty }

    private func setRating(_ rating: Int) {
        guard canRate else { return }
        performChange(.rating(Dictionary(uniqueKeysWithValues: commandTargets.map { ($0, rating) })),
                      name: L10n.text("Bewertung", en: "Rating"))
    }

    private func setFlag(_ flag: PhotoFlag) {
        guard canRate else { return }
        performChange(.flag(Dictionary(uniqueKeysWithValues: commandTargets.map { ($0, flag) })),
                      name: L10n.text("Markierung", en: "Flag"))
    }

    /// Runs a change on the command targets. The grid picks it up through its observation.
    func write(_ change: @escaping @Sendable (Database, [Int64]) throws -> Void) {
        let ids = commandTargets
        guard !ids.isEmpty else { return }
        writeCatalog { db in try change(db, ids) }
    }

    func writeCatalog(_ change: @escaping @Sendable (Database) throws -> Void) {
        guard let catalog else { return }
        enqueueWrite { try await catalog.dbPool.write { db in try change(db) } }
    }

    /// Runs a write once the ones before it are done. Quitting waits for it.
    func enqueueWrite(_ write: @escaping @Sendable () async throws -> Void) {
        let previous = pendingWrite
        pendingWrite = Task { [weak self] in
            await previous?.value
            do {
                try await write()
            } catch {
                self?.reportFailedWrite(error)
            }
        }
    }

    func reportFailedWrite(_ error: any Error) {
        errorMessage = L10n.text(
            "Änderung konnte nicht gespeichert werden: \(error.localizedDescription)",
            en: "Could not save the change: \(error.localizedDescription)"
        )
    }

    func loadFocusedDetail() {
        detailTask?.cancel()
        guard let catalog, let id = focusedID else {
            focusedDetail = nil
            developFocusChanged()
            return
        }
        if focusedDetail?.id != id { focusedDetail = nil }
        loadFocusedFaces()
        detailTask = Task { [weak self] in
            let observation = ValueObservation.tracking { db in
                try PhotoDetail.fetch(db, assetId: id)
            }.removeDuplicates()
            do {
                for try await detail in observation.values(in: catalog.dbPool) {
                    guard !Task.isCancelled, let self, self.focusedID == id else { return }
                    self.focusedDetail = detail
                    if self.develop.assetId != id { self.developFocusChanged() }
                }
            } catch {
                if !Task.isCancelled { self?.errorMessage = error.localizedDescription }
            }
        }
    }

    /// Has the new TIFFs take the place of the photos they were made from, also in the
    /// selection, the loupe and the develop view. With closed stacks those photos are about
    /// to leave the grid, and it is the TIFF the user goes on with.
    func replaceInSelection(_ copies: [Int64: Int64]) {
        successors.merge(copies) { $1 }
        selectSuccessors()
    }

    private func selectSuccessors() {
        for (source, copy) in successors where indexByID[copy] != nil {
            successors[source] = nil
            if selectedIDs.contains(source) { selectedIDs = selectedIDs.subtracting([source]).union([copy]) }
            if focusedID == source { focusedID = copy }
        }
    }

    /// Takes a new grid from the observation and keeps selection and focus valid. A photo
    /// can leave the grid while the loupe shows it, e.g. when it is rated below the
    /// rating filter. The loupe then moves on to the photo that took its place.
    private func itemsDidChange(_ result: GridSnapshot, generation: Int) {
        guard library.accept(result, generation: generation) else { return }
        selectSuccessors()
        selectShownPhotos()
        let newItems = result.rows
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

    static func makeImportPanel() -> NSOpenPanel {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.folder] + SupportedFormats.all.compactMap { UTType(filenameExtension: $0) }
        panel.prompt = L10n.text("Hinzufügen", en: "Add")
        panel.message = L10n.text(
            "Fotos oder Ordner auswählen. Von einem Ordner oder einer Speicherkarte zeigt Folio erst die Fotos.",
            en: "Choose photos or folders. Folio shows you the photos of a folder or a memory card first."
        )
        return panel
    }

    func choosePhotosToImport() {
        let panel = Self.makeImportPanel()
        guard panel.runModal() == .OK else { return }
        chooseAmong(panel.urls)
    }

    /// Shows the photos of the selected folders to choose from. Photos selected one by one
    /// need no second look and are added at once, unless they are on a memory card: those are
    /// to be copied, and somebody has to say where to.
    func chooseAmong(_ selection: [URL]) {
        guard let catalog, !isImporting else { return }
        let hasFolder = selection.contains {
            (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
        }
        let isOnCard = selection.contains(where: isOnMemoryCard)
        if hasFolder || isOnCard {
            importPreview = ImportPreview(selection, catalog: catalog, copies: isOnCard)
        } else {
            startImport(selection)
        }
    }

    /// Asks for the folder the photos of the preview are copied to.
    func chooseCopyFolder(for preview: ImportPreview) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = L10n.text("Wählen", en: "Choose")
        panel.message = L10n.text(
            "Ordner wählen, in den Folio die Fotos kopiert", en: "Choose the folder Folio copies the photos to")
        panel.directoryURL = preview.folder
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        preview.folder = folder
        preview.rememberDestination()
    }

    /// Adds or copies the photos ticked in the preview and closes it.
    @discardableResult
    func importTicked() -> Task<Void, Never>? {
        guard let preview = importPreview, preview.isReady, !isImporting else { return nil }
        let urls = preview.tickedURLs
        let destination = preview.destination
        guard destination == nil || requireTrust() else { return nil }
        let keywords = Keyword.splitPaths(preview.keywordDraft)
        // Else they would go with the preview.
        let originals = preview.takeOriginals()
        importPreview = nil
        return runImport { importer, report in
            defer { originals?.remove() }
            var importer = importer
            importer.keywords = keywords
            if let destination { return try await importer.addCopies(of: urls, to: destination, progress: report) }
            return try await importer.addFiles(urls, stacksResults: true, progress: report)
        }
    }

    func dismissImport() {
        if !isImporting { importProgress = nil }
    }

    /// Ends the import after the photos it is working on. What is in the catalog stays there,
    /// and the same import again brings in the rest.
    func cancelImport() { importTask?.cancel() }

    /// The returned task finishes after the last batch and the handoff to
    /// `importCompletion`. Preview generation runs separately in `previewTask`.
    @discardableResult
    func startImport(_ selection: [URL], showing: Bool = false) -> Task<Void, Never>? {
        guard !selection.isEmpty else { return nil }
        return runImport(showing: showing ? selection : []) { importer, report in
            try await importer.addSelection(selection, progress: report)
        }
    }

    private func runImport(
        showing shown: [URL] = [],
        _ work: @escaping @Sendable (Importer, @escaping @Sendable (ImportProgress) -> Void) async throws -> ImportProgress
    ) -> Task<Void, Never>? {
        guard let catalog, !isFinishing, !isImporting else { return nil }
        isImporting = true
        analysisTask?.cancel()
        importProgress = ImportProgress()

        let previewLevel = importPreviewLevel
        let task = Task { [self] in
            await analysisTask?.value
            var importer = Importer(catalog: catalog)
            importer.previewLevel = previewLevel
            do {
                let result = try await work(importer) { [weak self] progress in
                    Task { @MainActor in
                        guard let self, self.isImporting else { return }
                        self.importProgress = progress
                    }
                }
                importProgress = result
                if case .failed(let reason) = result.stop {
                    errorMessage = L10n.text("Import angehalten: \(reason)", en: "Import stopped: \(reason)")
                }
            } catch is CancellationError {
                importProgress?.isScanning = false
                importProgress?.stop = .cancelled
            } catch {
                errorMessage = L10n.text(
                    "Import fehlgeschlagen: \(error.localizedDescription)",
                    en: "Import failed: \(error.localizedDescription)"
                )
            }
            isImporting = false
            // A later failure can still leave earlier batches committed.
            finishImport()
            if !shown.isEmpty, !Task.isCancelled { await showImported(shown) }
            importOpenedPhotos()
        }
        importTask = task
        return task
    }

    /// Reimport replaces previews at the same URLs. Finish pending edits before
    /// readers of those files start, including for files collected from another app.
    func finishImport() {
        thumbnailsChanged()
        importCompletion?.cancel()
        analysisTask?.cancel()
        startEditRendering()
        importCompletion = Task { [weak self] in
            await self?.analysisTask?.value
            await self?.editRenderTask?.value
            guard !Task.isCancelled, let self else { return }
            self.startPreviewWork()
            self.importCompletion = nil
            self.startAnalysis()
        }
    }

    /// Follows everything the window shows of the catalog.
    func observeCatalog() {
        observeItems()
        observeFolders()
        observeCollections()
        observeKeywords()
        observePeople()
        observeCleanup()
        observeDevelopers()
        observeHandoffs()
        observeEditedCopies()
        observeTimeline()
        observeFacets()
        observePresets()
    }

    /// Follows one query of the catalog, or of `source`, and hands every new result to
    /// `onChange`. An earlier observation in `task` ends. Results that are equal to the
    /// one before are left out; an error ends the observation and is shown.
    func observe<Value: Sendable & Equatable>(
        _ task: ReferenceWritableKeyPath<AppModel, Task<Void, Never>?>,
        in source: (any DatabaseReader)? = nil,
        _ fetch: @escaping @Sendable (Database) throws -> Value,
        onChange: @escaping @MainActor (AppModel, Value) -> Void
    ) {
        guard let source = source ?? catalog?.dbPool else { return }
        self[keyPath: task]?.cancel()
        self[keyPath: task] = Task { [weak self] in
            do {
                for try await value in ValueObservation.tracking(fetch).removeDuplicates().values(in: source) {
                    guard !Task.isCancelled, let self else { return }
                    onChange(self, value)
                }
            } catch {
                if !Task.isCancelled { self?.errorMessage = error.localizedDescription }
            }
        }
    }

    private func observeFolders() {
        observe(\.foldersTask, FolderSummary.fetchSummaries) { $0.folders = $1 }
    }

    private func observeCollections() {
        observe(\.collectionsTask, CollectionList.fetch) { $0.collectionsDidChange($1) }
    }

    private func collectionsDidChange(_ list: CollectionList) {
        collections = list.collections
        collectionGroups = NameTree(list.groups)
        switch selection {
        case .collection, .collectionGroup: break
        default: return
        }
        if selectedCollection != nil || selectedCollectionGroup != nil {
            // The list may have arrived after the selection, or the rule has changed.
            applyScope()
        } else {
            selection = .all
        }
    }

    private func observeKeywords() {
        observe(\.keywordsTask, KeywordSummary.fetchSummaries) { $0.keywordsDidChange($1) }
    }

    private func observeCleanup() {
        observe(\.cleanupTask, CleanupSummary.fetch) { $0.cleanup = $1 }
    }

    private func observeDevelopers() {
        observe(\.developersTask, ExternalDeveloper.fetchAll) { $0.developers = $1 }
    }

    private func observePresets() {
        observe(\.presetsTask, in: shared?.database, DevelopPreset.fetchAll) { $0.presets = $1 }
    }

    private func observeHandoffs() {
        observe(\.handoffsTask, HandoffSummary.fetch) { model, summary in
            let hadOpen = model.handoffs.open > 0
            model.handoffs = summary
            model.handoffsDidChange(hadOpen: hadOpen)
        }
    }

    private func observeEditedCopies() {
        observe(\.editedCopiesTask, EditedCopyFolder.fetchAll) { model, _ in model.followEditedCopies() }
    }

    private func keywordsDidChange(_ newKeywords: [KeywordSummary]) {
        keywords = newKeywords
        keywordTree = KeywordTree(newKeywords)
        let known = Set(newKeywords.map(\.id))
        if case .keyword(let id) = selection, !known.contains(id) { selection = .all }
        if let id = filter.keywordId, !known.contains(id) { filter.keywordId = nil }
    }

    private func observeItems() {
        guard let catalog else { return }
        let filter = filter
        let collapsing = collapsesStacks

        itemsTask?.cancel()
        // Another view: what it does not show must not take the selection later on.
        successors = [:]
        photosToSelect = []
        let generation = library.beginQuery()
        itemsTask = Task { [weak self] in
            let observation = ValueObservation
                .tracking { db in try GridPhoto.fetchGrid(db, filter: filter, collapsingStacks: collapsing) }
                .removeDuplicates()
            do {
                var previous = self?.library.grid
                for try await items in observation.values(in: catalog.dbPool) {
                    guard !Task.isCancelled, self != nil else { return }
                    let snapshot = await Task.detached { [previous] in
                        GridSnapshot(items, previous: previous)
                    }.value
                    guard !Task.isCancelled else { return }
                    self?.itemsDidChange(snapshot, generation: generation)
                    previous = snapshot
                }
            } catch {
                self?.errorMessage = error.localizedDescription
            }
        }
    }

    private func observeTimeline() {
        let filter = filter
        observe(\.timelineTask, { db in try TimelineBucket.fetchTimeline(db, filter: filter) }) { $0.timeline = $1 }
    }

    private func observeFacets() {
        let scope = filter.scope
        observe(\.facetsTask, { db in try FilterFacets.fetch(db, scope: scope) }) { $0.facets = $1 }
    }
}
