import FolioCatalog
import FolioCore
import Foundation

/// Counters reported while previews are made.
public struct PreviewProgress: BatchResult, Sendable, Equatable {
    /// Why a run ended before its list was empty.
    public enum Stop: Sendable, Equatable {
        /// The run wrote as many standard previews as the cache may hold.
        case limitReached
        /// The volume of the catalog is nearly full.
        case diskFull
    }

    /// How many photos were on the list.
    public var total = 0
    /// Photos that got the preview asked for.
    public var created = 0
    /// Photos that had it already.
    public var existing = 0
    /// The volume is not connected. These stay on the list.
    public var offline = 0
    /// Previews that could not be made.
    public var errors = BatchErrors()
    public var stop: Stop?
    /// Photos taken off the list unserved because the run stopped.
    public var dropped = 0
    public var isFinished = false

    public init() {}

    public var done: Int { created + existing + offline + failed }
    public var fraction: Double { total > 0 ? min(1, Double(done) / Double(total)) : 0 }

    public var summary: String {
        guard isFinished else {
            return L10n.text(
                "Erstelle Vorschauen … \(done) von \(total)", en: "Making previews … \(done) of \(total)")
        }
        var parts: [String] = []
        // "Made for 0 photos" only if there is nothing else to say.
        if created > 0 || done == 0 {
            parts.append(
                L10n.text(
                    created == 1 ? "Vorschau für 1 Foto erstellt" : "Vorschauen für \(created) Fotos erstellt",
                    en: created == 1 ? "Preview made for 1 photo" : "Previews made for \(created) photos"))
        }
        if existing > 0 {
            parts.append(
                L10n.text(
                    existing == 1 ? "1 Vorschau schon vorhanden" : "\(existing) Vorschauen schon vorhanden",
                    en: existing == 1 ? "1 preview there already" : "\(existing) previews there already"))
        }
        if offline > 0 {
            parts.append(
                L10n.text(
                    "\(offline) warten, Laufwerk nicht angeschlossen",
                    en: "\(offline) waiting, volume not connected"))
        }
        if let errors = errors.text { parts.append(errors) }
        switch stop {
        case .limitReached:
            parts.append(
                L10n.text(
                    "Obergrenze für Standard-Vorschauen erreicht, \(dropped) Fotos ohne Vorschau",
                    en: "limit for standard previews reached, \(dropped) photos without a preview"))
        case .diskFull:
            parts.append(
                L10n.text(
                    "zu wenig freier Speicherplatz, \(dropped) Fotos ohne Vorschau",
                    en: "not enough free disk space, \(dropped) photos without a preview"))
        case nil:
            break
        }
        return parts.joined(separator: " · ")
    }
}

/// Makes standard and full-size previews: the second pass of an import, and whatever
/// the user asks for later. It works off the catalog's `PreviewRequest` list and takes
/// each photo off it when it is dealt with, so a run that is cancelled or cut short by
/// quitting goes on where it stopped the next time. Originals are only read.
public struct PreviewGenerator: Sendable {
    public let catalog: Catalog
    /// How many originals are decoded at once. A full-size decode of a 50 MP image
    /// takes 200 MB, so this stays small.
    public var concurrency = PictureWork.backgroundLimit
    /// The most bytes of standard previews one run writes: what the cache may hold.
    /// Anything beyond would push out what the run itself just made.
    public var standardByteLimit: Int64?
    /// A run stops when the catalog's volume has less than this left.
    public var minimumFreeBytes: Int64 = 5 << 30

    private let volumeRoot: @Sendable (String) -> URL?
    private let freeBytes: @Sendable (URL) -> Int64?

    /// `volumeRoot` and `freeBytes` are there for the tests.
    public init(
        catalog: Catalog,
        volumeRoot: @escaping @Sendable (String) -> URL? = { VolumeLocator.rootURL(forVolumeUUID: $0) },
        freeBytes: @escaping @Sendable (URL) -> Int64? = { url in
            (try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
                .volumeAvailableCapacityForImportantUsage
        }
    ) {
        self.catalog = catalog
        self.volumeRoot = volumeRoot
        self.freeBytes = freeBytes
    }

    /// Works off the list of requested previews. Photos on a volume that is not
    /// connected stay on the list for a later run.
    public func run(
        progress report: @escaping @Sendable (PreviewProgress) -> Void = { _ in }
    ) async throws -> PreviewProgress {
        var progress = PreviewProgress()
        progress.total = try await catalog.dbPool.read { db in try PreviewRequest.count(db) }
        report(progress)

        let previews = catalog.previews
        var roots = VolumeRoots(locate: volumeRoot)
        var cursor: Int64 = 0
        var standardBytes: Int64 = 0

        while progress.stop == nil {
            try Task.checkCancellation()
            if let free = freeBytes(catalog.url), free < minimumFreeBytes {
                progress.stop = .diskFull
                break
            }
            let after = cursor
            let batch = try await catalog.dbPool.read { db in
                try PreviewRequest.next(db, after: after, limit: concurrency * 4)
            }
            guard let last = batch.last else { break }
            cursor = last.assetId

            var work: [(request: PreviewRequest, root: URL)] = []
            for request in batch {
                if let root = roots.root(for: request.volumeUUID) {
                    work.append((request, root))
                } else {
                    progress.offline += 1
                }
            }

            let outcomes = try await PictureWork.map(work, limit: concurrency) { item in
                Self.make(item.request, root: item.root, previews: previews)
            }
            for outcome in outcomes {
                switch outcome {
                case .created(let bytes):
                    progress.created += 1
                    standardBytes += bytes
                case .existing:
                    progress.existing += 1
                case .failed(let message):
                    progress.errors.add(message)
                }
            }
            // A photo that failed leaves the list too: it would fail again every time.
            let dealtWith = work.map(\.request.assetId)
            let waiting = try await catalog.dbPool.write { db in
                try PreviewRequest.remove(db, assetIds: dealtWith)
                return try PreviewRequest.count(db)
            }
            // The list can grow while it is worked off.
            progress.total = max(progress.total, progress.done - progress.offline + waiting)
            if let limit = standardByteLimit, standardBytes >= limit {
                progress.stop = .limitReached
            }
            report(progress)
        }

        if progress.stop != nil {
            // What is left cannot be made now. Left on the list it would start the
            // same run again at every launch.
            progress.dropped = try await catalog.dbPool.write { db in try PreviewRequest.removeAll(db) }
        }
        progress.isFinished = true
        report(progress)
        return progress
    }

    /// Makes the previews of a few photos right away if they are missing, without the
    /// list. The loupe uses this for the neighbours of the photo it shows.
    public func ensure(_ level: PreviewLevel, assetIds: [Int64]) async {
        let requests = try? await catalog.dbPool.read { db in
            try PreviewRequest.locate(db, assetIds: assetIds, level: level)
        }
        var roots = VolumeRoots(locate: volumeRoot)
        for request in requests ?? [] {
            guard !Task.isCancelled else { return }
            if level == .thumbnail {
                let root = roots.root(for: request.volumeUUID)
                let previews = catalog.previews
                await PictureWork.run { Self.repairThumbnail(request, root: root, previews: previews) }
                continue
            }
            // The other photos can lie on a volume that is connected.
            guard let root = roots.root(for: request.volumeUUID) else { continue }
            let previews = catalog.previews
            _ = await PictureWork.run { Self.make(request, root: root, previews: previews) }
        }
    }

    /// A restored catalog can have no edit row at all. Repair only visible
    /// thumbnails, from the original or the matching, unedited smart preview.
    private static func repairThumbnail(_ request: PreviewRequest, root: URL?, previews: PreviewStore) {
        // One that is there but damaged would leave its cell empty for good.
        guard PreviewRenderer.thumbnail(at: previews.thumbnailURL(for: request.uuid)) == nil else { return }
        let original = root?.appending(path: request.relativePath, directoryHint: .notDirectory)
        let source: (url: URL, isStandIn: Bool)
        if let original, FileManager.default.fileExists(atPath: original.path) {
            source = (original, false)
        } else if previews.hasSmart(for: request.uuid) {
            source = (previews.smartURL(for: request.uuid), true)
        } else { return }
        if let settings = request.settings {
            try? EditRenderer.writeDeveloped(uuid: request.uuid, settings: settings, from: source, previews: previews)
        } else if let reader = try? ImageReader(source.url) {
            try? ImageReader.writeThumbnail(from: reader.source, url: source.url, to: previews.thumbnailURL(for: request.uuid))
        }
    }

    private enum Outcome: Sendable {
        /// With the bytes of the standard preview, if one was written.
        case created(standardBytes: Int64)
        case existing
        case failed(String)
    }

    private static func make(_ request: PreviewRequest, root: URL, previews: PreviewStore) -> Outcome {
        let needsStandard = !previews.has(.standard, for: request.uuid)
        let needsFull = request.level == .full && !previews.has(.full, for: request.uuid)
        guard needsStandard || needsFull else { return .existing }

        let original = root.appending(path: request.relativePath, directoryHint: .notDirectory)
        guard FileManager.default.fileExists(atPath: original.path) else {
            return .failed(
                L10n.text(
                    "\(request.fileName): Original nicht gefunden", en: "\(request.fileName): original not found"))
        }
        do {
            let settings = request.settings
            try settings?.requireSupportedProcess()
            var standardBytes: Int64 = 0
            if needsStandard {
                guard let image = PreviewRenderer.render(original, level: .standard, settings: settings) else {
                    throw ImportError.unreadableImage(original)
                }
                let url = try PreviewRenderer.store(image, as: .standard, for: request.uuid, in: previews)
                standardBytes = Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            }
            if needsFull {
                guard let image = PreviewRenderer.render(original, level: .full, settings: settings) else {
                    throw ImportError.unreadableImage(original)
                }
                try PreviewRenderer.store(image, as: .full, for: request.uuid, in: previews)
            }
            return .created(standardBytes: standardBytes)
        } catch {
            return .failed(error.localizedDescription)
        }
    }
}
