extension [Int64] {
    /// SQLite takes a limited number of bound values per statement: 32,766 unless built
    /// otherwise. A chunk leaves room for a statement that binds its ids more than once.
    static var chunkSize: Int { 5_000 }

    /// Calls `body` with these ids in chunks one statement can bind, in their order.
    /// Without ids it is not called at all.
    func forEachChunk(_ body: ([Int64]) throws -> Void) rethrows {
        var remaining = self[...]
        while !remaining.isEmpty {
            let chunk = Array(remaining.prefix(Self.chunkSize))
            remaining = remaining.dropFirst(chunk.count)
            try body(chunk)
        }
    }
}
