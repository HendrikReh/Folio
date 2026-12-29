import Foundation
import GRDB

/// What the catalog knows of photos by their content, wherever their files are and whatever
/// they are called. An import that copies asks this, so a card can be read twice.
///
/// The hash covers the size, the first and the last MB of a file, as everywhere in the
/// catalog. It does not notice damage in between.
public struct KnownContent: Sendable {
    public enum Kind: Sendable {
        case inCatalog
        /// Only among the photos the user excluded.
        case excluded
    }

    private var kinds: [String: Kind] = [:]
    private var sizes: Set<Int64> = []

    /// Photos whose file is on one of `volumes` do not count as in the catalog: on a memory
    /// card that is about to be emptied they are not safe.
    public static func fetch(_ db: Database, besides volumes: Set<String> = []) throws -> KnownContent {
        var known = KnownContent()
        let excluded = try Row.fetchCursor(db, sql: "SELECT size, partialHash FROM excludedFile")
        while let row = try excluded.next() {
            known.sizes.insert(row[0])
            known.kinds[row[1]] = .excluded
        }
        let files = try Row.fetchCursor(
            db, sql: """
                SELECT file.size, file.partialHash, volume.uuid FROM file
                JOIN asset ON asset.fileId = file.id
                JOIN folder ON folder.id = file.folderId
                JOIN volume ON volume.id = folder.volumeId
                """)
        while let row = try files.next() {
            if volumes.contains(row[2]) { continue }
            known.sizes.insert(row[0])
            known.kinds[row[1]] = .inCatalog
        }
        return known
    }

    /// False if no photo has this size, which spares reading the file.
    public func mayHold(size: Int64) -> Bool { sizes.contains(size) }

    public func kind(ofHash hash: String) -> Kind? { kinds[hash] }
}
