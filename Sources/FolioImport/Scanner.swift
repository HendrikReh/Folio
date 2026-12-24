import FolioCore
import Foundation

/// A supported file found on disk.
public struct ScannedFile: Sendable, Hashable {
    public var url: URL
    public var size: Int64
    public var mtime: Date

    public var name: String { url.lastPathComponent }
    public var directory: URL { url.deletingLastPathComponent() }

    /// True if the file is as the catalog read it. Not every volume keeps the time to the
    /// millisecond.
    func isSame(size: Int64, mtime: Date) -> Bool {
        self.size == size && abs(self.mtime.timeIntervalSince(mtime)) < 1
    }
}

enum Scanner {
    /// Recursively lists supported image files below `root`, skipping hidden files and packages.
    static func scan(_ root: URL) throws -> [ScannedFile] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard
            let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            )
        else {
            throw ImportError.unreadableFolder(root)
        }

        var files: [ScannedFile] = []
        while let url = enumerator.nextObject() as? URL {
            if url.pathExtension.lowercased() == "folio" {
                enumerator.skipDescendants()
                continue
            }
            if let file = file(at: url) { files.append(file) }
        }
        return files
    }

    /// The file at `url` if it is a regular file of a supported type.
    static func file(at url: URL) -> ScannedFile? {
        guard SupportedFormats.isSupported(url),
            let values = try? url.resourceValues(forKeys: [
                .isRegularFileKey, .fileSizeKey, .contentModificationDateKey,
            ]), values.isRegularFile == true
        else { return nil }
        return ScannedFile(
            url: url,
            size: Int64(values.fileSize ?? 0),
            mtime: values.contentModificationDate ?? .distantPast
        )
    }
}

/// The volume a folder lives on, so catalogs survive changing mount points.
struct VolumeInfo: Sendable {
    var uuid: String
    var name: String
    var rootPath: String

    init(for url: URL) throws {
        let values = try url.resourceValues(forKeys: [
            .volumeUUIDStringKey, .volumeNameKey, .volumeURLKey,
        ])
        uuid = values.volumeUUIDString ?? "unknown-volume"
        name = values.volumeName ?? "Volume"
        rootPath = values.volume?.standardizedFileURL.path ?? "/"
    }

    /// Path of `directory` relative to the volume root, without leading slash.
    func relativePath(of directory: URL) -> String {
        let path = directory.standardizedFileURL.path
        guard rootPath != "/" else { return String(path.drop(while: { $0 == "/" })) }
        guard path.hasPrefix(rootPath) else { return path }
        return String(path.dropFirst(rootPath.count).drop(while: { $0 == "/" }))
    }
}

public enum ImportError: Error, LocalizedError {
    case unreadableFolder(URL)
    case unreadableImage(URL)
    case thumbnailFailed(URL)
    case previewFailed(URL)

    public var errorDescription: String? {
        switch self {
        case .unreadableFolder(let url):
            L10n.text("Ordner nicht lesbar: \(url.path)", en: "Cannot read folder: \(url.path)")
        case .unreadableImage(let url):
            L10n.text(
                "Bild nicht lesbar: \(url.lastPathComponent)", en: "Cannot read image: \(url.lastPathComponent)")
        case .thumbnailFailed(let url):
            L10n.text(
                "Miniatur fehlgeschlagen: \(url.lastPathComponent)",
                en: "Could not create thumbnail: \(url.lastPathComponent)")
        case .previewFailed(let url):
            L10n.text(
                "Vorschau konnte nicht gespeichert werden: \(url.lastPathComponent)",
                en: "Could not save preview: \(url.lastPathComponent)")
        }
    }
}
