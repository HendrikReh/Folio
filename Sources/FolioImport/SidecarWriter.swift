import Darwin
import FolioCatalog
import FolioCore
import Foundation

public struct SidecarWriteResult: Sendable, Equatable {
    public var written = 0
    /// Photos on volumes that are not connected. They stay on the list.
    public var offline = 0
    public var failed = 0
    public var failures: [String] = []

    public init() {}

    public var summary: String {
        var parts = [
            L10n.text(
                written == 1 ? "1 Sidecar geschrieben" : "\(written) Sidecars geschrieben",
                en: written == 1 ? "1 sidecar written" : "\(written) sidecars written")
        ]
        if offline > 0 {
            parts.append(
                L10n.text(
                    "\(offline) warten, Laufwerk nicht angeschlossen", en: "\(offline) waiting, volume not connected"))
        }
        if failed > 0 {
            parts.append(L10n.text("\(failed) Fehler", en: failed == 1 ? "1 error" : "\(failed) errors"))
        }
        return parts.joined(separator: " · ")
    }
}

/// Brings the XMP sidecars up to date: works off `SidecarQueue` and writes each
/// photo's rating, flag, keywords, develop settings, title, description and people
/// into the XMP file next to its original. It does nothing unless the user switched sidecars on. Originals are
/// never touched, what else a sidecar holds stays, and a photo without anything to
/// say gets no sidecar.
public struct SidecarWriter: Sendable {
    public let catalog: Catalog
    private let volumeRoot: @Sendable (String) -> URL?

    public init(
        catalog: Catalog,
        volumeRoot: @escaping @Sendable (String) -> URL? = { VolumeLocator.rootURL(forVolumeUUID: $0) }
    ) {
        self.catalog = catalog
        self.volumeRoot = volumeRoot
    }

    public func run() async throws -> SidecarWriteResult {
        var result = SidecarWriteResult()
        guard try await catalog.dbPool.read({ db in try SidecarQueue.isEnabled(db) }) else { return result }
        // A second process could publish an older snapshot *after* the first
        // process has acknowledged a newer one. Keep the lock across batches,
        // without holding a SQLite write transaction during file operations.
        let path = catalog.url.appending(path: ".sidecar-writer.lock").path
        let lock = Darwin.open(path, O_CREAT | O_RDWR | O_EXLOCK | O_NONBLOCK | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard lock >= 0 else {
            if errno == EWOULDBLOCK { throw SidecarWriterError.busy }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        defer { Darwin.close(lock) }

        var roots: [String: URL?] = [:]
        var cursor: Int64 = 0

        while true {
            try Task.checkCancellation()
            let after = cursor
            let batch = try await catalog.dbPool.read { db in try SidecarQueue.next(db, after: after, limit: 100) }
            guard let last = batch.last else { break }
            cursor = last.file.assetId
            var done: [SidecarContent] = []

            for content in batch {
                try Task.checkCancellation()
                let file = content.file
                let root: URL?
                if let known = roots[file.volumeUUID] {
                    root = known
                } else {
                    root = volumeRoot(file.volumeUUID)
                    roots[file.volumeUUID] = .some(root)
                }
                guard let root else {
                    result.offline += 1
                    continue
                }
                // Recheck even within a batch. Volume resolution itself can take
                // time and the switch may have changed in another process.
                guard try await catalog.dbPool.read({ db in try SidecarQueue.isEnabled(db) }) else { break }
                try Task.checkCancellation()
                let original = root.appending(path: file.relativePath, directoryHint: .notDirectory)
                do {
                    if try writeIfNeeded(content, for: original) { result.written += 1 }
                    done.append(content)
                } catch {
                    result.failed += 1
                    if result.failures.count < 50 { result.failures.append(error.localizedDescription) }
                }
            }
            if !done.isEmpty {
                let finished = done
                try await catalog.dbPool.write { db in try SidecarQueue.done(db, written: finished) }
            }
            guard try await catalog.dbPool.read({ db in try SidecarQueue.isEnabled(db) }) else { break }
        }
        return result
    }

    /// The only no-op is a photo with nothing to write and no existing sidecar.
    /// Missing originals and access errors leave the request pending for a retry.
    private func writeIfNeeded(_ content: SidecarContent, for original: URL) throws -> Bool {
        guard try original.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw SidecarError.unreadable(original)
        }
        let url = Sidecar.writeURL(for: original)
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else {
                throw SidecarError.unreadable(url)
            }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            if content.isEmpty { return false }
        }
        try Sidecar.write(content, to: url)
        return true
    }
}

private enum SidecarWriterError: LocalizedError {
    case busy

    var errorDescription: String? {
        L10n.text(
            "Für diesen Katalog werden bereits Sidecars geschrieben. Bitte später erneut versuchen.",
            en: "Sidecars are already being written for this catalog. Please try again later.")
    }
}
