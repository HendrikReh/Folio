import Foundation

/// Locates cached previews inside a catalog package.
///
/// Files are fanned out over two directory levels so no folder holds more
/// than a few hundred entries, even with 100,000+ photos.
public struct PreviewStore: Sendable, Hashable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    public func thumbnailURL(for assetUUID: String) -> URL {
        let id = assetUUID.lowercased()
        let first = String(id.prefix(2))
        let second = String(id.dropFirst(2).prefix(2))
        return root
            .appending(path: "thumb", directoryHint: .isDirectory)
            .appending(path: first, directoryHint: .isDirectory)
            .appending(path: second, directoryHint: .isDirectory)
            .appending(path: "\(id).heic", directoryHint: .notDirectory)
    }
}
