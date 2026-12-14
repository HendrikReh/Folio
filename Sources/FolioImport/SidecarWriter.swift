import FolioCatalog
import FolioCore
import Foundation

public struct SidecarWriteResult: Sendable, Equatable {
    public var written = 0
    /// Photos on volumes that are not connected. They stay on the list.
    public var offline = 0
    public var failed = 0
    public var failures: [String] = []

    public init() {}

    public var summary: String {
        var parts = [
            L10n.text(
                written == 1 ? "1 Sidecar geschrieben" : "\(written) Sidecars geschrieben",
                en: written == 1 ? "1 sidecar written" : "\(written) sidecars written")
        ]
        if offline > 0 {
            parts.append(
                L10n.text(
                    "\(offline) warten, Laufwerk nicht angeschlossen", en: "\(offline) waiting, volume not connected"))
        }
        if failed > 0 {
            parts.append(L10n.text("\(failed) Fehler", en: failed == 1 ? "1 error" : "\(failed) errors"))
        }
        return parts.joined(separator: " · ")
    }
}

/// Brings the XMP sidecars up to date: works off `SidecarQueue` and writes each
/// photo's rating, flag, keywords and develop settings into the XMP file next to its
/// original. It does nothing unless the user switched sidecars on. Originals are
/// never touched, what else a sidecar holds stays, and a photo without anything to
/// say gets no sidecar.
public struct SidecarWriter: Sendable {
    public let catalog: Catalog
    private let volumeRoot: @Sendable (String) -> URL?

    public init(
        catalog: Catalog,
        volumeRoot: @escaping @Sendable (String) -> URL? = { VolumeLocator.rootURL(forVolumeUUID: $0) }
    ) {
        self.catalog = catalog
        self.volumeRoot = volumeRoot
    }

    public func run() async throws -> SidecarWriteResult {
        var result = SidecarWriteResult()
        guard try await catalog.dbPool.read({ db in try SidecarQueue.isEnabled(db) }) else { return result }
        var roots: [String: URL?] = [:]
        var cursor: Int64 = 0

        while true {
            try Task.checkCancellation()
            let after = cursor
            let batch = try await catalog.dbPool.read { db in try SidecarQueue.next(db, after: after, limit: 100) }
            guard let last = batch.last else { break }
            cursor = last.file.assetId
            var done: [Int64] = []

            for content in batch {
                let file = content.file
                let root: URL?
                if let known = roots[file.volumeUUID] {
                    root = known
                } else {
                    root = volumeRoot(file.volumeUUID)
                    roots[file.volumeUUID] = .some(root)
                }
                guard let root else {
                    result.offline += 1
                    continue
                }
                done.append(file.assetId)
                let original = root.appending(path: file.relativePath, directoryHint: .notDirectory)
                // No sidecar for a file that is gone.
                guard FileManager.default.fileExists(atPath: original.path) else { continue }
                let url = Sidecar.writeURL(for: original)
                let isEmpty =
                    file.rating == 0 && file.flag == .unflagged && content.keywords.isEmpty && file.settingsJSON == nil
                if isEmpty, !FileManager.default.fileExists(atPath: url.path) { continue }
                do {
                    try Sidecar.write(
                        rating: file.rating, flag: file.flag.rawValue, keywords: content.keywords,
                        developJSON: file.settingsJSON, to: url)
                    result.written += 1
                } catch {
                    result.failed += 1
                    if result.failures.count < 50 { result.failures.append(error.localizedDescription) }
                }
            }
            let finished = done
            try await catalog.dbPool.write { db in try SidecarQueue.done(db, assetIds: finished) }
        }
        return result
    }
}
