import FolioCatalog
import FolioImport
import Foundation
import Observation

/// An immutable result shared with AppKit. Identity of the index means exactly the
/// same photos in the same order, even when badges have changed.
final class GridSnapshot: Sendable {
    final class Order: Sendable {
        let positions: [Int64: Int]

        init(_ rows: [GridPhoto]) {
            positions = Dictionary(uniqueKeysWithValues: rows.enumerated().map { ($1.id, $0) })
        }
    }

    let rows: [GridPhoto]
    let order: Order

    init(_ rows: [GridPhoto] = [], previous: GridSnapshot? = nil) {
        self.rows = rows
        if let previous, rows.count == previous.rows.count,
           zip(rows, previous.rows).allSatisfy({ $0.id == $1.id }) {
            order = previous.order
        } else {
            order = Order(rows)
        }
    }
}

/// Presentation state belongs to the single library window. Each new query invalidates
/// the last result immediately, even when the user switches back before a read finishes.
@MainActor @Observable
final class LibraryWindow {
    var selection: SidebarSelection? = .all
    var filter = PhotoFilter()
    var searchText = ""
    private(set) var selectedIDs: Set<Int64> = []
    private(set) var focusedID: Int64? {
        didSet {
            if let focusedID, let index = indexByID[focusedID] { lastFocusedIndex = index }
        }
    }
    var focusedDetail: PhotoDetail?
    private var lastFocusedIndex = 0
    private var indexByID: [Int64: Int] { grid.order.positions }
    private var items: [GridPhoto] { grid.rows }
    @ObservationIgnored private var successors: [Int64: Int64] = [:]
    @ObservationIgnored var photosToSelect: [ImportedPhotos.Photo] = []
    private(set) var grid = GridSnapshot()
    private(set) var generation = 0
    private var displayedGeneration: Int?
    var isCurrent: Bool { generation == displayedGeneration && searchText == filter.text }

    func beginQuery() -> Int {
        // Delayed imports and editor replacements only apply to their original query.
        successors = [:]
        photosToSelect = []
        generation += 1
        return generation
    }

    func accept(_ result: GridSnapshot, generation: Int, mode: ViewMode = .grid) -> Bool {
        guard generation == self.generation else { return false }
        grid = result
        displayedGeneration = generation
        reconcileSelection(in: mode)
        return true
    }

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

    private func selectShownPhotos() {
        guard !photosToSelect.isEmpty else { return }
        let ids = photosToSelect.compactMap { photo in
            [photo.id, photo.coverId].compactMap { $0 }.first { indexByID[$0] != nil }
        }
        photosToSelect = []
        guard let first = inGridOrder(ids).first else { return }
        select(Set(ids), clicked: first)
    }

    func moveFocus(by offset: Int) {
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

    /// The loupe rates the photo it shows, the grid rates its selection.
    func commandTargets(in viewMode: ViewMode) -> [Int64] {
        switch viewMode {
        case .loupe, .develop: focusedID.map { [$0] } ?? []
        case .grid, .map: Array(selectedIDs)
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

    /// When a filter hides the focused photo, the loupe stays at the same
    /// position if possible. In the grid the focus can simply disappear.
    private func reconcileSelection(in viewMode: ViewMode) {
        selectSuccessors()
        selectShownPhotos()
        let newItems = grid.rows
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
        }
    }
}
