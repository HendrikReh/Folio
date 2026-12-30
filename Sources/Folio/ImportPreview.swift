import AppKit
import FolioCatalog
import FolioCore
import FolioImport
import Observation

/// What the user chose in the import dialog, before any of it is in the catalog: the photos
/// found, and which of them are ticked.
@MainActor @Observable
final class ImportPreview: Identifiable {
    private(set) var urls: [URL]
    @ObservationIgnored private let catalog: Catalog
    @ObservationIgnored let thumbnails = ImportThumbnails()

    /// The photos as the chosen way of importing sees them, see `copies`.
    private(set) var candidates = ImportCandidates()
    @ObservationIgnored private var inPlace = ImportCandidates()
    @ObservationIgnored private var forCopying: ImportCandidates?
    /// Goes up when the states of the photos change.
    private(set) var generation = 0
    private(set) var isScanning = true
    private(set) var foundCount = 0
    private(set) var problem: String?
    private(set) var ticks: [Bool] = []
    /// The photos the grid shows, as positions in `candidates.files`.
    private(set) var visible: [Int] = []

    /// The folder whose photos the grid shows, with those below it. Nil for all.
    var shownFolder: Int? { didSet { if shownFolder != oldValue { updateVisible() } } }
    var hidesKnown = false { didSet { if hidesKnown != oldValue { updateVisible() } } }

    /// What is typed into the field for keywords, see `Keyword.splitPaths`. Every photo added
    /// gets them.
    var keywordDraft = ""

    // MARK: From a library

    /// The photos chosen in Apple Photos. Their originals are fetched first, and can only be
    /// copied: the files fetched are gone after the import.
    @ObservationIgnored private let library: (@Sendable () -> [LibraryPhoto])?
    @ObservationIgnored private var originals: LibraryOriginals?
    @ObservationIgnored private var isClosed = false
    var isFromLibrary: Bool { library != nil }
    let libraryCount: Int
    private(set) var isFetching = false
    private(set) var fetchedCount = 0
    /// The photos whose originals could not be fetched.
    private(set) var fetchErrors = BatchErrors()

    /// Hands over the files fetched. Who takes them has to remove them.
    func takeOriginals() -> LibraryOriginals? {
        defer { originals = nil }
        return originals
    }

    /// Thousands of files take a second to delete.
    private func removeOriginals() {
        guard let originals = takeOriginals() else { return }
        Task.detached(priority: .utility) { originals.remove() }
    }

    private func fetchOriginals(_ library: @escaping @Sendable () -> [LibraryPhoto]) async throws {
        isFetching = true
        defer { isFetching = false }
        let photos = await PictureWork.run(qos: .userInitiated) { library() }
        let fetched = try await LibraryOriginals.fetch(photos) { [weak self] count in
            Task { @MainActor in self?.fetchedCount = count }
        }
        originals = fetched
        guard !isClosed, !Task.isCancelled else {
            removeOriginals()
            throw CancellationError()
        }
        fetchErrors = fetched.errors
        urls = [fetched.folder]
    }

    // MARK: Copying

    /// Whether the photos are copied into `folder` and the copies added. Else they are added
    /// where they are.
    var copies: Bool { didSet { if copies != oldValue { showCandidates() } } }
    var folder: URL? { didSet { if folder != oldValue { checkFolder() } } }
    var subfolders: CopyDestination.Subfolders
    /// Why nothing can be copied to `folder`.
    private(set) var folderProblem: String?
    private(set) var freeBytes: Int64?
    /// Looks for the photos in the catalog by their content, the first time they are to be
    /// copied.
    private(set) var isChecking = false
    private(set) var checkedCount = 0
    @ObservationIgnored private(set) var checkTask: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults

    static let folderKey = "importCopyFolder"
    static let subfoldersKey = "importCopySubfolders"
    static let renamesKey = "importRenames"
    static let patternKey = "importNamePattern"
    static let savedPatternsKey = "importNamePatterns"

    var destination: CopyDestination? {
        guard copies, let folder else { return nil }
        return CopyDestination(folder: folder, subfolders: subfolders, names: renames ? pattern : nil)
    }

    // MARK: New names

    /// Whether the copies are named by `pattern`.
    var renames: Bool
    var pattern: NamePattern
    private(set) var savedPatterns: [SavedNamePattern]
    /// The saved pattern `pattern` came from. It may have been changed since.
    private(set) var patternName: String?
    /// Where the first photo ticked goes, with its new name. Nil without new names.
    private(set) var example: Example?

    struct Example: Equatable {
        var source: String
        var copy: String
    }

    /// Enough of the photos ticked to have all files of the first shot.
    var firstTicked: [URL] {
        var urls: [URL] = []
        for (file, isTicked) in zip(candidates.files, ticks) where isTicked {
            urls.append(file.url)
            if urls.count == 8 { break }
        }
        return urls
    }

    func updateExample() async {
        let photos = firstTicked
        guard let destination, let names = destination.names, names.problem == nil, let first = photos.first else {
            example = nil
            return
        }
        let copy = await PictureWork.runUnlessCancelled(qos: .userInitiated) { destination.example(for: photos) }
        guard !Task.isCancelled else { return }
        example = copy.flatMap { $0 }.map { Example(source: first.lastPathComponent, copy: $0) }
    }

    /// Puts a placeholder at the insertion point or in place of the selection, else at the end.
    /// Returns the place behind it.
    func insert(_ placeholder: NamePattern.Placeholder, at selection: Range<String.Index>?) -> String.Index {
        var text = pattern.text
        let end = text.endIndex
        let range = selection.flatMap { $0.upperBound <= end ? $0 : nil } ?? end..<end
        let offset = text.utf16.distance(from: text.startIndex, to: range.lowerBound) + placeholder.token.utf16.count
        text.replaceSubrange(range, with: placeholder.token)
        pattern.text = text
        return text.utf16.index(text.startIndex, offsetBy: offset)
    }

    func apply(_ saved: SavedNamePattern) { (pattern, patternName) = (saved.pattern, saved.name) }

    /// Saves the pattern under a name. One of that name is replaced; case does not count.
    func savePattern(named name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        var saved = savedPatterns.filter { $0.name.localizedCaseInsensitiveCompare(name) != .orderedSame }
        saved.append(SavedNamePattern(name: name, pattern: pattern))
        store(saved.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending })
        patternName = name
    }

    func deletePattern(_ saved: SavedNamePattern) {
        store(savedPatterns.filter { $0.name != saved.name })
        if patternName == saved.name { patternName = nil }
    }

    private func store(_ patterns: [SavedNamePattern]) {
        savedPatterns = patterns
        if let data = try? JSONEncoder().encode(patterns) { defaults.set(data, forKey: Self.savedPatternsKey) }
    }

    private static func read<Value: Decodable>(_ type: Value.Type, _ key: String, from defaults: UserDefaults) -> Value? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    // MARK: Ready

    /// True once the photos ticked can be added or copied.
    var isReady: Bool {
        guard !isScanning, problem == nil, tickedCount > 0 else { return false }
        guard copies else { return !isFromLibrary }
        return !isChecking && folder != nil && folderProblem == nil && (!renames || pattern.problem == nil)
    }

    /// True if the photos ticked are larger than the room there is. Some may be there already.
    var lacksRoom: Bool { copies && (freeBytes.map { $0 < tickedBytes } ?? false) }

    /// Keeps the folder, its subfolders and the pattern for the next import.
    func rememberDestination() {
        if let folder { defaults.set(folder.path, forKey: Self.folderKey) }
        defaults.set(subfolders.rawValue, forKey: Self.subfoldersKey)
        defaults.set(renames, forKey: Self.renamesKey)
        if let data = try? JSONEncoder().encode(pattern) { defaults.set(data, forKey: Self.patternKey) }
    }

    private func checkFolder() {
        guard let folder else { return (folderProblem, freeBytes) = (nil, nil) }
        folderProblem = CopyDestination(folder: folder).problem(copying: urls, catalog: catalog.url)?.localizedDescription
        let values = try? folder.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
        ])
        // The first counts what macOS would clear away, but is 0 on exFAT.
        let room = max(values?.volumeAvailableCapacityForImportantUsage ?? 0, Int64(values?.volumeAvailableCapacity ?? 0))
        freeBytes = values == nil ? nil : room
    }

    /// Shows the photos as adding or copying sees them. What the user ticked or unticked against
    /// the suggestion stays so.
    private func showCandidates() {
        guard !isScanning, problem == nil else { return }
        if copies, forCopying == nil {
            startChecking()
            return
        }
        let shown = copies ? forCopying ?? inPlace : inPlace
        let (old, oldTicks) = (candidates.files, ticks)
        candidates = shown
        generation += 1
        ticks = shown.files.indices.map { position in
            guard old.indices.contains(position), oldTicks[position] != old[position].isSuggested else {
                return shown.files[position].isSuggested
            }
            return oldTicks[position] && canTick(position)
        }
        updateTotals()
        updateVisible()
    }

    private func startChecking() {
        guard !isChecking, !inPlace.files.isEmpty else { return }
        isChecking = true
        checkedCount = 0
        checkTask = Task { [weak self, inPlace, catalog] in
            defer { self?.isChecking = false }
            do {
                let found = try await inPlace.forCopying(in: catalog) { [weak self] count in
                    Task { @MainActor in self?.checkedCount = count }
                }
                guard let self, !Task.isCancelled else { return }
                forCopying = found
                if copies { showCandidates() }
            } catch {
                guard !Task.isCancelled else { return }
                self?.problem = error.localizedDescription
            }
        }
    }

    /// Ends what still runs when the preview closes, and removes the files fetched for it.
    func close() {
        isClosed = true
        checkTask?.cancel()
        removeOriginals()
    }

    /// How many of the photos before a position are ticked, suggested, or both: the numbers of
    /// a folder are the difference between its two ends.
    private var totals = [Totals()]

    private struct Totals {
        var ticked = 0
        var suggested = 0
        var both = 0
        var bytes: Int64 = 0
    }

    /// `copies` is the way suggested: for a memory card, copying.
    convenience init(_ urls: [URL], catalog: Catalog, copies: Bool = false, defaults: UserDefaults = .standard) {
        self.init(urls, library: nil, count: 0, catalog: catalog, copies: copies, defaults: defaults)
    }

    /// For photos of a library, which `library` looks up. That may take a while.
    convenience init(
        library: @escaping @Sendable () -> [LibraryPhoto], count: Int, catalog: Catalog, defaults: UserDefaults = .standard
    ) {
        self.init([], library: library, count: count, catalog: catalog, copies: true, defaults: defaults)
    }

    private init(
        _ urls: [URL], library: (@Sendable () -> [LibraryPhoto])?, count: Int, catalog: Catalog, copies: Bool,
        defaults: UserDefaults
    ) {
        self.urls = urls
        self.library = library
        libraryCount = count
        self.catalog = catalog
        self.copies = copies
        self.defaults = defaults
        subfolders = defaults.string(forKey: Self.subfoldersKey).flatMap(CopyDestination.Subfolders.init) ?? .yearAndDay
        folder = defaults.string(forKey: Self.folderKey).map { URL(filePath: $0, directoryHint: .isDirectory) }
        renames = defaults.bool(forKey: Self.renamesKey)
        let pattern = Self.read(NamePattern.self, Self.patternKey, from: defaults) ?? NamePattern()
        let saved = Self.read([SavedNamePattern].self, Self.savedPatternsKey, from: defaults) ?? []
        self.pattern = pattern
        savedPatterns = saved
        patternName = saved.first { $0.pattern == pattern }?.name
        checkFolder()
    }

    func scan() async {
        do {
            if let library, originals == nil { try await fetchOriginals(library) }
            let found = try await ImportCandidates.find(urls, in: catalog) { [weak self] count in
                Task { @MainActor in self?.foundCount = count }
            }
            inPlace = found
            candidates = found
            ticks = found.files.map(\.isSuggested)
            updateTotals()
            shownFolder = found.folders.filter { $0.depth == 0 }.count == 1 ? 0 : nil
            updateVisible()
            if copies { startChecking() }
        } catch is CancellationError {
            return
        } catch {
            problem = error.localizedDescription
        }
        isScanning = false
    }

    // MARK: Ticks

    var tickedCount: Int { totals.last?.ticked ?? 0 }
    var tickedBytes: Int64 { totals.last?.bytes ?? 0 }
    var tickedURLs: [URL] { zip(candidates.files, ticks).filter(\.1).map(\.0.url) }

    func count(_ state: ImportCandidates.State) -> Int {
        candidates.files.count { $0.state == state }
    }

    /// Photos that are in the catalog unchanged cannot be added again. Copying them is
    /// possible one by one, e.g. if the file in the library is damaged.
    func canTick(_ position: Int) -> Bool { copies || candidates.files[position].state != .inCatalog }

    func setTicks(_ positions: some Sequence<Int>, to isTicked: Bool) {
        var changed = ticks
        for position in positions where canTick(position) { changed[position] = isTicked }
        guard changed != ticks else { return }
        ticks = changed
        updateTotals()
    }

    /// Ticks the photos shown, except excluded ones: those come back only one by one.
    func tickVisible() {
        setTicks(visible.filter { candidates.files[$0].isSuggested }, to: true)
    }

    func untickVisible() { setTicks(visible, to: false) }

    /// The numbers of a folder with everything below it, or of all photos.
    func summary(of folder: Int?) -> FolderSummary {
        let files = folder.map { candidates.folders[$0].files } ?? candidates.files.indices
        let (first, last) = (totals[files.lowerBound], totals[files.upperBound])
        let ticked = last.ticked - first.ticked
        let suggested = last.suggested - first.suggested
        let state: NSControl.StateValue =
            ticked == 0 ? .off : last.both - first.both == suggested ? .on : .mixed
        return FolderSummary(count: files.count, ticked: ticked, state: state, canTick: ticked > 0 || suggested > 0)
    }

    struct FolderSummary: Equatable {
        var count: Int
        var ticked: Int
        var state: NSControl.StateValue
        var canTick: Bool
    }

    /// A click on the checkbox of a folder: ticks what is missing, or takes all ticks away.
    func toggle(folder: Int?) {
        let files = folder.map { candidates.folders[$0].files } ?? candidates.files.indices
        if summary(of: folder).state == .on {
            setTicks(files, to: false)
        } else {
            setTicks(files.filter { candidates.files[$0].isSuggested }, to: true)
        }
    }

    private func updateTotals() {
        var sum = Totals()
        var all = [sum]
        all.reserveCapacity(ticks.count + 1)
        for (file, isTicked) in zip(candidates.files, ticks) {
            if isTicked { (sum.ticked, sum.bytes) = (sum.ticked + 1, sum.bytes + file.size) }
            if file.isSuggested { sum.suggested += 1 }
            if isTicked, file.isSuggested { sum.both += 1 }
            all.append(sum)
        }
        totals = all
    }

    private func updateVisible() {
        let files = shownFolder.map { candidates.folders[$0].files } ?? candidates.files.indices
        visible = hidesKnown ? files.filter { candidates.files[$0].state != .inCatalog } : Array(files)
    }
}

/// A name pattern kept for further imports.
struct SavedNamePattern: Codable, Equatable, Identifiable {
    var name: String
    var pattern: NamePattern
    var id: String { name }
}

/// Thumbnails of files that are not in the catalog. They live as long as the preview.
@MainActor
final class ImportThumbnails {
    private let cache: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 1_500
        return cache
    }()
    /// Files without a usable embedded preview are decoded whole, which takes up to 200 MB each.
    private let gate = PictureWork.Gate(limit: 6)

    enum Result {
        case image(NSImage)
        case unreadable
        case cancelled
    }

    func thumbnail(of url: URL) async -> Result {
        if let cached = cache.object(forKey: url as NSURL) { return .image(cached) }
        await gate.enter()
        defer { gate.leave() }
        let decoded = await PictureWork.runUnlessCancelled(qos: .userInitiated) {
            ImportCandidates.File.thumbnail(of: url)
        }
        guard let decoded else { return .cancelled }
        guard let cg = decoded?.image else { return .unreadable }
        let image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        cache.setObject(image, forKey: url as NSURL)
        return .image(image)
    }
}
