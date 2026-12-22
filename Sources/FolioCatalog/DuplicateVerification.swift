import CryptoKit
import FolioCore
import Foundation
import GRDB

extension Duplicates {
    public struct Result: Sendable {
        public let rejected: Int
        public let review: [String]
    }

    private struct Candidate: Equatable, Sendable {
        let file: AssetFile
        let people: Set<NamedFace>
        let color: PhotoColor
    }

    private static func groups(_ db: Database) throws -> [String: [Candidate]] {
        let rows = try Row.fetchAll(db, sql: """
            SELECT asset.id, file.partialHash, asset.colorLabel FROM asset
            JOIN file ON file.id = asset.fileId WHERE \(condition)
            """)
        let hashes = Dictionary(uniqueKeysWithValues: rows.map { ($0[0] as Int64, ($0[1] as String, $0[2] as PhotoColor)) })
        let files = try AssetFile.fetch(db, assetIds: Array(hashes.keys))
        var groups: [String: [Candidate]] = [:]
        for file in files.sorted(by: { $0.id < $1.id }) {
            let faces = try NamedFace.fetch(db, assetId: file.id)
            if let (hash, color) = hashes[file.id] {
                groups[hash, default: []].append(Candidate(file: file, people: Set(faces), color: color))
            }
        }
        return groups
    }

    /// `volumeRoot` is there for the tests.
    public static func rejectVerified(
        in catalog: Catalog,
        volumeRoot: @escaping @Sendable (String) -> URL? = { VolumeLocator.rootURL(forVolumeUUID: $0) }
    ) async throws -> Result {
        let snapshot = try await catalog.dbPool.read { db in try groups(db) }
        // Never hold a SQLite transaction open while reading originals.
        var verified = Set<String>()
        var review: [String] = []
        var roots = VolumeRoots(locate: volumeRoot)
        for (hash, group) in snapshot {
            try Task.checkCancellation()
            guard let first = group.first else { continue }
            let label = group.map { $0.file.relativePath }.joined(separator: ", ")
            guard group.allSatisfy({
                $0.file.title == first.file.title && $0.file.caption == first.file.caption
                    && $0.file.settingsJSON == first.file.settingsJSON && $0.people == first.people && $0.color == first.color
            }) else {
                review.append(L10n.text("Abweichende Texte, Entwicklung, Personen oder Farbmarkierungen", en: "Different captions, edits, people or color labels") + " — " + label)
                continue
            }
            do {
                var digests = Set<SHA256.Digest>()
                for candidate in group {
                    let file = candidate.file
                    guard let root = roots.root(for: file.volumeUUID) else { throw CocoaError(.fileReadNoSuchFile) }
                    let url = root.appending(path: file.relativePath, directoryHint: .notDirectory)
                    let digest = try await PictureWork.run { try digestOfOriginal(url) }
                    digests.insert(digest)
                    if digests.count > 1 { break }
                }
                if digests.count == 1 { verified.insert(hash) }
                else { review.append(L10n.text("Dateiinhalte verschieden", en: "Different file contents") + " — " + label) }
            } catch {
                review.append(error.localizedDescription + " — " + label)
            }
        }
        let accepted = verified
        let skipped = review
        return try await catalog.dbPool.write { db in
            let current = try groups(db)
            let unchanged = accepted.filter { current[$0] == snapshot[$0] }
            var review = skipped
            for hash in accepted.subtracting(unchanged) {
                let paths = snapshot[hash, default: []].map { $0.file.relativePath }
                review.append(L10n.text("Inzwischen geändert", en: "Changed during verification") + " — " + paths.joined(separator: ", "))
            }
            return try Result(rejected: rejectSurplus(db, verified: unchanged), review: review.sorted())
        }
    }

    private static func digestOfOriginal(_ url: URL) throws -> SHA256.Digest {
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        var hash = SHA256()
        while let chunk = try input.read(upToCount: 1 << 20), !chunk.isEmpty { hash.update(data: chunk) }
        return hash.finalize()
    }
}
