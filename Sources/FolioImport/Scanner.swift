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
    /// `found` hears the number from time to time: a large folder takes a while.
    static func scan(_ root: URL, found: (Int) -> Void = { _ in }) throws -> [ScannedFile] {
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
            guard let file = file(at: url) else { continue }
            files.append(file)
            if files.count.isMultiple(of: 200) {
                try Task.checkCancellation()
                found(files.count)
            }
        }
        return files
    }

    /// The files of a selection that can hold both photos and folders. Only folders selected
    /// themselves are scanned recursively. `chosen` are the paths of the photos selected
    /// one by one.
    static func scan(
        selection urls: [URL], found: (Int) -> Void = { _ in }
    ) throws -> (files: [ScannedFile], chosen: Set<String>) {
        var scanned: [ScannedFile] = []
        var chosen = Set<String>()
        for url in urls {
            try Task.checkCancellation()
            let source = url.standardizedFileURL
            let values = try source.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isHiddenKey])
            guard values.isHidden != true else { continue }
            if values.isDirectory == true {
                guard values.isPackage != true, source.pathExtension.lowercased() != "folio" else { continue }
                let before = scanned.count
                scanned.append(contentsOf: try scan(source) { found(before + $0) })
            } else if let file = file(at: source) {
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
        return (scanned, chosen)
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
