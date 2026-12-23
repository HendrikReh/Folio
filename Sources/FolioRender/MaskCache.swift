import CoreImage
import Foundation

/// Keeps the masks found in the last pictures. `SubjectMask` and `SkyMask` each have one,
/// so both follow the same rules: a picture is searched once however many renders ask
/// for it at the same time, a file that changed is searched again, and "nothing found"
/// is a result worth keeping, while a search that failed is not.
final class MaskCache: @unchecked Sendable {
    /// One file version. Its lock is held during the search, so that others who want the
    /// same picture wait for the result, while other pictures are searched meanwhile.
    private final class Entry {
        let lock = NSLock()
        /// Nil until the search has finished.
        var result: CIImage??
    }

    private let lock = NSLock()
    private let entries = NSCache<NSString, Entry>()

    init() {
        entries.countLimit = 12
    }

    /// The mask of this file, or nil if the search finds nothing.
    func mask(for url: URL, search: () throws -> CIImage?) throws -> CIImage? {
        let entry = entry(for: try Self.key(for: url))
        return try entry.lock.withLock {
            if let known = entry.result { return known }
            let found = try autoreleasepool { try search() }
            entry.result = .some(found)
            return found
        }
    }

    func set(_ mask: CIImage?, for url: URL) throws {
        let entry = entry(for: try Self.key(for: url))
        entry.lock.withLock { entry.result = .some(mask) }
    }

    private func entry(for key: NSString) -> Entry {
        lock.withLock {
            if let known = entries.object(forKey: key) { return known }
            let new = Entry()
            entries.setObject(new, forKey: key)
            return new
        }
    }

    /// Path, size and date. A URL remembers what it once read about its file, so a new
    /// one is asked.
    private static func key(for url: URL) throws -> NSString {
        let url = URL(fileURLWithPath: url.path)
        let values = try url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        return "\(url.path)|\(values.fileSize ?? 0)|\(values.contentModificationDate?.timeIntervalSinceReferenceDate ?? 0)" as NSString
    }
}
