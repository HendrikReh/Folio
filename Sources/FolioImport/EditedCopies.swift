import FolioCatalog
import FolioCore
import Foundation
import GRDB

/// Makes the TIFF an image editor works on: the photo as developed, in full size, with
/// 16 bits per channel and in Display P3. The copy goes into the catalog at once,
/// stacked on the photo it was made from. The original is only read.
struct EditedCopyMaker {
    let catalog: Catalog
    let developer: ExternalDeveloper
    let previewLevel: PreviewLevel

    static var options: ExportOptions {
        var options = ExportOptions()
        options.format = .tiff
        options.colorProfile = .displayP3
        return options
    }

    /// Writes the copy of the photo whose file is `original` and returns both. `imported`
    /// hears of the new photo before it is stacked: with closed stacks the photo it was
    /// made from leaves the grid at that moment.
    func make(
        from file: AssetFile, original: URL, imported: @Sendable (Int64) async -> Void
    ) async throws -> (url: URL, assetId: Int64) {
        let folder = try outputFolder(for: original)
        let volume = try VolumeInfo(for: folder)
        let folderPath = volume.relativePath(of: folder)
        let (keywords, people, known) = try await catalog.dbPool.read { db in
            (
                try Keyword.forFile(db, assetId: file.assetId), try NamedFace.fetch(db, assetId: file.assetId),
                try CatalogFile.fetch(db, volumeUUID: volume.uuid, folderPath: folderPath)
            )
        }
        let name = original.deletingPathExtension().lastPathComponent + "-Edit"
        // A name the catalog still has for a file that is gone would bring that photo back,
        // with its settings.
        let url = Exporter.freeURL(in: folder, name: name, fileExtension: "tif", taken: Set(known.keys))
        try await PictureWork.run(qos: .userInitiated) {
            try Exporter.export(
                file, keywords: keywords, people: people, from: original, isStandIn: false, options: Self.options,
                to: url)
        }

        let assetId: Int64
        do {
            var importer = Importer(catalog: catalog)
            importer.previewLevel = previewLevel
            let progress = try await importer.addFiles([url])
            let fileName = url.lastPathComponent
            let found = try await catalog.dbPool.read { db in
                try CatalogFile.fetch(db, volumeUUID: volume.uuid, folderPath: folderPath)[fileName]?.assetId
            }
            guard let found else { throw EditedCopyError.notImported(progress.failures.first ?? fileName) }
            assetId = found
        } catch {
            // Nobody knows of this file yet, and the next try writes a new one.
            try? FileManager.default.removeItem(at: url)
            throw error
        }
        await imported(assetId)
        try await catalog.dbPool.write { db in try EditedCopy.record(db, copy: assetId, of: file.assetId) }
        return (url, assetId)
    }

    /// The folder for the copy. A subfolder is made if need be. A fixed folder is not: it
    /// may be on a volume that is not connected.
    private func outputFolder(for original: URL) throws -> URL {
        let folder = developer.outputFolder(forOriginalIn: original.deletingLastPathComponent()).standardizedFileURL
        if developer.outputKind == .subfolder {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue
        else { throw EditedCopyError.folderMissing(folder.path) }
        return folder
    }
}

enum EditedCopyError: Error, LocalizedError {
    case folderMissing(String)
    case notImported(String)

    var errorDescription: String? {
        switch self {
        case .folderMissing(let path):
            L10n.text(
                "Der Ordner für die TIFF-Kopien ist nicht erreichbar: \(path)",
                en: "The folder for the TIFF copies cannot be reached: \(path)")
        case .notImported(let reason):
            L10n.text(
                "Die TIFF-Kopie konnte nicht in den Katalog aufgenommen werden: \(reason)",
                en: "The TIFF copy could not be added to the catalog: \(reason)")
        }
    }
}

/// What a look at the edited copies came to.
public struct EditedCopyResult: BatchResult, Sendable, Equatable {
    /// Copies the image editor had saved and that were read again.
    public var assetIds: [Int64] = []
    public var fileNames: [String] = []
    /// Files that changed moments ago: the editor may still be writing them.
    public var young = 0
    public var errors = BatchErrors()

    public init() {}

    public var updated: Int { assetIds.count }

    public var summary: String {
        var parts: [String] = []
        if updated == 1, let name = fileNames.first {
            parts.append(L10n.text("\(name) aktualisiert", en: "\(name) updated"))
        } else if updated > 1 || failed == 0 {
            parts.append(
                L10n.text("\(updated) bearbeitete Kopien aktualisiert", en: "\(updated) edited copies updated"))
        }
        if let errors = errors.text { parts.append(errors) }
        return parts.joined(separator: " · ")
    }
}

/// Follows the TIFFs image editors save into, for as long as the catalog has them.
/// Unlike the wait for an `ExternalHandoff` this never runs out.
public struct EditedCopyTracker: Sendable {
    public let catalog: Catalog
    /// The largest preview a copy that was read again should get, as for an import.
    public var previewLevel = PreviewLevel.thumbnail
    /// A file changed less than this many seconds ago waits for the next look.
    public var settleTime: TimeInterval = 2
    /// How long a file that cannot be read counts as one that is still being written.
    public var patience: TimeInterval = 60

    private let volumeRoot: @Sendable (String) -> URL?
    private let now: @Sendable () -> Date

    /// `volumeRoot` and `now` are there for the tests.
    public init(
        catalog: Catalog,
        volumeRoot: @escaping @Sendable (String) -> URL? = { VolumeLocator.rootURL(forVolumeUUID: $0) },
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.catalog = catalog
        self.volumeRoot = volumeRoot
        self.now = now
    }

    /// Reads every copy again whose file is not as the catalog knows it. One that is gone
    /// or on a volume that is not connected is left as it is.
    public func refresh() async throws -> EditedCopyResult {
        var result = EditedCopyResult()
        let copies = try await catalog.dbPool.read(EditedCopy.fetchAll)
        var roots = VolumeRoots(locate: volumeRoot)
        var importer = Importer(catalog: catalog)
        importer.previewLevel = previewLevel

        for copy in copies {
            try Task.checkCancellation()
            guard let root = roots.root(for: copy.volumeUUID),
                let file = Scanner.file(at: root.appending(path: copy.relativePath, directoryHint: .notDirectory)),
                !file.isSame(size: copy.size, mtime: copy.mtime)
            else { continue }
            let age = now().timeIntervalSince(file.mtime)
            // A time in the future says nothing about whether the file is complete.
            if (0..<settleTime).contains(age) {
                result.young += 1
                continue
            }
            let progress = try await importer.addFiles([file.url])
            if progress.failed == 0 {
                result.assetIds.append(copy.assetId)
                result.fileNames.append(copy.fileName)
            } else if (0..<patience).contains(age) {
                result.young += 1
            } else {
                result.errors.add(progress.errors)
            }
        }
        return result
    }

    /// The folders to watch, as far as their volumes are connected.
    public func folders() async throws -> [URL] {
        let folders = try await catalog.dbPool.read(EditedCopyFolder.fetchAll)
        var roots = VolumeRoots(locate: volumeRoot)
        return folders.compactMap { folder in
            guard let root = roots.root(for: folder.volumeUUID) else { return nil }
            let url = root.appending(path: folder.path, directoryHint: .isDirectory).standardizedFileURL
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
    }
}
