import Darwin
import FolioCore
import Foundation

/// Permission belongs to this user on this Mac, never to a setting shipped
/// inside a catalog. Replacing the database on restore changes its identity.
public struct CatalogTrust: Sendable {
    public enum Mode: Sendable { case inspect, restricted, trusted }

    private let directory: URL

    public init(directory: URL = SharedSettings.defaultURL.deletingLastPathComponent()
        .appending(path: "TrustedCatalogs", directoryHint: .isDirectory)) {
        self.directory = directory
    }

    private func receipt(for package: URL) throws -> URL {
        func identity(_ url: URL, type: mode_t) throws -> String {
            var info = stat()
            guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == type else {
                throw CocoaError(.fileReadNoPermission)
            }
            return "\(info.st_dev)-\(info.st_ino)-\(info.st_birthtimespec.tv_sec)-\(info.st_birthtimespec.tv_nsec)"
        }
        let folder = try identity(package, type: S_IFDIR)
        let file = try identity(CatalogBackup.databaseURL(of: package), type: S_IFREG)
        return directory.appending(path: folder + "-" + file)
    }

    public func mode(for catalog: Catalog) -> Mode {
        catalog.dbPool.configuration.readonly ? .inspect : mode(for: catalog.url)
    }

    public func mode(for package: URL) -> Mode {
        guard let file = try? receipt(for: package),
            (try? CatalogBackup.isRegularFile(file)) == true,
            (try? Data(contentsOf: file)) == Data("trusted".utf8) else { return .restricted }
        return .trusted
    }

    public func trust(_ package: URL) throws {
        let url = try receipt(for: package)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("trusted".utf8).write(to: url, options: .atomic)
    }

    /// Only a directory created exclusively by this call earns automatic trust.
    /// A trial path or a path supplied on the command line can already exist.
    public func openOrCreate(at url: URL) throws -> Catalog {
        if try CatalogBackup.exists(url) { return try Catalog(url: url) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Catalog.create(at: url)
        try trust(url)
        return try Catalog.open(existing: url)
    }
}
