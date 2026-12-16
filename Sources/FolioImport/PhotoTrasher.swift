import FolioCatalog
import FolioCore
import Foundation

/// What became of the photos handed to `PhotoTrasher`.
public struct TrashResult: Sendable, Equatable {
    /// How many photos there were to deal with.
    public var total = 0
    /// Originals moved to the Trash and taken out of the catalog.
    public var trashed = 0
    /// The original was gone already. Taken out of the catalog.
    public var missing = 0
    /// The volume is not connected. Left in the catalog, still rejected.
    public var offline = 0
    /// The original could not be moved. Left in the catalog, still rejected.
    public var failed = 0
    public var failedSidecars = 0
    /// Why originals could not be moved, at most `maxFailures` messages.
    public var failures: [String] = []

    static let maxFailures = 20

    public init() {}

    public var done: Int { trashed + missing + offline + failed }
    public var fraction: Double { total > 0 ? Double(done) / Double(total) : 0 }
    public var isFinished: Bool { done >= total }

    public var summary: String {
        guard isFinished else {
            return L10n.text(
                "Lege Fotos in den Papierkorb … \(done) von \(total)",
                en: "Moving photos to the Trash … \(done) of \(total)")
        }
        var parts = [
            L10n.text(
                trashed == 1 ? "1 Foto in den Papierkorb gelegt" : "\(trashed) Fotos in den Papierkorb gelegt",
                en: trashed == 1 ? "1 photo moved to the Trash" : "\(trashed) photos moved to the Trash")
        ]
        if missing > 0 {
            parts.append(
                L10n.text(
                    "\(missing) fehlten schon und sind aus dem Katalog entfernt",
                    en: "\(missing) already gone and removed from the catalog"))
        }
        if offline > 0 {
            parts.append(
                L10n.text(
                    "\(offline) übersprungen, Laufwerk nicht angeschlossen",
                    en: "\(offline) skipped, volume not connected"))
        }
        if failedSidecars > 0 {
            parts.append(L10n.text("\(failedSidecars) Sidecars nicht verschoben",
                                   en: "\(failedSidecars) sidecars not moved"))
        }
        if failed > 0 {
            parts.append(
                L10n.text(
                    "\(failed) nicht verschoben", en: "\(failed) not moved"))
        }
        return parts.joined(separator: " · ")
    }
}

/// Moves the originals of rejected photos to the macOS Trash and takes the photos out
/// of the catalog, with their previews. This is the one place where Folio touches an original, and only on
/// the user's explicit word. Nothing is deleted for good: the Finder can put the files
/// back, though the catalog only gets them back by importing the folder again.
public struct PhotoTrasher: Sendable {
    private let catalog: Catalog
    private let moveToTrash: @Sendable (URL) throws -> Void
    var checkFile: @Sendable (URL) throws -> UInt64? = { url in
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular else {
            throw CocoaError(.fileReadUnknown)
        }
        return (attributes[.systemFileNumber] as? NSNumber)?.uint64Value
    }
    private let volumeRoot: @Sendable (String) -> URL?

    /// `moveToTrash` and `volumeRoot` are there for the tests, which must not fill the
    /// real Trash.
    public init(
        catalog: Catalog,
        moveToTrash: @escaping @Sendable (URL) throws -> Void = { url in
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
        },
        volumeRoot: @escaping @Sendable (String) -> URL? = { VolumeLocator.rootURL(forVolumeUUID: $0) }
    ) {
        self.catalog = catalog
        self.moveToTrash = moveToTrash
        self.volumeRoot = volumeRoot
    }

    /// Deals with those of the given photos that are flagged as rejected; any other is
    /// left alone. A sidecar goes to the Trash together with its photo.
    public func trashRejected(
        assetIds: [Int64],
        progress: @escaping @Sendable (TrashResult) -> Void = { _ in }
    ) async throws -> TrashResult {
        let locations = try await catalog.dbPool.read { db in
            try PhotoLocation.fetchRejected(db, assetIds: assetIds)
        }
        var result = TrashResult()
        result.total = locations.count
        var roots: [String: URL?] = [:]

        // In batches, so the catalog never lags far behind what is in the Trash.
        var remaining = locations[...]
        while !remaining.isEmpty {
            let batch = remaining.prefix(100)
            remaining = remaining.dropFirst(batch.count)
            var gone: [PhotoLocation] = []

            for location in batch {
                let root: URL?
                if let known = roots[location.volumeUUID] {
                    root = known
                } else {
                    root = volumeRoot(location.volumeUUID)
                    roots[location.volumeUUID] = .some(root)
                }
                guard let root else {
                    result.offline += 1
                    continue
                }
                let url = root.appending(path: location.relativePath, directoryHint: .notDirectory)
                let sidecars = Sidecar.candidates(for: url)
                do {
                    do {
                        _ = try checkFile(url)
                    } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
                        // A cached mount point may have disappeared in the meantime.
                        guard volumeRoot(location.volumeUUID) == root else {
                            result.offline += 1
                            continue
                        }
                        result.missing += 1
                        gone.append(location)
                        continue
                    }
                    try moveToTrash(url)
                    result.trashed += 1
                    gone.append(location)
                } catch {
                    result.failed += 1
                    if result.failures.count < TrashResult.maxFailures {
                        result.failures.append("\(location.fileName): \(error.localizedDescription)")
                    }
                    continue
                }
                // On a file system that ignores case, both spellings name one file.
                var attempted = Set<UInt64>()
                for sidecar in sidecars {
                    do {
                        if let number = try checkFile(sidecar), !attempted.insert(number).inserted { continue }
                        try moveToTrash(sidecar)
                    } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
                        continue
                    } catch {
                        result.failedSidecars += 1
                        if result.failures.count < TrashResult.maxFailures {
                            result.failures.append("\(sidecar.lastPathComponent): \(error.localizedDescription)")
                        }
                    }
                }
            }

            let removed = gone
            try await catalog.dbPool.write { db in
                try Asset.remove(db, assetIds: removed.map(\.assetId))
            }
            for location in removed {
                catalog.previews.remove(for: location.uuid)
                catalog.previews.removeSmart(for: location.uuid)
            }
            progress(result)
        }
        return result
    }
}
