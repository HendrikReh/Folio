import FolioCatalog
import FolioCore
import Foundation
import GRDB

/// Counters reported while an import runs.
public struct ImportProgress: BatchResult, Sendable, Equatable {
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
    /// Results that fit several RAWs equally well.
    public var ambiguous: [String] = []
    public var errors = BatchErrors()
    public var isScanning = true

    public init() {}

    public var done: Int { imported + updated + skipped + excluded + failed }

    public var fraction: Double {
        discovered == 0 ? 0 : Double(done) / Double(discovered)
    }

    public var summary: String {
        if isScanning {
            return L10n.text(
                "Suche Dateien … \(discovered) gefunden", en: "Looking for files … \(discovered) found")
        }
        var parts = [
            L10n.text("\(done) von \(discovered)", en: "\(done) of \(discovered)"),
            L10n.text("\(imported) neu", en: "\(imported) new"),
        ]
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
        if let errors = errors.text { parts.append(errors) }
        return parts.joined(separator: " · ")
    }
}

/// Adds photos and folders to a catalog without moving or copying the originals.
///
/// Runs in one pass: metadata, partial hash and a thumbnail from the embedded
/// preview. Unchanged files are skipped, so an interrupted import can simply be
/// started again. Photos the user excluded from the catalog stay out, unless their files
/// are chosen one by one. Larger previews are a second pass that `PreviewGenerator` runs
/// afterwards: the importer only puts the photos it read on the list for it.
///
/// Results of a RAW developer among the photos end up stacked on their RAW, see
/// `ResultStacker`.
public struct Importer: Sendable {
    public let catalog: Catalog
    public var batchSize = 64
    /// The largest preview the photos read by this import should get. For anything
    /// above the thumbnail they go on the `PreviewRequest` list.
    public var previewLevel = PreviewLevel.thumbnail
    /// Brings excluded photos back when their folder is added.
    public var includesExcluded = false
    var volumeRoot: @Sendable (String) -> URL? = { VolumeLocator.rootURL(forVolumeUUID: $0) }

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

    /// A single panel selection can contain both photos and folders. Only
    /// explicitly selected directories are scanned recursively. A photo selected itself is
    /// wanted, also when it was excluded before.
    @discardableResult
    public func addSelection(
        _ urls: [URL],
        progress report: @escaping @Sendable (ImportProgress) -> Void = { _ in }
    ) async throws -> ImportProgress {
        report(ImportProgress())
        var scanned: [ScannedFile] = []
        var chosen = Set<String>()
        for url in urls {
            try Task.checkCancellation()
            let source = url.standardizedFileURL
            let values = try source.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isHiddenKey])
            guard values.isHidden != true else { continue }
            if values.isDirectory == true {
                guard values.isPackage != true, source.pathExtension.lowercased() != "folio" else { continue }
                scanned.append(contentsOf: try Scanner.scan(source))
            } else if let file = Scanner.file(at: source) {
                scanned.append(file)
                chosen.insert(source.path)
            }
        }
        // A selected file may also be in a selected folder. The enumerator
        // can spell the same path differently, e.g. /private/var and /var.
        if urls.count > 1 {
            var seen = Set<String>()
            scanned.removeAll { !seen.insert($0.url.standardizedFileURL.path).inserted }
        }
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

    /// Adds single files the caller knows more about, e.g. which original they belong to,
    /// so results are not stacked here, and excluded ones come back. Files of a type Folio
    /// does not read and files that are gone are left out.
    @discardableResult
    public func addFiles(
        _ urls: [URL],
        progress report: @escaping @Sendable (ImportProgress) -> Void = { _ in }
    ) async throws -> ImportProgress {
        let scanned = urls.compactMap { Scanner.file(at: $0.standardizedFileURL) }
        return try await add(
            scanned, chosen: Set(scanned.map(\.url.path)), stacksResults: false, progress: report)
    }

    private func add(
        _ scanned: [ScannedFile],
        chosen: Set<String>,
        stacksResults: Bool,
        progress report: @escaping @Sendable (ImportProgress) -> Void
    ) async throws -> ImportProgress {
        let makers = try await catalog.dbPool.read { db in try ResultMakers(db) }
        var incoming = ResultStacker.Incoming()
        var progress = ImportProgress()
        progress.discovered = scanned.count
        progress.isScanning = false
        report(progress)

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

            // Only a file that changed its date has to be opened for this.
            let suspects = files.filter { file in
                !includesExcluded && excluded[file.name] != nil && known[file.name] == nil
                    && !chosen.contains(file.url.standardizedFileURL.path)
            }
            let stillExcluded = try await PictureWork.map(suspects, qos: .userInitiated) { file in
                excluded[file.name]?.covers(file) == true ? file.name : nil
            }
            let leftOut = Set(stillExcluded.compactMap { $0 })
            progress.excluded += leftOut.count

            var work: [WorkItem] = []
            for file in files where !leftOut.contains(file.name) {
                let existing = known[file.name]
                if let existing, file.isSame(size: existing.size, mtime: existing.mtime) {
                    progress.skipped += 1
                    continue
                }
                work.append(WorkItem(file: file, existing: existing))
            }
            report(progress)

            for start in stride(from: 0, to: work.count, by: batchSize) {
                try Task.checkCancellation()
                let batch = Array(work[start..<min(start + batchSize, work.count)])
                let results = try await process(batch)
                let processed = results.compactMap { try? $0.get() }
                for case .failure(let error) in results {
                    progress.errors.add(error.localizedDescription)
                }
                for (assetId, software) in try await save(processed, folderId: folderId) {
                    incoming.assetIds.insert(assetId)
                    if makers.include(software) { incoming.software[assetId] = software }
                }
                progress.imported += processed.filter { $0.existing == nil }.count
                progress.updated += processed.filter { $0.existing != nil }.count
                report(progress)
            }
        }
        if stacksResults, !incoming.assetIds.isEmpty {
            let outcome = try await ResultStacker(catalog: catalog).stack(incoming)
            progress.stacked = outcome.stacked
            progress.ambiguous = outcome.ambiguous
            report(progress)
        }
        return progress
    }

    /// The results come in the order of the batch.
    private func process(_ batch: [WorkItem]) async throws -> [Result<ProcessedFile, any Error>] {
        let previews = catalog.previews
        // Somebody waits for an import. At the default priority other programs crowd it
        // out on a busy Mac: 96 RAWs took 40 seconds and more instead of 3.
        return try await PictureWork.map(batch, qos: .userInitiated) { item in
            Result { try Self.processFile(item, previews: previews) }
        }
    }

    private static func processFile(
        _ item: WorkItem,
        previews: PreviewStore
    ) throws -> ProcessedFile {
        let url = item.file.url
        let reader = try ImageReader(url)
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
        let uuid = item.existing?.assetUUID ?? UUID().uuidString.lowercased()
        try ImageReader.writeThumbnail(
            from: reader.source,
            url: url,
            to: previews.thumbnailURL(for: uuid)
        )
        if item.existing != nil {
            // The file changed, so its larger previews show an old picture.
            previews.remove([.standard, .full], for: uuid)
            previews.removeSmart(for: uuid)
        }
        return ProcessedFile(
            file: item.file,
            existing: item.existing,
            uuid: uuid,
            partialHash: hash,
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
        return try await catalog.dbPool.write { db in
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
    var metadata: ImageMetadata
}

extension ExcludedFile {
    /// True if `file`, which has this one's name and folder, is still the photo that was
    /// excluded: unchanged, or the same content with another date, as after restoring the
    /// folder from a backup.
    func covers(_ file: ScannedFile) -> Bool {
        if file.isSame(size: size, mtime: mtime) { return true }
        return file.size == size && (try? PartialHash.compute(file.url, size: file.size)) == partialHash
    }
}
