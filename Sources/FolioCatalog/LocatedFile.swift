/// A record that says where an original lives: on which volume, in which folder, under
/// which name.
public protocol LocatedFile {
    var volumeUUID: String { get }
    /// Relative to the volume root, empty for the root itself.
    var folderPath: String { get }
    var fileName: String { get }
}

extension LocatedFile {
    /// Path of the original relative to its volume root.
    public var relativePath: String {
        folderPath.isEmpty ? fileName : folderPath + "/" + fileName
    }
}

/// The SQL behind every `LocatedFile`, for queries that have `asset` in their FROM clause.
enum FileLocation {
    /// The columns of the protocol, under the names the records decode.
    static let columns = "volume.uuid AS volumeUUID, folder.path AS folderPath, file.name AS fileName"

    static let joins = """
        JOIN file ON file.id = asset.fileId
        JOIN folder ON folder.id = file.folderId
        JOIN volume ON volume.id = folder.volumeId
        """
}
