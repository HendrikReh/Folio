import FolioCore
import Foundation
import GRDB

extension CatalogBackup {
    /// Compare the two verified standalone snapshots under the exclusive lock.
    /// No original or removable volume needs to be opened. Cache mtimes track
    /// usage, so they cannot identify the edit that produced an image.
    private struct Version: Decodable, FetchableRecord {
        let uuid: String
        let size: Int64
        let modified: String
        let volumeUUID: String
        let folderPath: String
        let fileName: String
        let partialHash: String
        let settings: String?
        let pending: Bool

        func sameSource(as other: Version?) -> Bool {
            guard let other else { return false }
            return size == other.size && modified == other.modified && partialHash == other.partialHash
                && volumeUUID == other.volumeUUID && folderPath == other.folderPath && fileName == other.fileName
        }

        static func read(_ db: Database, visit: (Version) throws -> Void) throws {
            let edits = try db.tableExists("edit")
            let cursor = try fetchCursor(db, sql: """
                SELECT asset.uuid, \(FileLocation.columns), file.size, CAST(file.mtime AS TEXT) AS modified, file.partialHash,
                    \(edits ? "edit.settingsJSON" : "NULL") AS settings,
                    \(edits ? "edit.assetId IS NOT NULL AND (edit.renderedAt IS NULL OR edit.renderedAt <> edit.updatedAt)" : "0") AS pending
                FROM asset \(FileLocation.joins)
                \(edits ? "LEFT JOIN edit ON edit.assetId = asset.id" : "")
                """)
            while let row = try cursor.next() { try visit(row) }
        }
    }

    /// Retire mismatches before installing the database. Interruption can
    /// leave a cache miss, never an old rendering under the restored UUID.
    static func reconcilePreviews(in package: URL, previous: URL?, staged: URL) throws {
        let root = package.appending(path: "previews", directoryHint: .isDirectory)
        guard try exists(root) else { return }
        let store = PreviewStore(root: package.resolvingSymlinksInPath().appending(path: "previews", directoryHint: .isDirectory))
        let manager = FileManager.default
        let retired = package.appending(path: "recovery-previews-\(UUID().uuidString)", directoryHint: .isDirectory)
        guard let previous else {
            // With a corrupt or absent database there is no reliable comparison.
            try manager.moveItem(at: root, to: retired)
            try manager.createDirectory(at: root, withIntermediateDirectories: false)
            return
        }
        let old = try reader(path: previous.path).read { db in
            var versions: [String: Version] = [:]
            try Version.read(db) { versions[$0.uuid] = $0 }
            return versions
        }
        try reader(path: staged.path).read { db in
            try Version.read(db) { next in
                let prior = old[next.uuid]
                let same = next.sameSource(as: prior)
                guard !same || next.pending || prior?.pending == true || next.settings != prior?.settings else { return }
                let id = next.uuid
                guard UUID(uuidString: id) != nil else { throw CocoaError(.fileReadInvalidFileName) }
                var files = PreviewLevel.allCases.map { store.url(for: id, level: $0) }
                if !same { files.append(store.smartURL(for: id)) }
                for file in files where try exists(file) {
                    // Only move regular files in the package's own directories.
                    guard file.resolvingSymlinksInPath().path == file.path,
                        try isRegularFile(file) else { throw CocoaError(.fileReadNoPermission) }
                    let level = file.deletingLastPathComponent().deletingLastPathComponent()
                        .deletingLastPathComponent().lastPathComponent
                    if !manager.fileExists(atPath: retired.path) {
                        try manager.createDirectory(at: retired, withIntermediateDirectories: false)
                    }
                    try manager.moveItem(at: file, to: retired.appending(path: "\(level)-\(id).heic"))
                }
            }
        }
    }
}
