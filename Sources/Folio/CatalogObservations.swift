import FolioCatalog
import GRDB

/// Each query has one current task. A replaced task may still be unwinding a
/// database read or building a snapshot, so keep its handle until it returns.
@MainActor
final class CatalogObservations {
    enum Key: Sendable {
        case folders, collections, keywords, cleanup, developers, handoffs, editedCopies
        case targetKeywords, items, timeline, facets, detail, presets, people, sidecars
    }

    private var current: [Key: Int] = [:]
    private var tasks: [Int: Task<Void, Never>] = [:]
    private var nextID = 0
    private var finished = false

    /// Every stream has the same replacement, deduplication and error policy.
    /// Callbacks that suspend must check cancellation again before publishing.
    func observe<Value: Sendable & Equatable>(
        _ key: Key, in source: any DatabaseReader,
        _ fetch: @escaping @Sendable (Database) throws -> Value,
        onError: @escaping @MainActor (any Error) -> Void,
        onChange: @escaping @MainActor (Value) async -> Void
    ) {
        replace(key) {
            do {
                for try await value in ValueObservation.tracking(fetch).removeDuplicates().values(in: source) {
                    guard !Task.isCancelled else { return }
                    await onChange(value)
                }
            } catch {
                if !Task.isCancelled { onError(error) }
            }
        }
    }

    /// Build the ID index away from the main actor. Only the current query
    /// may publish the result, even if a replacement arrived during indexing.
    func observeGrid(
        in source: any DatabaseReader, filter: PhotoFilter, collapsing: Bool, initial: GridSnapshot,
        onError: @escaping @MainActor (any Error) -> Void,
        onChange: @escaping @MainActor (GridSnapshot) -> Void
    ) {
        var previous = initial
        observe(.items, in: source, { db in
            try GridPhoto.fetchGrid(db, filter: filter, collapsingStacks: collapsing)
        }, onError: onError) { rows in
            let snapshot = await Task.detached { [previous] in
                GridSnapshot(rows, previous: previous)
            }.value
            guard !Task.isCancelled else { return }
            previous = snapshot
            onChange(snapshot)
        }
    }

    struct SidecarState: Sendable, Equatable {
        let enabled: Bool
        let pending: Int
        let revision: Int64

        static func fetch(_ db: Database) throws -> Self {
            try Self(enabled: SidecarQueue.isEnabled(db), pending: SidecarQueue.pendingCount(db),
                     revision: SidecarQueue.revision(db))
        }
    }

    private func replace(_ key: Key, run: @escaping @MainActor () async -> Void) {
        guard !finished else { return }
        cancel(key)
        nextID += 1
        let id = nextID
        current[key] = id
        tasks[id] = Task { [weak self] in
            if !Task.isCancelled { await run() }
            self?.tasks[id] = nil
            if self?.current[key] == id { self?.current[key] = nil }
        }
    }

    func cancel(_ key: Key) {
        if let id = current.removeValue(forKey: key) { tasks[id]?.cancel() }
    }

    func finish() async {
        finished = true
        let pending = Array(tasks.values)
        for task in pending { task.cancel() }
        for task in pending { await task.value }
    }

    deinit {
        for task in tasks.values { task.cancel() }
    }
}
