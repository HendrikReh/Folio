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

    /// Which commits make a query run again. Either way it runs on a reader, after the
    /// commit. `ValueObservation.tracking(_:)` without a region would run it on the writer,
    /// inside the commit: with 100,000 photos every batch of an import, and every rating
    /// between two of them, waited for all queries of the sidebar one after another.
    enum Tracking: Sendable, CaseIterable {
        /// Commits to the tables the first run read. Only for a query that reads the same
        /// tables whatever it finds in them.
        case sameTables
        /// Every commit, for a query whose rows decide what it reads next.
        case everyCommit
    }

    private var current: [Key: Int] = [:]
    private var tasks: [Int: Task<Void, Never>] = [:]
    private var nextID = 0
    private var finished = false

    /// Every stream has the same replacement, deduplication and error policy.
    /// Callbacks that suspend must check cancellation again before publishing.
    func observe<Value: Sendable & Equatable>(
        _ key: Key, in source: any DatabaseReader, tracking: Tracking = .sameTables,
        _ fetch: @escaping @Sendable (Database) throws -> Value,
        onError: @escaping @MainActor (any Error) -> Void,
        onChange: @escaping @MainActor (Value) async -> Void
    ) {
        let observation = switch tracking {
        case .sameTables: ValueObservation.trackingConstantRegion(fetch)
        case .everyCommit: ValueObservation.tracking(region: .fullDatabase, fetch: fetch)
        }
        replace(key) {
            do {
                for try await value in observation.removeDuplicates().values(in: source) {
                    guard !Task.isCancelled else { return }
                    await onChange(value)
                }
            } catch {
                if !Task.isCancelled { onError(error) }
            }
        }
    }

    /// Rows with the time their read began. Equal rows are the same result.
    private struct GridRead: Sendable, Equatable {
        let rows: [GridPhoto]
        let start: ContinuousClock.Instant

        static func == (a: Self, b: Self) -> Bool { a.rows == b.rows }
    }

    /// Build the ID index away from the main actor. Only the current query
    /// may publish the result, even if a replacement arrived during indexing.
    func observeGrid(
        in source: any DatabaseReader, filter: PhotoFilter, collapsing: Bool, initial: GridSnapshot,
        importing: Bool = false,
        onError: @escaping @MainActor (any Error) -> Void,
        onChange: @escaping @MainActor (GridSnapshot) -> Void
    ) {
        let record = InteractionStage.record
        var previous = initial
        let fetch: @Sendable (Database) throws -> GridRead = { db in
            record?(.reading)
            defer { record?(.fetched) }
            let start = ContinuousClock.now
            return try GridRead(rows: GridPhoto.fetchGrid(db, filter: filter, collapsingStacks: collapsing), start: start)
        }
        let publish: @MainActor (GridRead) async -> Void = { read in
            let snapshot = await Task.detached { [previous] in
                record?(.indexing)
                defer { record?(.indexed) }
                return GridSnapshot(read.rows, previous: previous, readAt: read.start)
            }.value
            guard !Task.isCancelled else { return }
            previous = snapshot
            onChange(snapshot)
            record?(.published)
        }
        if importing {
            observeImportChanges(in: source, fetch: fetch, onError: onError, onChange: publish)
        } else {
            observe(.items, in: source, fetch, onError: onError, onChange: publish)
        }
    }

    /// During import, observe inexpensive invalidations instead of asking GRDB
    /// for the entire grid on every commit. A fresh subscription always reads
    /// immediately. Replacing it cancels any sleep and suppresses stale results.
    func observeImportChanges<Value: Equatable & Sendable>(
        in source: any DatabaseReader,
        fetch: @escaping @Sendable (Database) throws -> Value,
        wait: @escaping @Sendable (ContinuousClock.Instant) async throws -> Void = { try await Task.sleep(until: $0, clock: .continuous) },
        onError: @escaping @MainActor (any Error) -> Void,
        onChange: @escaping @MainActor (Value) async -> Void
    ) {
        replace(.items) {
            do {
                var next: ContinuousClock.Instant?
                var previous: Value?
                let changes = ValueObservation.tracking(region: DatabaseRegion.fullDatabase) { _ in true }
                for try await _ in changes.values(in: source, bufferingPolicy: .bufferingNewest(1)) {
                    if let next { try await wait(next) }
                    try Task.checkCancellation()
                    InteractionStage.record?(.invalidated)
                    let (start, value, changed) = try await source.read { [previous] db in
                        try Task.checkCancellation()
                        let start = ContinuousClock.now
                        let value = try fetch(db)
                        return (start, value, value != previous)
                    }
                    guard !Task.isCancelled else { return }
                    next = start + .seconds(1)
                    if changed {
                        previous = value
                        await onChange(value)
                    }
                }
            } catch {
                if !Task.isCancelled { onError(error) }
            }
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
