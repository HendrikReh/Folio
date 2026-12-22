import Foundation

/// Remembers where volumes are mounted during one pass over the catalog, so that each
/// volume is looked up once and not for every photo. A volume that is not connected is
/// remembered as well. Make a new one for each pass: volumes come and go in between.
public struct VolumeRoots {
    private let locate: (String) -> URL?
    private var known: [String: URL?] = [:]

    public init(locate: @escaping (String) -> URL?) {
        self.locate = locate
    }

    /// Root of the volume with this UUID, or nil if it was not connected when first asked.
    public mutating func root(for uuid: String) -> URL? {
        if let root = known[uuid] { return root }
        let root = locate(uuid)
        known[uuid] = .some(root)
        return root
    }
}
