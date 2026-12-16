import FolioCatalog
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
    var selectedIDs: Set<Int64> = []
    var focusedID: Int64?
    var focusedDetail: PhotoDetail?
    var lastFocusedIndex = 0
    private(set) var grid = GridSnapshot()
    private(set) var generation = 0
    private var displayedGeneration: Int?
    var isCurrent: Bool { generation == displayedGeneration && searchText == filter.text }

    func beginQuery() -> Int {
        generation += 1
        return generation
    }

    func accept(_ result: GridSnapshot, generation: Int) -> Bool {
        guard generation == self.generation else { return false }
        grid = result
        displayedGeneration = generation
        return true
    }
}
