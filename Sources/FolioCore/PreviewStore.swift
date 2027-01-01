import Foundation

/// The sizes a photo is cached in.
public enum PreviewLevel: Int, Sendable, CaseIterable, Comparable, Codable {
    /// 320 px for the grid. Every import writes it, and it is never thrown out, only
    /// written anew.
    case thumbnail = 0
    /// 2560 px for the loupe and for large tiles of the grid.
    case standard = 1
    /// Every pixel of the original, for the 100 % view.
    case full = 2

    public static func < (lhs: PreviewLevel, rhs: PreviewLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var directoryName: String {
        switch self {
        case .thumbnail: "thumb"
        case .standard: "standard"
        case .full: "full"
        }
    }
}

/// Locates cached previews inside a catalog package and keeps the cache in bounds.
///
/// Files are fanned out over two directory levels so no folder holds more
/// than a few hundred entries, even with 100,000+ photos.
///
/// The catalog does not record which previews exist: the files themselves say so. A
/// preview's modification date is the time it was last used, which is what decides
/// which previews go first when the cache has to shrink.
public struct PreviewStore: Sendable, Hashable {
    public let root: URL

    /// Long edge of a thumbnail.
    public static let thumbnailPixelSize = 320
    /// Long edge of a standard preview.
    public static let standardPixelSize = 2560

    public init(root: URL) {
        self.root = root
    }

    public func url(for assetUUID: String, level: PreviewLevel) -> URL {
        let id = assetUUID.lowercased()
        let first = String(id.prefix(2))
        let second = String(id.dropFirst(2).prefix(2))
        return directory(of: level)
            .appending(path: first, directoryHint: .isDirectory)
            .appending(path: second, directoryHint: .isDirectory)
            .appending(path: "\(id).heic", directoryHint: .notDirectory)
    }

    public func thumbnailURL(for assetUUID: String) -> URL {
        url(for: assetUUID, level: .thumbnail)
    }

    /// Where the smart preview of a photo lies: a copy of 2560 px that stands in for
    /// an original whose volume is not connected, for developing and exporting.
    /// Smart previews are made on request only and never thrown out by themselves,
    /// so they are not one of the levels.
    public func smartURL(for assetUUID: String) -> URL {
        let id = assetUUID.lowercased()
        return root.appending(path: "smart", directoryHint: .isDirectory)
            .appending(path: String(id.prefix(2)), directoryHint: .isDirectory)
            .appending(path: String(id.dropFirst(2).prefix(2)), directoryHint: .isDirectory)
            .appending(path: "\(id).heic", directoryHint: .notDirectory)
    }

    public func hasSmart(for assetUUID: String) -> Bool {
        FileManager.default.fileExists(atPath: smartURL(for: assetUUID).path)
    }

    public func removeSmart(for assetUUID: String) {
        try? FileManager.default.removeItem(at: smartURL(for: assetUUID))
    }

    private var smartDirectory: URL { root.appending(path: "smart", directoryHint: .isDirectory) }

    /// How much the smart previews hold. They are made on request and stay until
    /// the user removes them: none of the bounds of the cache applies to them.
    public func smartUsage() -> Usage {
        files(in: smartDirectory).reduce(into: Usage()) { usage, file in
            usage.fileCount += 1
            usage.bytes += file.bytes
        }
    }

    @discardableResult
    public func clearSmart() -> Usage {
        let removed = smartUsage()
        try? FileManager.default.removeItem(at: smartDirectory)
        return removed
    }

    public func has(_ level: PreviewLevel, for assetUUID: String) -> Bool {
        FileManager.default.fileExists(atPath: url(for: assetUUID, level: level).path)
    }

    /// Tells one preview file from the one that replaced it: every preview is written
    /// under another name and renamed, so a new one never has the number of the old.
    /// Noting its use leaves the number as it is. Nil if there is no such preview.
    public func fileNumber(_ level: PreviewLevel, for assetUUID: String) -> UInt64? {
        var info = stat()
        return stat(url(for: assetUUID, level: level).path, &info) == 0 ? info.st_ino : nil
    }

    /// Notes that a preview was used just now.
    public func markUsed(_ url: URL) {
        try? FileManager.default.setAttributes([.modificationDate: Date.now], ofItemAtPath: url.path)
    }

    /// Deletes a photo's previews, by default all of them.
    public func remove(_ levels: [PreviewLevel] = PreviewLevel.allCases, for assetUUID: String) {
        for level in levels {
            try? FileManager.default.removeItem(at: url(for: assetUUID, level: level))
        }
    }

    // MARK: Keeping the cache in bounds

    /// How much one level holds, or how much was taken out of it.
    public struct Usage: Sendable, Equatable {
        public var fileCount = 0
        public var bytes: Int64 = 0

        public init(fileCount: Int = 0, bytes: Int64 = 0) {
            self.fileCount = fileCount
            self.bytes = bytes
        }
    }

    public func usage(of level: PreviewLevel) -> Usage {
        files(of: level).reduce(into: Usage()) { usage, file in
            usage.fileCount += 1
            usage.bytes += file.bytes
        }
    }

    /// Deletes every preview of a level. Thumbnails stay: the grid cannot do without
    /// them, and making them again takes the originals.
    @discardableResult
    public func clear(_ level: PreviewLevel) -> Usage {
        guard level != .thumbnail else { return Usage() }
        let removed = usage(of: level)
        try? FileManager.default.removeItem(at: directory(of: level))
        return removed
    }

    /// Deletes the previews of a level that were not used since `date`.
    @discardableResult
    public func removeUnused(_ level: PreviewLevel, since date: Date) -> Usage {
        guard level != .thumbnail else { return Usage() }
        return remove(files(of: level).filter { $0.lastUsed < date })
    }

    /// Deletes the previews used longest ago until the level holds at most `limit` bytes.
    @discardableResult
    public func shrink(_ level: PreviewLevel, toBytes limit: Int64) -> Usage {
        guard level != .thumbnail else { return Usage() }
        let files = files(of: level).sorted { $0.lastUsed < $1.lastUsed }
        var excess = files.reduce(0) { $0 + $1.bytes } - limit
        var surplus: [CachedFile] = []
        for file in files where excess > 0 {
            surplus.append(file)
            excess -= file.bytes
        }
        return remove(surplus)
    }

    private struct CachedFile {
        var url: URL
        var bytes: Int64
        var lastUsed: Date
    }

    private func directory(of level: PreviewLevel) -> URL {
        root.appending(path: level.directoryName, directoryHint: .isDirectory)
    }

    private func files(of level: PreviewLevel) -> [CachedFile] {
        files(in: directory(of: level))
    }

    private func files(in directory: URL) -> [CachedFile] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard
            let enumerator = FileManager.default.enumerator(
                at: directory, includingPropertiesForKeys: keys)
        else { return [] }
        var files: [CachedFile] = []
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true
            else { continue }
            files.append(
                CachedFile(
                    url: url,
                    bytes: Int64(values.fileSize ?? 0),
                    lastUsed: values.contentModificationDate ?? .distantPast))
        }
        return files
    }

    private func remove(_ files: [CachedFile]) -> Usage {
        var removed = Usage()
        for file in files where (try? FileManager.default.removeItem(at: file.url)) != nil {
            removed.fileCount += 1
            removed.bytes += file.bytes
        }
        return removed
    }
}
