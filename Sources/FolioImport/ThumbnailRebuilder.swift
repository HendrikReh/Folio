import FolioCatalog
import FolioCore
import FolioRender
import Foundation

/// What a run of `ThumbnailRebuilder` did, and how far it is while it runs.
public struct ThumbnailRebuildResult: Sendable, Equatable {
    /// How many photos the run was asked for.
    public var total = 0
    /// Photos that got a new thumbnail.
    public var rebuilt = 0
    /// Photos on volumes that are not connected. Their thumbnails stay as they are.
    public var offline = 0
    /// Photos whose thumbnail could not be made. The old one stays.
    public var failed = 0
    /// Why, at most `maxFailures` messages.
    public var failures: [String] = []
    public var isFinished = false

    static let maxFailures = 50

    public init() {}

    public var done: Int { rebuilt + offline + failed }
    public var fraction: Double { total > 0 ? min(1, Double(done) / Double(total)) : 0 }

    public var summary: String {
        guard isFinished else {
            return L10n.text(
                "Erstelle Miniaturen neu … \(done) von \(total)", en: "Making thumbnails again … \(done) of \(total)")
        }
        var parts: [String] = []
        // "Made for 0 photos" only if there is nothing else to say.
        if rebuilt > 0 || done == 0 {
            parts.append(
                L10n.text(
                    rebuilt == 1 ? "Miniatur für 1 Foto neu erstellt" : "Miniaturen für \(rebuilt) Fotos neu erstellt",
                    en: rebuilt == 1 ? "Thumbnail made again for 1 photo" : "Thumbnails made again for \(rebuilt) photos"))
        }
        if offline > 0 {
            parts.append(
                L10n.text(
                    "\(offline) übersprungen, Laufwerk nicht angeschlossen",
                    en: "\(offline) skipped, volume not connected"))
        }
        if failed > 0 {
            parts.append(L10n.text("\(failed) Fehler", en: failed == 1 ? "1 error" : "\(failed) errors"))
        }
        return parts.joined(separator: " · ")
    }
}

/// Makes the thumbnails of photos again from their originals, although the files did
/// not change: an import skips those, and nothing that clears the preview cache
/// touches thumbnails. It is for thumbnails an earlier version wrote wrongly, such as
/// the squeezed ones 0.6.0 made of Sony RAWs, or that were lost or damaged.
///
/// A photo as it came gets the thumbnail an import writes. A developed photo gets
/// the one `EditRenderer` writes, and its standard preview with it, since both come
/// from one render. A photo on a volume that is not connected is skipped and keeps
/// what it has, and so does one whose thumbnail cannot be made. Originals are only
/// read.
///
/// Repair a wrong Canon orientation or dimensions taken from a small DNG's
/// thumbnail. Previews made with the old geometry are no longer usable.
public struct ThumbnailRebuilder: Sendable {
    public let catalog: Catalog
    /// How many originals are decoded at once. A developed RAW takes a full render.
    public var concurrency = min(4, max(2, ProcessInfo.processInfo.activeProcessorCount / 2))

    private let volumeRoot: @Sendable (String) -> URL?

    /// `volumeRoot` is there for the tests.
    public init(
        catalog: Catalog,
        volumeRoot: @escaping @Sendable (String) -> URL? = { VolumeLocator.rootURL(forVolumeUUID: $0) }
    ) {
        self.catalog = catalog
        self.volumeRoot = volumeRoot
    }

    public func run(
        assetIds: [Int64],
        progress report: @escaping @Sendable (ThumbnailRebuildResult) -> Void = { _ in }
    ) async throws -> ThumbnailRebuildResult {
        var result = ThumbnailRebuildResult()
        result.total = assetIds.count
        report(result)

        let previews = catalog.previews
        var roots: [String: URL?] = [:]
        let batchSize = max(1, concurrency) * 4

        for start in stride(from: 0, to: assetIds.count, by: batchSize) {
            try Task.checkCancellation()
            let chunk = Array(assetIds[start..<min(start + batchSize, assetIds.count)])
            let files = try await catalog.dbPool.read { db in try AssetFile.fetch(db, assetIds: chunk) }
            // A photo that left the catalog meanwhile is nothing to do.
            result.total -= chunk.count - files.count

            var work: [(file: AssetFile, root: URL)] = []
            for file in files {
                let root: URL?
                if let known = roots[file.volumeUUID] {
                    root = known
                } else {
                    root = volumeRoot(file.volumeUUID)
                    roots[file.volumeUUID] = .some(root)
                }
                if let root {
                    work.append((file, root))
                } else {
                    result.offline += 1
                }
            }

            // A whole batch can be offline or have left the catalog. Report its
            // counts without creating an empty decoder task group.
            guard !work.isEmpty else {
                report(result)
                continue
            }
            let outcomes = await rebuild(work, previews: previews)
            var rebuilt: [Int64] = []
            var corrections: [(file: AssetFile, outcome: Outcome)] = []
            for (item, outcome) in zip(work, outcomes) {
                if let failure = outcome.failure {
                    result.failed += 1
                    if result.failures.count < ThumbnailRebuildResult.maxFailures { result.failures.append(failure) }
                } else {
                    result.rebuilt += 1
                    rebuilt.append(item.file.assetId)
                    if outcome.orientation != nil || outcome.size != nil {
                        corrections.append((item.file, outcome))
                    }
                }
            }
            if !rebuilt.isEmpty {
                // The analysis looked at the thumbnail as it was.
                let ids = rebuilt
                let noted = corrections
                let corrected = try await catalog.dbPool.write { db in
                    try PhotoAnalysis.forget(db, assetIds: ids)
                    return try noted.filter { file, outcome in
                        let orientation = outcome.orientation ?? file.orientation
                        let width = outcome.size?.width ?? file.width
                        let height = outcome.size?.height ?? file.height
                        guard orientation != file.orientation || width != file.width || height != file.height else {
                            return false
                        }
                        // A concurrent import may already have changed the geometry.
                        try db.execute(
                            sql: """
                                UPDATE asset SET orientation = ?, width = ?, height = ?
                                WHERE id = ? AND uuid = ? AND orientation = ? AND width IS ? AND height IS ?
                                """,
                            arguments: [orientation, width, height, file.assetId, file.uuid,
                                        file.orientation, file.width, file.height])
                        return db.changesCount > 0
                    }
                }
                for (file, _) in corrected {
                    // The standard preview of a developed photo was just made with the thumbnail.
                    previews.remove(file.settings.isNeutral ? [.standard, .full] : [.full], for: file.uuid)
                    previews.removeSmart(for: file.uuid)
                }
            }
            report(result)
        }

        result.isFinished = true
        report(result)
        return result
    }

    private struct Outcome: Sendable {
        /// Why the thumbnail could not be made, nil if it was.
        var failure: String?
        /// The orientation the camera noted, if the file's tag does not give it.
        var orientation: Int?
        var size: (width: Int, height: Int)?
    }

    /// Makes the thumbnails of one batch, a few at a time. The answer has one entry per
    /// photo, in the order of the batch.
    private func rebuild(_ work: [(file: AssetFile, root: URL)], previews: PreviewStore) async -> [Outcome] {
        await withTaskGroup(of: (Int, Outcome).self) { group in
            var outcomes = [Outcome](repeating: Outcome(), count: work.count)
            var next = 0
            func addNext() {
                guard next < work.count else { return }
                let index = next
                let item = work[index]
                next += 1
                group.addTask {
                    await PictureWork.run {
                        let original = item.root.appending(path: item.file.relativePath, directoryHint: .notDirectory)
                        let failure = Self.rebuild(item.file, root: item.root, previews: previews)
                        if let failure { return (index, Outcome(failure: failure)) }
                        let orientation = CameraOrientation.read(from: original).map { Int($0.rawValue) }
                        let small = max(item.file.width ?? 0, item.file.height ?? 0) <= LinearDNG.thumbnailLongEdge
                        let size = small ? ImageReader.recoveredDNGSize(original) : nil
                        return (index, Outcome(orientation: orientation, size: size))
                    }
                }
            }
            for _ in 0..<min(work.count, max(1, concurrency)) { addNext() }
            for await (index, outcome) in group {
                outcomes[index] = outcome
                addNext()
            }
            return outcomes
        }
    }

    /// Writes the thumbnail of one photo. Nil if that worked, else why not.
    static func rebuild(_ file: AssetFile, root: URL, previews: PreviewStore) -> String? {
        let original = root.appending(path: file.relativePath, directoryHint: .notDirectory)
        guard FileManager.default.fileExists(atPath: original.path) else {
            return L10n.text("\(file.fileName): Original nicht gefunden", en: "\(file.fileName): original not found")
        }
        do {
            let settings = file.settings
            if settings.isNeutral {
                let source = try ImageReader(original).source
                try ImageReader.writeThumbnail(
                    from: source, url: original, to: previews.thumbnailURL(for: file.uuid), maxPixelSize: 320)
            } else {
                try EditRenderer.writeDeveloped(
                    uuid: file.uuid, settings: settings, from: (original, false), previews: previews)
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
