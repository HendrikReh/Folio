import AppKit
import FolioCatalog
import FolioCore
import FolioImport
import Observation

/// What the user chose in the import dialog, before any of it is in the catalog: the photos
/// found, and which of them are ticked.
@MainActor @Observable
final class ImportPreview: Identifiable {
    let urls: [URL]
    @ObservationIgnored private let catalog: Catalog
    @ObservationIgnored let thumbnails = ImportThumbnails()

    private(set) var candidates = ImportCandidates()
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

    /// How many of the photos before a position are ticked, suggested, or both: the numbers of
    /// a folder are the difference between its two ends.
    private var totals = [Totals()]

    private struct Totals {
        var ticked = 0
        var suggested = 0
        var both = 0
    }

    init(_ urls: [URL], catalog: Catalog) {
        self.urls = urls
        self.catalog = catalog
    }

    func scan() async {
        do {
            let found = try await ImportCandidates.find(urls, in: catalog) { [weak self] count in
                Task { @MainActor in self?.foundCount = count }
            }
            candidates = found
            ticks = found.files.map(\.isSuggested)
            updateTotals()
            shownFolder = found.folders.filter { $0.depth == 0 }.count == 1 ? 0 : nil
            updateVisible()
        } catch is CancellationError {
            return
        } catch {
            problem = error.localizedDescription
        }
        isScanning = false
    }

    // MARK: Ticks

    var tickedCount: Int { totals.last?.ticked ?? 0 }
    var tickedURLs: [URL] { zip(candidates.files, ticks).filter(\.1).map(\.0.url) }

    func count(_ state: ImportCandidates.State) -> Int {
        candidates.files.count { $0.state == state }
    }

    /// Photos that are in the catalog unchanged cannot be ticked.
    func canTick(_ position: Int) -> Bool { candidates.files[position].state != .inCatalog }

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
            if isTicked { sum.ticked += 1 }
            if file.isSuggested { sum.suggested += 1 }
            if isTicked, file.isSuggested { sum.both += 1 }
            all.append(sum)
        }
        totals = all
    }

    private func updateVisible() {
        let files = shownFolder.map { candidates.folders[$0].files } ?? candidates.files.indices
        visible = hidesKnown ? files.filter { canTick($0) } : Array(files)
    }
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
