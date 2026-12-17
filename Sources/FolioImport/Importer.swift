import FolioCatalog
import FolioCore
import Foundation
import GRDB

/// Counters reported while an import runs.
public struct ImportProgress: Sendable, Equatable {
    public var discovered = 0
    public var imported = 0
    public var updated = 0
    public var skipped = 0
    public var failed = 0
    public var failures: [String] = []
    public var isScanning = true

    public init() {}

    public var done: Int { imported + updated + skipped + failed }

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
        if failed > 0 {
            parts.append(L10n.text("\(failed) Fehler", en: failed == 1 ? "1 error" : "\(failed) errors"))
        }
        return parts.joined(separator: " · ")
    }
}

/// Adds photos and folders to a catalog without moving or copying the originals.
///
/// Runs in one pass: metadata, partial hash and a thumbnail from the embedded
/// preview. Unchanged files are skipped, so an interrupted import can simply be
/// started again. Larger previews are a second pass that `PreviewGenerator` runs
/// afterwards: the importer only puts the photos it read on the list for it.
public struct Importer: Sendable {
    public let catalog: Catalog
    public var thumbnailSize = 320
    public var batchSize = 64
    /// The largest preview the photos read by this import should get. For anything
    /// above the thumbnail they go on the `PreviewRequest` list.
    public var previewLevel = PreviewLevel.thumbnail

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
        return try await add(scanned, progress: report)
    }

    /// A single panel selection can contain both photos and folders. Only
    /// explicitly selected directories are scanned recursively.
    @discardableResult
    public func addSelection(
        _ urls: [URL],
        progress report: @escaping @Sendable (ImportProgress) -> Void = { _ in }
    ) async throws -> ImportProgress {
        report(ImportProgress())
        var scanned: [ScannedFile] = []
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
            }
        }
        // A selected file may also be in a selected folder. The enumerator
        // can spell the same path differently, e.g. /private/var and /var.
        if urls.count > 1 {
            var seen = Set<String>()
            scanned.removeAll { !seen.insert($0.url.standardizedFileURL.path).inserted }
        }
        return try await add(scanned, progress: report)
    }

    /// Adds single files, e.g. what an external developer wrote. Files of a type Folio
    /// does not read and files that are gone are left out.
    @discardableResult
    public func addFiles(
        _ urls: [URL],
        progress report: @escaping @Sendable (ImportProgress) -> Void = { _ in }
    ) async throws -> ImportProgress {
        try await add(urls.compactMap { Scanner.file(at: $0.standardizedFileURL) }, progress: report)
    }

    private func add(
        _ scanned: [ScannedFile],
        progress report: @escaping @Sendable (ImportProgress) -> Void
    ) async throws -> ImportProgress {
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

            let (folderId, known) = try await catalog.dbPool.write { db in
                let volumeId = try Volume.findOrCreate(db, uuid: volume.uuid, name: volume.name)
                let folderId = try Folder.findOrCreate(db, volumeId: volumeId, path: relativePath)
                let known = try KnownFile.fetchKnown(db, folderId: folderId)
                return (folderId, Dictionary(known.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a }))
            }

            var work: [WorkItem] = []
            for file in files {
                let existing = known[file.name]
                if let existing, existing.size == file.size,
                    abs(existing.mtime.timeIntervalSince(file.mtime)) < 1
                {
                    progress.skipped += 1
                    continue
                }
                work.append(WorkItem(file: file, existing: existing))
            }
            report(progress)

            for start in stride(from: 0, to: work.count, by: batchSize) {
                try Task.checkCancellation()
                let batch = Array(work[start..<min(start + batchSize, work.count)])
                let results = await process(batch)
                let processed = results.compactMap { try? $0.get() }
                for case .failure(let error) in results {
                    progress.failed += 1
                    if progress.failures.count < 50 {
                        progress.failures.append(error.localizedDescription)
                    }
                }
                try await save(processed, folderId: folderId)
                progress.imported += processed.filter { $0.existing == nil }.count
                progress.updated += processed.filter { $0.existing != nil }.count
                report(progress)
            }
        }
        return progress
    }

    private func process(_ batch: [WorkItem]) async -> [Result<ProcessedFile, any Error>] {
        let previews = catalog.previews
        let size = thumbnailSize
        return await withTaskGroup(of: Result<ProcessedFile, any Error>.self) { group in
            // Leave room in PictureWork for interactive rendering and export.
            var pending = batch.makeIterator()
            func submit(_ item: WorkItem) {
                group.addTask {
                    await PictureWork.run {
                        Result { try Self.processFile(item, previews: previews, thumbnailSize: size) }
                    }
                }
            }
            for _ in 0..<4 {
                if let item = pending.next() { submit(item) }
            }
            var results: [Result<ProcessedFile, any Error>] = []
            for await result in group {
                results.append(result)
                if let item = pending.next() { submit(item) }
            }
            return results
        }
    }

    private static func processFile(
        _ item: WorkItem,
        previews: PreviewStore,
        thumbnailSize: Int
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
            to: previews.thumbnailURL(for: uuid),
            maxPixelSize: thumbnailSize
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

    private func save(_ processed: [ProcessedFile], folderId: Int64) async throws {
        guard !processed.isEmpty else { return }
        // The task group delivers files in the order they finish. Saving by name keeps
        // the result the same from run to run, e.g. which spelling of a keyword is first.
        let processed = processed.sorted { $0.file.name < $1.file.name }
        let previewLevel = previewLevel
        try await catalog.dbPool.write { db in
            var assetIds: [Int64] = []
            for item in processed {
                let meta = item.metadata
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
                    try file.insert(db)
                    guard let fileId = file.id else { throw CatalogError.missingRowID("file") }
                    asset.fileId = fileId
                    try asset.insert(db)
                } else {
                    try file.update(db)
                    asset.fileId = file.id ?? 0
                    try asset.update(
                        db,
                        columns: ["captureTime", "width", "height", "orientation"]
                    )
                }

                guard let assetId = asset.id else { throw CatalogError.missingRowID("asset") }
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
                assetIds.append(assetId)
            }
            try PreviewRequest.add(db, assetIds: assetIds, level: previewLevel)
            // A file that was read again got its thumbnail from the file as it is. If
            // the photo is developed, the thumbnail has to be made again.
            let changed = processed.compactMap { $0.existing?.assetId }
            try Edit.markStale(db, assetIds: changed)
            // And what the analysis found belongs to the picture as it was.
            try PhotoAnalysis.forget(db, assetIds: changed)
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
