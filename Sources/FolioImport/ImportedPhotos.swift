import FolioCatalog
import Foundation
import GRDB

/// Where the catalog has files and folders that were imported, to show them.
public struct ImportedPhotos: Sendable, Equatable {
    public struct Photo: Decodable, Sendable, Hashable, FetchableRecord {
        public var id: Int64
        /// The photo that stands for it while its stack is closed.
        public var coverId: Int64?

        public init(id: Int64, coverId: Int64? = nil) {
            self.id = id
            self.coverId = coverId
        }
    }

    public var photos: [Photo] = []
    /// The folders the files are in, and those that were imported whole.
    public var folderIds: [Int64] = []

    public static func find(_ urls: [URL], in catalog: Catalog) async throws -> ImportedPhotos {
        // (volume, path of the folder, names of the files, or none for the folder itself)
        var places: [(volumeUUID: String, path: String, names: [String])] = []
        for (directory, files) in Dictionary(
            grouping: urls.map(\.standardizedFileURL), by: { $0.isDirectory ? $0 : $0.deletingLastPathComponent() }
        ).sorted(by: { $0.key.path < $1.key.path }) {
            guard let volume = try? VolumeInfo(for: directory) else { continue }
            places.append(
                (volume.uuid, volume.relativePath(of: directory), files.filter { !$0.isDirectory }.map(\.lastPathComponent)))
        }
        let wanted = places
        return try await catalog.dbPool.read { db in
            var found = ImportedPhotos()
            for place in wanted {
                guard
                    let folderId = try Int64.fetchOne(
                        db,
                        sql: """
                            SELECT folder.id FROM folder JOIN volume ON volume.id = folder.volumeId
                            WHERE volume.uuid = ? AND folder.path = ?
                            """,
                        arguments: [place.volumeUUID, place.path])
                else { continue }
                found.folderIds.append(folderId)
                let names = Set(place.names)
                guard !names.isEmpty else { continue }
                let rows = try Row.fetchCursor(
                    db,
                    sql: """
                        SELECT asset.id, stack.coverAssetId AS coverId, file.name
                        FROM file JOIN asset ON asset.fileId = file.id
                        LEFT JOIN stack ON stack.id = asset.stackId
                        WHERE file.folderId = ?
                        """,
                    arguments: [folderId])
                while let row = try rows.next() {
                    if names.contains(row["name"]) { found.photos.append(Photo(id: row["id"], coverId: row["coverId"])) }
                }
            }
            return found
        }
    }
}

extension URL {
    fileprivate var isDirectory: Bool {
        (try? resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? hasDirectoryPath
    }
}
