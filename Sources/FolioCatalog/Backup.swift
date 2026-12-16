import Darwin
import FolioCore
import Foundation
import GRDB

/// Copies of the catalog database. A destination may be shared by many catalogs.
/// Previews are not part of a backup, they can be made again.
public enum CatalogBackup {
    public struct Entry: Sendable, Hashable, Identifiable {
        public var url: URL
        public var date: Date
        public var bytes: Int64
        public var id: URL { url }
    }

    /// The default destination. Each catalog has its own folder below it.
    public static func directory(of catalogURL: URL) -> URL {
        catalogURL.appending(path: "backups", directoryHint: .isDirectory)
    }

    static func databaseURL(of catalogURL: URL) -> URL {
        catalogURL.appending(path: "catalog.sqlite", directoryHint: .notDirectory)
    }

    /// The identity belongs to the package. Renaming it or restoring another
    /// database into it does not change which backups it owns.
    static func managedDirectory(in directory: URL, for catalogURL: URL, create: Bool) throws -> URL {
        let marker = catalogURL.appending(path: ".backup-id")
        if create, try !exists(marker) {
            let temporary = catalogURL.appending(path: ".backup-id-\(UUID().uuidString)")
            defer { unlink(temporary.path) }
            try Data(UUID().uuidString.utf8).write(to: temporary, options: .withoutOverwriting)
            // Two processes may make the first backup at the same time.
            if renamex_np(temporary.path, marker.path, UInt32(RENAME_EXCL)) != 0, errno != EEXIST {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        }
        guard try isRegularFile(marker), let id = UUID(uuidString: try String(contentsOf: marker, encoding: .utf8)) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        // A Finder copy inherits the UUID marker. Its package directory has a
        // different file number, even when both copies use the same destination.
        let attributes = try FileManager.default.attributesOfItem(atPath: catalogURL.path)
        guard let number = attributes[.systemFileNumber] as? NSNumber else { throw CocoaError(.fileReadUnknown) }
        let volume = try catalogURL.resourceValues(forKeys: [.volumeUUIDStringKey]).volumeUUIDString
        let identity = "\(id.uuidString)-\(volume ?? "local")-\(number.uint64Value)"
        let folder = directory.appending(path: "Folio-\(identity)", directoryHint: .isDirectory)
        if create { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        guard try FileManager.default.attributesOfItem(atPath: folder.path)[.type] as? FileAttributeType == .typeDirectory else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        return folder
    }

    // Only ENOENT means absent. A permission error must never silently skip
    // restore preparation, an archive or a journal.
    static func exists(_ url: URL) throws -> Bool {
        var info = stat()
        if lstat(url.path, &info) == 0 { return true }
        if errno == ENOENT { return false }
        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }

    static func isRegularFile(_ url: URL) throws -> Bool {
        try FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType == .typeRegular
    }

    /// One receipt per completed file avoids a shared, read-modify-write manifest.
    /// A file replaced under the same name must not inherit the original's receipt.
    private struct Receipt: Codable, Equatable {
        let owner: String
        let name: String
        let fileNumber: UInt64
        let size: Int64
        let modified: Date

        init(_ url: URL) throws {
            let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attrs[.type] as? FileAttributeType == .typeRegular,
                let number = attrs[.systemFileNumber] as? NSNumber, let bytes = attrs[.size] as? NSNumber,
                let date = attrs[.modificationDate] as? Date
            else { throw CocoaError(.fileReadUnknown) }
            owner = url.deletingLastPathComponent().lastPathComponent
            name = url.lastPathComponent
            fileNumber = number.uint64Value
            size = bytes.int64Value
            modified = date
        }

        static func url(for file: URL) -> URL {
            file.deletingLastPathComponent().appending(path: ".\(file.lastPathComponent).json")
        }

        static func entry(for file: URL) throws -> Entry? {
            guard file.pathExtension == "sqlite", file.lastPathComponent.hasPrefix("catalog-") else { return nil }
            let receipt = url(for: file)
            guard try isRegularFile(receipt) else { return nil }
            let recorded = try JSONDecoder().decode(Self.self, from: Data(contentsOf: receipt))
            guard try recorded == Self(file) else { return nil }
            return Entry(url: file, date: recorded.modified, bytes: recorded.size)
        }
    }

    /// Nothing under a temporary name, or without a matching receipt, is ever
    /// listed or pruned. Never overwrite another writer's backup.
    @discardableResult
    static func publish(in folder: URL, stem: String, make: (URL) throws -> Void) throws -> URL {
        let temporary = folder.appending(path: ".\(UUID().uuidString).partial")
        defer { unlink(temporary.path) }
        try make(temporary)
        var counter = 1
        while true {
            let name = counter == 1 ? stem : "\(stem)-\(counter)"
            let url = folder.appending(path: name + ".sqlite", directoryHint: .notDirectory)
            if renamex_np(temporary.path, url.path, UInt32(RENAME_EXCL)) == 0 {
                try JSONEncoder().encode(Receipt(url)).write(to: Receipt.url(for: url), options: .withoutOverwriting)
                return url
            }
            guard errno == EEXIST else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            counter += 1
        }
    }

    /// Writes a consistent copy of the database into a catalog-specific subfolder.
    @discardableResult
    public static func write(_ dbPool: DatabasePool, to directory: URL, label: String? = nil, now: Date = .now) throws -> URL {
        let catalogURL = URL(filePath: dbPool.path).deletingLastPathComponent()
        let folder = try managedDirectory(in: directory, for: catalogURL, create: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stem = "catalog-" + formatter.string(from: now) + (label.map { "-" + $0.replacingOccurrences(of: "/", with: "-") } ?? "")
        return try publish(in: folder, stem: stem) { temporary in
            try dbPool.writeWithoutTransaction { db in
                try db.execute(sql: "VACUUM INTO ?", arguments: [temporary.path])
            }
            try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: temporary.path)
        }
    }

    @discardableResult
    public static func create(_ catalog: Catalog, in directory: URL? = nil) throws -> URL {
        try write(catalog.dbPool, to: directory ?? self.directory(of: catalog.url))
    }

    /// For the default destination the parent package supplies the identity.
    /// Legacy files at the destination root require an explicit restore by path.
    public static func list(in directory: URL, for catalogURL: URL? = nil) -> [Entry] {
        let owner = catalogURL ?? directory.deletingLastPathComponent()
        guard let folder = try? managedDirectory(in: directory, for: owner, create: false),
            let files = try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        else { return [] }
        return files.compactMap { try? Receipt.entry(for: $0) }
            .sorted { $0.date > $1.date }
    }

    /// Recheck before unlinking. Unlike recursive removal, unlink cannot remove a
    /// directory and its contents, even if somebody swaps it in after the check.
    @discardableResult
    public static func prune(in directory: URL, for catalogURL: URL? = nil, keep: Int) -> Int {
        let surplus = list(in: directory, for: catalogURL).dropFirst(max(keep, 1))
        var removed = 0
        for entry in surplus {
            guard (try? Receipt.entry(for: entry.url)) == entry, unlink(entry.url.path) == 0 else { continue }
            unlink(Receipt.url(for: entry.url).path)
            removed += 1
        }
        return removed
    }
}
