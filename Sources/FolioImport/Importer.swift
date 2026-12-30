import FolioCatalog
import FolioCore
import FolioRender
import Foundation
import GRDB
import ImageIO

/// Counters reported while an import runs.
public struct ImportProgress: BatchResult, Sendable, Equatable {
    /// Why an import that copies ended before it was through.
    public enum Stop: Sendable, Equatable {
        case cancelled
        case failed(String)

        public var text: String {
            switch self {
            case .cancelled: L10n.text("abgebrochen", en: "cancelled")
            case .failed(let reason): reason
            }
        }
    }

    public var discovered = 0
    public var imported = 0
    public var updated = 0
    public var skipped = 0
    /// Left out because the user excluded them from the catalog, see `ExcludedFile`.
    public var excluded = 0
    /// Excluded photos that could not come back because their volume is not connected.
    public var offline = 0
    /// Results of a RAW developer that were stacked on their RAW.
    public var stacked = 0
    /// Files that came in although they are damaged, see `OriginalCheck`.
    public var damaged = BatchErrors()
    /// Results that fit several RAWs equally well.
    public var ambiguous: [String] = []
    public var errors = BatchErrors()
    public var isScanning = true
    /// Photos copied to the destination and compared with their source.
    public var copied = 0
    /// Not copied because the catalog has a photo of the same content.
    public var known = 0
    var copyChecks: [ImportCandidates.CopyCheck: Int] = [:]
    /// How many photos are through the copying, whatever came of it, while that goes on.
    public var copying: Int?
    public var stop: Stop?

    public init() {}

    public var done: Int { copying ?? (imported + updated + skipped + known + excluded + failed) }

    public var fraction: Double {
        discovered == 0 ? 0 : Double(done) / Double(discovered)
    }

    public var summary: String {
        if isScanning {
            return L10n.text(
                "Suche Dateien … \(discovered) gefunden", en: "Looking for files … \(discovered) found")
        }
        var parts = [
            copying == nil
                ? L10n.text("\(done) von \(discovered)", en: "\(done) of \(discovered)")
                : L10n.text("Kopiere \(done) von \(discovered)", en: "Copying \(done) of \(discovered)"),
            L10n.text("\(imported) neu", en: "\(imported) new"),
        ]
        if copied > 0, copying == nil { parts.append(L10n.text("\(copied) kopiert", en: "\(copied) copied")) }
        for check in ImportCandidates.CopyCheck.allCases {
            guard let count = copyChecks[check] else { continue }
            parts.append("\(check.title) (\(count.formatted(.number.locale(L10n.locale))))")
        }
        if updated > 0 { parts.append(L10n.text("\(updated) aktualisiert", en: "\(updated) updated")) }
        if skipped > 0 { parts.append(L10n.text("\(skipped) unverändert", en: "\(skipped) unchanged")) }
        if excluded > 0 {
            parts.append(L10n.text("\(excluded) ausgeschlossen", en: "\(excluded) excluded"))
        }
        if offline > 0 {
            parts.append(
                L10n.text(
                    "\(offline) übersprungen, Laufwerk nicht angeschlossen",
                    en: "\(offline) skipped, volume not connected"))
        }
        if stacked > 0 {
            parts.append(
                L10n.text(
                    stacked == 1 ? "1 auf sein RAW gestapelt" : "\(stacked) auf ihr RAW gestapelt",
                    en: stacked == 1 ? "1 stacked on its RAW" : "\(stacked) stacked on their RAWs"))
        }
        if !ambiguous.isEmpty {
            parts.append(
                L10n.text(
                    ambiguous.count == 1 ? "1 passt zu mehreren RAWs" : "\(ambiguous.count) passen zu mehreren RAWs",
                    en: ambiguous.count == 1 ? "1 fits several RAWs" : "\(ambiguous.count) fit several RAWs"))
        }
        if let damaged = damagedText { parts.append(damaged) }
        if let errors = errors.text { parts.append(errors) }
        if let stop { parts.append(stop.text) }
        return parts.joined(separator: " · ")
    }

    private var damagedText: String? {
        damaged.count == 0 ? nil : L10n.text("\(damaged.count) beschädigt", en: "\(damaged.count) damaged")
    }
}

/// Adds photos and folders to a catalog. The originals are only read: they stay where they
/// are, or `addCopies` puts copies of them into another folder and adds those.
///
/// Runs in one pass: metadata, partial hash, a check whether the file is complete and a
/// thumbnail from the embedded preview. A damaged file comes in all the same, marked as
/// such: what is left of it may be all there is. Unchanged files are skipped, so an
/// interrupted import can simply be started again. Photos the user excluded from the
/// catalog stay out, unless their files are chosen one by one. Larger previews are a second
/// pass that `PreviewGenerator` runs afterwards: the importer only puts the photos it read
/// on the list for it.
///
/// Results of a RAW developer among the photos end up stacked on their RAW, see
/// `ResultStacker`.
public struct Importer: Sendable {
    public let catalog: Catalog
    public var batchSize = 64
    /// How many files are read at once. No more than `PictureWork.backgroundLimit` of them
    /// are decoded at once.
    public var concurrency = PictureWork.readLimit
    /// The largest preview the photos read by this import should get. For anything
    /// above the thumbnail they go on the `PreviewRequest` list.
    public var previewLevel = PreviewLevel.thumbnail
    /// Brings excluded photos back when their folder is added.
    public var includesExcluded = false
    /// Keywords for every photo this import reads, as paths from the top, besides those
    /// from the files. Files that are skipped because they are unchanged do not get them.
    public var keywords: [[String]] = []
    var volumeRoot: @Sendable (String) -> URL? = { VolumeLocator.rootURL(forVolumeUUID: $0) }
    /// There for the tests.
    var writeThumbnail: @Sendable (CGImageSource, URL, URL) throws -> Void = {
        try ImageReader.writeThumbnail(from: $0, url: $1, to: $2)
    }
    /// See `PhotoCopier.written`.
    var copyWritten: @Sendable (URL) throws -> Void = { _ in }

    public init(catalog: Catalog) {
        self.catalog = catalog
    }

    @discardableResult
    public func addFolder(
        _ root: URL,
        progress report: @escaping @Sendable (ImportProgress) -> Void = { _ in }
    ) async throws -> ImportProgress {
        report(ImportProgress())
        let scanned = try Scanner.scan(root.standardizedFileURL)
        return try await add(scanned, chosen: [], stacksResults: true, progress: report)
    }

    /// Adds a selection that can contain both photos and folders. A photo selected itself is
    /// wanted, also when it was excluded before.
    @discardableResult
    public func addSelection(
        _ urls: [URL],
        progress report: @escaping @Sendable (ImportProgress) -> Void = { _ in }
    ) async throws -> ImportProgress {
        report(ImportProgress())
        let (scanned, chosen) = try Scanner.scan(selection: urls)
        return try await add(scanned, chosen: chosen, stacksResults: true, progress: report)
    }

    /// Brings the excluded photos back as far as their files can be reached. The others stay
    /// excluded, except where the file is gone from a connected volume.
    @discardableResult
    public func addExcluded(
        progress report: @escaping @Sendable (ImportProgress) -> Void = { _ in }
    ) async throws -> ImportProgress {
        report(ImportProgress())
        var roots = VolumeRoots(locate: volumeRoot)
        var scanned: [ScannedFile] = []
        var gone: [ExcludedFile] = []
        var offline = 0
        for file in try await catalog.dbPool.read(ExcludedFile.fetchAll) {
            try Task.checkCancellation()
            guard let root = roots.root(for: file.volumeUUID) else {
                offline += 1
                continue
            }
            let url = root.appending(path: file.relativePath, directoryHint: .notDirectory).standardizedFileURL
            if let found = Scanner.file(at: url) {
                scanned.append(found)
            } else if !FileManager.default.fileExists(atPath: url.path), volumeRoot(file.volumeUUID) == root {
                gone.append(file)
            }
        }
        let forgotten = gone
        if !forgotten.isEmpty {
            try await catalog.dbPool.write { db in
                for file in forgotten {
                    try ExcludedFile.forget(db, folderId: file.folderId, names: [file.fileName])
                }
            }
        }
        var result = try await add(
            scanned, chosen: Set(scanned.map(\.url.path)), stacksResults: true, progress: report)
        result.offline = offline
        report(result)
        return result
    }

    /// Adds single files, excluded ones too. A caller that knows more about them, e.g. which
    /// original they belong to, stacks results itself. Files of a type Folio does not read
    /// and files that are gone are left out.
    @discardableResult
    public func addFiles(
        _ urls: [URL],
        stacksResults: Bool = false,
        progress report: @escaping @Sendable (ImportProgress) -> Void = { _ in }
    ) async throws -> ImportProgress {
        let scanned = urls.compactMap { Scanner.file(at: $0.standardizedFileURL) }
        return try await add(
            scanned, chosen: Set(scanned.map(\.url.path)), stacksResults: stacksResults, progress: report)
    }

    /// Copies the photos in and below a folder and adds the copies, except photos the catalog
    /// knows by their content already.
    @discardableResult
    public func addCopies(
        ofFolder root: URL,
        to destination: CopyDestination,
        progress report: @escaping @Sendable (ImportProgress) -> Void = { _ in }
    ) async throws -> ImportProgress {
        if let problem = destination.problem(copying: [root], catalog: catalog.url) { throw problem }
        report(ImportProgress())
        let found = try await ImportCandidates.find([root], in: catalog).forCopying(in: catalog)
        let wanted = found.files.filter { $0.isSuggested || includesExcluded && $0.state == .excluded }
        var progress = ImportProgress()
        progress.known = found.files.count { $0.state == .inCatalog }
        for file in found.files {
            if let check = file.copyCheck { progress.copyChecks[check, default: 0] += 1 }
        }
        progress.excluded = found.files.count - wanted.count - progress.known
        return try await addCopies(of: wanted.map(\.url), to: destination, after: progress, progress: report)
    }

    /// Copies single photos and adds the copies, also of photos the catalog has or excluded.
    /// The sidecar of a photo comes along. If the run is cancelled or cannot go on, the
    /// photos copied so far are in the catalog and the result says why it stopped; the same
    /// call again copies the rest.
    @discardableResult
    public func addCopies(
        of photos: [URL],
        to destination: CopyDestination,
        progress report: @escaping @Sendable (ImportProgress) -> Void = { _ in }
    ) async throws -> ImportProgress {
        if let problem = destination.problem(copying: photos, catalog: catalog.url) { throw problem }
        return try await addCopies(of: photos, to: destination, after: ImportProgress(), progress: report)
    }

    private func addCopies(
        of photos: [URL], to destination: CopyDestination, after progress: ImportProgress,
        progress report: @escaping @Sendable (ImportProgress) -> Void
    ) async throws -> ImportProgress {
        var run = Run(makers: try await catalog.dbPool.read { db in try ResultMakers(db) }, progress: progress)
        run.progress.discovered = photos.count + progress.known + progress.excluded
        run.progress.isScanning = false
        run.progress.copying = progress.done
        report(run.progress)

        let shots = await PictureWork.run(qos: .userInitiated) { PhotoCopier.shots(of: photos) }
        var copier = PhotoCopier(destination: destination)
        copier.written = copyWritten
        var copies: [URL] = []
        var seen = Set<String>()
        for shot in shots {
            if Task.isCancelled { run.progress.stop = .cancelled }
            if run.progress.stop != nil { break }
            let (outcome, next) = await PictureWork.run(qos: .userInitiated) { [copier] in
                var copier = copier
                return (copier.copy(shot), copier)
            }
            copier = next
            run.progress.copied += outcome.copied
            for error in outcome.errors { run.progress.errors.add(error.localizedDescription) }
            for copy in outcome.photos {
                // Two photos of the same content and name have one copy.
                if seen.insert(copy.path).inserted { copies.append(copy) } else { run.progress.skipped += 1 }
            }
            run.progress.stop = outcome.stop.map { .failed($0.localizedDescription) }
            run.progress.copying = (run.progress.copying ?? 0) + (outcome.stop == nil ? shot.photos.count : outcome.photos.count)
            report(run.progress)
            if copies.count >= batchSize {
                run = try await addCopied(copies, to: run, progress: report)
                copies = []
            }
        }
        run = try await addCopied(copies, to: run, progress: report)
        run.progress.copying = nil
        let result = try await Task { [run] in try await stack(run, progress: report) }.value
        report(result)
        return result
    }

    /// Adds what is copied even if the import has been cancelled since: a photo in the
    /// destination that the catalog does not have would be easy to miss.
    private func addCopied(
        _ copies: [URL], to run: Run, progress report: @escaping @Sendable (ImportProgress) -> Void
    ) async throws -> Run {
        guard !copies.isEmpty else { return run }
        return try await Task {
            var run = run
            let scanned = copies.compactMap { Scanner.file(at: $0.standardizedFileURL) }
            try await add(scanned, chosen: Set(scanned.map(\.url.path)), to: &run, progress: report)
            return run
        }.value
    }

    /// What an import has come to so far.
    private struct Run: Sendable {
        let makers: ResultMakers
        var progress = ImportProgress()
        var incoming = ResultStacker.Incoming()
    }

    private func add(
        _ scanned: [ScannedFile],
        chosen: Set<String>,
        stacksResults: Bool,
        progress report: @escaping @Sendable (ImportProgress) -> Void
    ) async throws -> ImportProgress {
        var run = Run(makers: try await catalog.dbPool.read { db in try ResultMakers(db) })
        run.progress.discovered = scanned.count
        run.progress.isScanning = false
        report(run.progress)
        try await add(scanned, chosen: chosen, to: &run, progress: report)
        return stacksResults ? try await stack(run, progress: report) : run.progress
    }

    private func stack(
        _ run: Run, progress report: @escaping @Sendable (ImportProgress) -> Void
    ) async throws -> ImportProgress {
        var progress = run.progress
        guard !run.incoming.assetIds.isEmpty else { return progress }
        let outcome = try await ResultStacker(catalog: catalog).stack(run.incoming)
        progress.stacked = outcome.stacked
        progress.ambiguous = outcome.ambiguous
        report(progress)
        return progress
    }

    private func add(
        _ scanned: [ScannedFile],
        chosen: Set<String>,
        to run: inout Run,
        progress report: @escaping @Sendable (ImportProgress) -> Void
    ) async throws {
        let byDirectory = Dictionary(grouping: scanned, by: \.directory)
        for directory in byDirectory.keys.sorted(by: { $0.path < $1.path }) {
            try Task.checkCancellation()
            let files = byDirectory[directory] ?? []
            let volume = try VolumeInfo(for: directory)
            let relativePath = volume.relativePath(of: directory)

            let (folderId, known, excluded) = try await catalog.dbPool.write { db in
                let volumeId = try Volume.findOrCreate(db, uuid: volume.uuid, name: volume.name)
                let folderId = try Folder.findOrCreate(db, volumeId: volumeId, path: relativePath)
                let known = try KnownFile.fetchKnown(db, folderId: folderId)
                let excluded = try ExcludedFile.fetch(db, volumeUUID: volume.uuid, folderPath: relativePath)
                return (folderId, Dictionary(known.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a }), excluded)
            }

            let suspects = files.filter { file in
                !includesExcluded && known[file.name] == nil && !chosen.contains(file.url.standardizedFileURL.path)
            }
            let leftOut = try await ExcludedFile.names(of: suspects, among: excluded)
            run.progress.excluded += leftOut.count

            var work: [WorkItem] = []
            for file in files where !leftOut.contains(file.name) {
                let existing = known[file.name]
                if let existing, file.isSame(size: existing.size, mtime: existing.mtime) {
                    run.progress.skipped += 1
                    continue
                }
                work.append(WorkItem(file: file, existing: existing))
            }
            report(run.progress)

            for start in stride(from: 0, to: work.count, by: batchSize) {
                try Task.checkCancellation()
                let batch = Array(work[start..<min(start + batchSize, work.count)])
                let results = try await process(batch)
                let processed = results.compactMap { try? $0.get() }
                for case .failure(let error) in results {
                    run.progress.errors.add(error.localizedDescription)
                }
                for item in processed {
                    if let finding = item.finding { run.progress.damaged.add(finding.message(for: item.file.name)) }
                }
                for (assetId, software) in try await save(processed, folderId: folderId) {
                    run.incoming.assetIds.insert(assetId)
                    if run.makers.include(software) { run.incoming.software[assetId] = software }
                }
                run.progress.imported += processed.filter { $0.existing == nil }.count
                run.progress.updated += processed.filter { $0.existing != nil }.count
                report(run.progress)
            }
        }
    }

    /// The results come in the order of the batch.
    ///
    /// Files whose picture has to be decoded get their thumbnail in a second round, fewer at
    /// once. macOS's decoders use the whole Mac for a single picture already: ten RAWs at
    /// once were no faster than four, and the loupe took twice as long beside them.
    private func process(_ batch: [WorkItem]) async throws -> [Result<ProcessedFile, any Error>] {
        // Somebody waits for an import. At the default priority other programs crowd it
        // out on a busy Mac: 96 RAWs took 40 seconds and more instead of 3.
        var results = try await PictureWork.map(batch, limit: concurrency, qos: .userInitiated) { item in
            Result {
                let reader = try ImageReader(item.file.url)
                var file = try Self.readFile(item, with: reader)
                file.waitsForThumbnail = reader.hasToDecode(longEdge: max(file.metadata.width ?? 0, file.metadata.height ?? 0))
                if !file.waitsForThumbnail { try makeThumbnail(for: file, with: reader) }
                return file
            }
        }
        let waiting = results.enumerated().compactMap { index, result in
            (try? result.get()).flatMap { $0.waitsForThumbnail ? (index: index, file: $0) : nil }
        }
        let made = try await PictureWork.map(
            waiting, limit: min(concurrency, PictureWork.backgroundLimit), qos: .userInitiated
        ) { _, file in
            Result {
                try makeThumbnail(for: file, with: ImageReader(file.file.url))
                return file
            }
        }
        for (item, result) in zip(waiting, made) { results[item.index] = result }
        return results
    }

    private func makeThumbnail(for file: ProcessedFile, with reader: ImageReader) throws {
        let previews = catalog.previews
        try writeThumbnail(reader.source, file.file.url, previews.thumbnailURL(for: file.uuid))
        if file.existing != nil {
            // The file changed, so its larger previews show an old picture.
            previews.remove([.standard, .full], for: file.uuid)
            previews.removeSmart(for: file.uuid)
        }
    }

    private static func readFile(_ item: WorkItem, with reader: ImageReader) throws -> ProcessedFile {
        let url = item.file.url
        var metadata = try reader.metadata()
        let sidecar = Sidecar.content(for: url)
        metadata.keywords += sidecar.keywords
        metadata.hierarchicalKeywords += sidecar.hierarchicalKeywords
        // The sidecar is the newer word: it is what a program wrote after the camera.
        metadata.rating = sidecar.rating ?? metadata.rating
        metadata.flag = sidecar.flag
        metadata.developJSON = sidecar.developJSON
        metadata.title = sidecar.title ?? metadata.title
        metadata.caption = sidecar.caption ?? metadata.caption
        let people =
            sidecar.regions?.shown(orientation: metadata.orientation, width: metadata.width, height: metadata.height) ?? []
        if !people.isEmpty { metadata.people = people }
        let hash = try PartialHash.compute(url, size: item.file.size)
        // What only reading the whole file could find does not go away because the file
        // got a new date.
        let check = try OriginalCheck.run(url, depth: item.existing?.damage == nil ? .structure : .everything)
        return ProcessedFile(
            file: item.file,
            existing: item.existing,
            uuid: item.existing?.assetUUID ?? UUID().uuidString.lowercased(),
            partialHash: hash,
            finding: check.finding,
            metadata: metadata
        )
    }

    /// Returns the photos with the program each file names.
    private func save(
        _ processed: [ProcessedFile], folderId: Int64
    ) async throws -> [(assetId: Int64, software: String?)] {
        guard !processed.isEmpty else { return [] }
        // The task group delivers files in the order they finish. Saving by name keeps
        // the result the same from run to run, e.g. which spelling of a keyword is first.
        let processed = processed.sorted { $0.file.name < $1.file.name }
        let previewLevel = previewLevel
        let keywords = keywords
        return try await catalog.dbPool.write { db in
            // Before those of the files, so that the spelling and the place in the tree the
            // user typed count for a keyword that is new.
            for path in keywords { try Keyword.findOrCreate(db, path: path) }
            let copies = try EditedCopy.ids(db, among: processed.compactMap { $0.existing?.assetId })
            var assetIds: [Int64] = []
            for item in processed {
                let meta = item.metadata
                // An image editor saved a copy Folio had made for it. What the file says beyond
                // the picture is what Folio wrote into it back then, or the file name as a
                // title. What was changed or cleared in Folio since then stays so.
                let isCopy = item.existing.map { copies.contains($0.assetId) } ?? false
                var file = FileRecord(
                    id: item.existing?.fileId,
                    folderId: folderId,
                    name: item.file.name,
                    size: item.file.size,
                    mtime: item.file.mtime,
                    partialHash: item.partialHash
                )
                var asset = Asset(
                    id: item.existing?.assetId,
                    uuid: item.uuid,
                    fileId: 0,
                    captureTime: meta.captureTime ?? item.file.mtime,
                    width: meta.width,
                    height: meta.height,
                    orientation: meta.orientation
                )

                if item.existing == nil {
                    try ExcludedFile.forget(db, folderId: folderId, names: [item.file.name])
                    try file.insert(db)
                    guard let fileId = file.id else { throw CatalogError.missingRowID("file") }
                    asset.fileId = fileId
                    try asset.insert(db)
                } else {
                    try file.update(db)
                    asset.fileId = file.id ?? 0
                    try asset.update(
                        db,
                        columns: (isCopy ? [] : ["captureTime"]) + ["width", "height", "orientation"]
                    )
                }

                guard let assetId = asset.id else { throw CatalogError.missingRowID("asset") }
                assetIds.append(assetId)
                // A file that comes back from a backup loses its mark.
                if item.finding?.damage != item.existing?.damage {
                    try Asset.setDamage(db, assetId: assetId, damage: item.finding?.damage)
                }
                if isCopy { continue }
                try ExifRecord(
                    assetId: assetId,
                    cameraMake: meta.cameraMake,
                    cameraModel: meta.cameraModel,
                    lens: meta.lens,
                    iso: meta.iso,
                    exposureTime: meta.exposureTime,
                    fNumber: meta.fNumber,
                    focalLength: meta.focalLength,
                    gpsLatitude: meta.gpsLatitude,
                    gpsLongitude: meta.gpsLongitude
                ).save(db)
                // Import only ever adds keywords. What the user assigned in Folio stays,
                // also when the file is read again without it.
                try Keyword.assign(
                    db, paths: Keyword.paths(names: meta.keywords, hierarchical: meta.hierarchicalKeywords),
                    to: [assetId])
                // The same goes for the rating, the flag, the develop settings, the
                // title, the description and the named faces a file or its sidecar
                // brings along: they fill what Folio has not set.
                if let rating = meta.rating {
                    try db.execute(
                        sql: "UPDATE asset SET rating = ? WHERE id = ? AND rating = 0", arguments: [rating, assetId])
                }
                if let flag = meta.flag, flag != 0 {
                    try db.execute(sql: "UPDATE asset SET flag = ? WHERE id = ? AND flag = 0", arguments: [flag, assetId])
                }
                if let json = meta.developJSON, let settings = DevelopSettings(json: json), !settings.isNeutral,
                    try Edit.settings(db, assetId: assetId) == nil
                {
                    try Edit.save(db, assetId: assetId, settings: settings)
                }
                try Asset.adoptCaptions(db, assetId: assetId, title: meta.title, caption: meta.caption)
                try People.adopt(db, assetId: assetId, faces: meta.people)
            }
            // An edited copy gets them too: these are the user's word, not the file's.
            try Keyword.assign(db, paths: keywords, to: assetIds)
            try PreviewRequest.add(db, assetIds: assetIds, level: previewLevel)
            // A file that was read again got its thumbnail from the file as it is. If
            // the photo is developed, the thumbnail has to be made again.
            let changed = processed.compactMap { $0.existing?.assetId }
            try Edit.markStale(db, assetIds: changed)
            // And what the analysis found belongs to the picture as it was.
            try PhotoAnalysis.forget(db, assetIds: changed)
            return zip(assetIds, processed).map { ($0, $1.metadata.software) }
        }
    }
}

struct WorkItem: Sendable {
    var file: ScannedFile
    var existing: KnownFile?
}

struct ProcessedFile: Sendable {
    var file: ScannedFile
    var existing: KnownFile?
    var uuid: String
    var partialHash: String
    var finding: OriginalCheck.Finding?
    var metadata: ImageMetadata
    /// True as long as the thumbnail is missing because the picture has to be decoded for it.
    var waitsForThumbnail = false
}

extension ExcludedFile {
    /// True if `file`, which has this one's name and folder, is still the photo that was
    /// excluded: unchanged, or the same content with another date, as after restoring the
    /// folder from a backup.
    func covers(_ file: ScannedFile) -> Bool {
        if file.isSame(size: size, mtime: mtime) { return true }
        return file.size == size && (try? PartialHash.compute(file.url, size: file.size)) == partialHash
    }

    /// The names of those of `files`, all from one folder, that are still excluded. Only a
    /// file that changed its date has to be opened for this.
    static func names(
        of files: [ScannedFile], among excluded: [String: ExcludedFile]
    ) async throws -> Set<String> {
        let suspects = files.filter { excluded[$0.name] != nil }
        guard !suspects.isEmpty else { return [] }
        let names = try await PictureWork.map(suspects, qos: .userInitiated) { file in
            excluded[file.name]?.covers(file) == true ? file.name : nil
        }
        return Set(names.compactMap { $0 })
    }
}
