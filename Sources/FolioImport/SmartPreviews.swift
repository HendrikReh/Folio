import FolioCatalog
import FolioCore
import FolioRender
import Foundation
import ImageIO
import UniformTypeIdentifiers

public struct SmartPreviewResult: Sendable, Equatable {
    public var created = 0
    public var existing = 0
    /// Photos on volumes that are not connected.
    public var offline = 0
    public var failed = 0
    public var failures: [String] = []
    public var total = 0

    public init() {}

    public var summary: String {
        var parts = [
            L10n.text(
                created == 1 ? "1 Smart-Vorschau erstellt" : "\(created) Smart-Vorschauen erstellt",
                en: created == 1 ? "1 smart preview made" : "\(created) smart previews made")
        ]
        if existing > 0 {
            parts.append(L10n.text("\(existing) schon vorhanden", en: "\(existing) there already"))
        }
        if offline > 0 {
            parts.append(L10n.text("\(offline) nicht erreichbar", en: "\(offline) not reachable"))
        }
        if failed > 0 {
            parts.append(L10n.text("\(failed) Fehler", en: failed == 1 ? "1 error" : "\(failed) errors"))
        }
        return parts.joined(separator: " · ")
    }
}

/// Makes smart previews: a copy of the photo as it came, 2560 pixels on the long
/// edge with more than 8 bits per channel, that stands in for the original while its
/// volume is away. The develop view, the previews of developed photos and the export
/// work from it then. Smart previews are made on request only and never cleared by
/// the cache bounds.
public struct SmartPreviewGenerator: Sendable {
    public static let pixelSize = 2560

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
        assetIds: [Int64],
        progress report: @escaping @Sendable (SmartPreviewResult) -> Void = { _ in }
    ) async throws -> SmartPreviewResult {
        var result = SmartPreviewResult()
        result.total = assetIds.count
        let previews = catalog.previews
        var roots: [String: URL?] = [:]

        for start in stride(from: 0, to: assetIds.count, by: 64) {
            let chunk = Array(assetIds[start..<min(start + 64, assetIds.count)])
            let files = try await catalog.dbPool.read { db in try AssetFile.fetch(db, assetIds: chunk) }
            for file in files {
                try Task.checkCancellation()
                if previews.hasSmart(for: file.uuid) {
                    result.existing += 1
                    continue
                }
                let root: URL?
                if let known = roots[file.volumeUUID] {
                    root = known
                } else {
                    root = volumeRoot(file.volumeUUID)
                    roots[file.volumeUUID] = .some(root)
                }
                guard let original = root?.appending(path: file.relativePath, directoryHint: .notDirectory),
                    FileManager.default.fileExists(atPath: original.path)
                else {
                    result.offline += 1
                    continue
                }
                do {
                    let destination = previews.smartURL(for: file.uuid)
                    try await Task.detached(priority: .utility) {
                        try Self.write(original, to: destination)
                    }.value
                    result.created += 1
                } catch {
                    result.failed += 1
                    if result.failures.count < 50 { result.failures.append(error.localizedDescription) }
                }
                report(result)
            }
        }
        report(result)
        return result
    }

    /// Renders the file as it came and writes it as HEIC, under a temporary name first.
    static func write(_ original: URL, to destination: URL) throws {
        guard let source = RenderSource(url: original),
            let rendered = RenderEngine.shared.develop(
                source, settings: DevelopSettings(), options: RenderOptions(maxPixelSize: pixelSize), deep: true)
        else {
            throw ImportError.unreadableImage(original)
        }
        let directory = destination.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let temporary = directory.appending(path: ".\(UUID().uuidString).heic", directoryHint: .notDirectory)
        guard
            let output = CGImageDestinationCreateWithURL(temporary as CFURL, UTType.heic.identifier as CFString, 1, nil)
        else {
            throw ImportError.previewFailed(original)
        }
        CGImageDestinationAddImage(
            output, rendered.image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(output) else {
            try? FileManager.default.removeItem(at: temporary)
            throw ImportError.previewFailed(original)
        }
        _ = try FileManager.default.replaceItemAt(destination, withItemAt: temporary)
    }
}
