import Foundation
import Synchronization

/// Keeps the colour tables used last. Every render asks for the tables of all its masks,
/// so while one slider moves and makes a new table each time, the others stay in use and
/// are kept.
final class TableCache<Key: Equatable & Sendable>: Sendable {
    private let byteLimit: Int
    /// The table used last comes first.
    private let entries = Mutex<[(key: Key, table: Data)]>([])

    init(byteLimit: Int) {
        self.byteLimit = byteLimit
    }

    /// Builds a missing table outside the lock, so a batch export cannot hold up the
    /// loupe. Two renders that miss the same table at once both build it.
    func table(for key: Key, build: () -> Data) -> Data {
        if let known = entries.withLock({ Self.use(key, in: &$0) }) { return known }
        let table = build()
        return entries.withLock { entries in
            if let known = Self.use(key, in: &entries) { return known }
            entries.insert((key, table), at: 0)
            var bytes = entries.reduce(0) { $0 + $1.table.count }
            while bytes > byteLimit, entries.count > 1 {
                bytes -= entries.removeLast().table.count
            }
            return table
        }
    }

    private static func use(_ key: Key, in entries: inout [(key: Key, table: Data)]) -> Data? {
        guard let index = entries.firstIndex(where: { $0.key == key }) else { return nil }
        let entry = entries.remove(at: index)
        entries.insert(entry, at: 0)
        return entry.table
    }
}
