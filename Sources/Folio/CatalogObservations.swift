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

    func replace(_ key: Key, run: @escaping @MainActor () async -> Void) {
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
