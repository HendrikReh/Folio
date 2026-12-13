import Foundation

/// Finds where a volume is mounted right now. Catalogs store folders relative to
/// their volume and identify the volume by UUID, so this is the way back to a file.
public enum VolumeLocator {
    /// Root of the mounted volume with this UUID, or nil if it is not connected.
    public static func rootURL(forVolumeUUID uuid: String) -> URL? {
        let keys: [URLResourceKey] = [.volumeUUIDStringKey]
        let volumes =
            FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: []) ?? []
        return volumes.first { url in
            (try? url.resourceValues(forKeys: Set(keys)))?.volumeUUIDString == uuid
        }
    }

    /// The file at `relativePath` on that volume, or nil if the volume is not connected
    /// or the file is gone.
    public static func fileURL(volumeUUID: String, relativePath: String) -> URL? {
        guard let root = rootURL(forVolumeUUID: volumeUUID) else { return nil }
        let url = root.appending(path: relativePath, directoryHint: .notDirectory)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}
