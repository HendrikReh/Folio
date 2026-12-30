import Foundation
import GRDB

/// A snapshot for copy import. A partial hash only narrows the search. The caller
/// must compare the files after releasing the database reader.
public struct KnownContent: Sendable {
    public struct Candidate: LocatedFile, Sendable {
        public let volumeUUID: String
        public let folderPath: String
        public let fileName: String
    }

    private var matches: [String: [Candidate]] = [:]
    private var excluded = Set<String>()
    private var sizes = Set<Int64>()
    public private(set) var volumeUUIDs = Set<String>()

    /// Keep locations only for sizes in this selection. A photo on a card that
    /// may be emptied cannot serve as the archived copy.
    public static func fetch(_ db: Database, sizes: Set<Int64>, besides cards: Set<String>) throws -> KnownContent {
        var known = KnownContent()
        let excluded = try Row.fetchCursor(db, sql: "SELECT size, partialHash FROM excludedFile")
        while let row = try excluded.next() {
            let size: Int64 = row[0]
            guard sizes.contains(size) else { continue }
            known.sizes.insert(size)
            known.excluded.insert(row[1])
        }
        let files = try Row.fetchCursor(
            db, sql: """
                SELECT file.size, file.partialHash, \(FileLocation.columns)
                FROM asset \(FileLocation.joins)
                """)
        while let row = try files.next() {
            let size: Int64 = row[0]
            guard sizes.contains(size) else { continue }
            let volume: String = row[2]
            guard !cards.contains(volume) else { continue }
            known.sizes.insert(size)
            known.volumeUUIDs.insert(volume)
            known.matches[row[1], default: []].append(
                Candidate(volumeUUID: volume, folderPath: row[3], fileName: row[4]))
        }
        return known
    }

    public func mayHold(size: Int64) -> Bool { sizes.contains(size) }
    public func candidates(for hash: String) -> [Candidate] { matches[hash] ?? [] }
    public func isExcluded(_ hash: String) -> Bool { excluded.contains(hash) }
}
