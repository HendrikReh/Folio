import FolioCatalog
import FolioCore
import Foundation
import ImageIO

/// What a run of `EditRenderer` did.
public struct EditRenderResult: Sendable, Equatable {
    /// Photos whose previews now show their develop settings.
    public var rendered = 0
    /// Photos that wait because their volume is not connected.
    public var offline = 0
    public var failed = 0
    public var failures: [String] = []

    public init() {}

    public var total: Int { rendered + offline + failed }

    public var summary: String {
        var parts: [String] = []
        if rendered > 0 {
            parts.append(
                L10n.text(
                    rendered == 1 ? "1 entwickeltes Foto neu gerendert" : "\(rendered) entwickelte Fotos neu gerendert",
                    en: rendered == 1 ? "1 developed photo rendered" : "\(rendered) developed photos rendered"))
        }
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

/// Makes the thumbnail and the standard preview of developed photos again, so the grid
/// and the loupe show them as developed. It works off the photos whose settings
/// changed since their previews were made (`Edit.pending`). A photo on a volume that
/// is not connected stays pending until a run finds its volume, unless it has a smart
/// preview to develop from. Originals are only read.
public struct EditRenderer: Sendable {
    public let catalog: Catalog
    private let volumeRoot: @Sendable (String) -> URL?

    public init(
        catalog: Catalog,
        volumeRoot: @escaping @Sendable (String) -> URL? = { VolumeLocator.rootURL(forVolumeUUID: $0) }
    ) {
        self.catalog = catalog
        self.volumeRoot = volumeRoot
    }

    public func run(
        progress report: @escaping @Sendable (EditRenderResult) -> Void = { _ in }
    ) async throws -> EditRenderResult {
        var result = EditRenderResult()
        let previews = catalog.previews
        var roots: [String: URL?] = [:]
        var cursor: Int64 = 0

        while true {
            try Task.checkCancellation()
            let after = cursor
            let batch = try await catalog.dbPool.read { db in try Edit.pending(db, after: after, limit: 8) }
            guard let last = batch.last else { break }
            cursor = last.assetId

            for pending in batch {
                try Task.checkCancellation()
                let root: URL?
                if let known = roots[pending.volumeUUID] {
                    root = known
                } else {
                    root = volumeRoot(pending.volumeUUID)
                    roots[pending.volumeUUID] = .some(root)
                }
                let original = root?.appending(path: pending.relativePath, directoryHint: .notDirectory)
                let source = Self.source(for: pending, original: original, previews: previews)
                guard let source else {
                    if root == nil {
                        // Neither the original nor a smart preview: it waits.
                        result.offline += 1
                        continue
                    }
                    result.failed += 1
                    if result.failures.count < 50 {
                        result.failures.append(
                            L10n.text(
                                "\(pending.fileName): Original nicht gefunden",
                                en: "\(pending.fileName): original not found"))
                    }
                    try await markRendered(pending)
                    continue
                }
                do {
                    try await PictureWork.run {
                        try Self.render(pending, from: source, previews: previews)
                    }
                    result.rendered += 1
                } catch {
                    // It would fail again every time, so it does not stay pending.
                    result.failed += 1
                    if result.failures.count < 50 { result.failures.append(error.localizedDescription) }
                }
                try await markRendered(pending)
                report(result)
            }
        }
        report(result)
        return result
    }

    private func markRendered(_ pending: Edit.Pending) async throws {
        try await catalog.dbPool.write { db in
            try Edit.markRendered(db, assetId: pending.assetId, updatedAt: pending.updatedAt)
        }
    }

    /// Where the picture is developed from: the original if it is there, else the
    /// smart preview.
    static func source(for pending: Edit.Pending, original: URL?, previews: PreviewStore) -> (url: URL, isStandIn: Bool)? {
        if let original, FileManager.default.fileExists(atPath: original.path) {
            return (original, false)
        }
        let smart = previews.smartURL(for: pending.uuid)
        if FileManager.default.fileExists(atPath: smart.path) {
            return (smart, true)
        }
        return nil
    }

    /// Writes the thumbnail and the standard preview of one photo. The full-size
    /// preview goes: the loupe makes it again when it is asked for.
    static func render(_ pending: Edit.Pending, from source: (url: URL, isStandIn: Bool), previews: PreviewStore) throws {
        let settings = pending.settings
        guard !settings.isNeutral else {
            // Back to how it came: the same thumbnail an import writes.
            let file = try ImageReader.openSource(source.url)
            try ImageReader.writeThumbnail(
                from: file, url: source.url, to: previews.thumbnailURL(for: pending.uuid), maxPixelSize: 320)
            previews.remove([.standard, .full], for: pending.uuid)
            return
        }
        try writeDeveloped(uuid: pending.uuid, settings: settings, from: source, previews: previews)
        previews.remove([.full], for: pending.uuid)
    }

    /// Writes the thumbnail and the standard preview of a developed photo from one
    /// render: the thumbnail is the standard preview made smaller, so the two agree.
    static func writeDeveloped(
        uuid: String, settings: DevelopSettings, from source: (url: URL, isStandIn: Bool), previews: PreviewStore
    ) throws {
        guard
            let standard = PreviewRenderer.developed(
                source.url, settings: settings, maxPixelSize: PreviewStore.standardPixelSize,
                isStandIn: source.isStandIn),
            let thumbnail = PreviewRenderer.scaled(standard, maxPixelSize: 320)
        else {
            throw ImportError.unreadableImage(source.url)
        }
        try PreviewRenderer.store(standard, as: .standard, for: uuid, in: previews)
        try PreviewRenderer.store(thumbnail, as: .thumbnail, for: uuid, in: previews)
    }
}
