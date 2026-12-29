import FolioCatalog
import FolioCore
import FolioRender
import Foundation

/// What a run of `OriginalChecker` found, and how far it is while it runs.
public struct OriginalCheckResult: BatchResult, Sendable, Equatable {
    /// How many photos the run was asked for.
    public var total = 0
    /// Originals whose check told something, the damaged ones among them.
    public var checked = 0
    public var damaged = BatchErrors()
    /// Originals the catalog had as damaged and that are intact now.
    public var recovered = 0
    /// Originals in a format Folio cannot check.
    public var unsupported = 0
    /// Photos on volumes that are not connected. The catalog keeps what it knows of them.
    public var offline = 0
    /// Originals that are missing or cannot be read.
    public var errors = BatchErrors()
    public var isFinished = false

    public init() {}

    public var done: Int { checked + unsupported + offline + failed }

    public var summary: String {
        guard isFinished else {
            var text = L10n.text("Prüfe Originale … \(done) von \(total)", en: "Checking originals … \(done) of \(total)")
            if damaged.count > 0 { text += " · \(damagedText)" }
            return text
        }
        var parts = [
            L10n.text(
                checked == 1 ? "1 Original geprüft" : "\(checked) Originale geprüft",
                en: checked == 1 ? "1 original checked" : "\(checked) originals checked"),
            damaged.count == 0 ? L10n.text("kein Schaden gefunden", en: "no damage found") : damagedText,
        ]
        if recovered > 0 {
            parts.append(L10n.text("\(recovered) nicht mehr beschädigt", en: "\(recovered) no longer damaged"))
        }
        if unsupported > 0 {
            parts.append(L10n.text("\(unsupported) nicht prüfbar", en: "\(unsupported) cannot be checked"))
        }
        if offline > 0 {
            parts.append(
                L10n.text(
                    "\(offline) übersprungen, Laufwerk nicht angeschlossen",
                    en: "\(offline) skipped, volume not connected"))
        }
        if let errors = errors.text { parts.append(errors) }
        return parts.joined(separator: " · ")
    }

    private var damagedText: String {
        L10n.text("\(damaged.count) beschädigt", en: "\(damaged.count) damaged")
    }
}

/// Checks the originals of photos that are in the catalog already and notes which are
/// damaged: an import only looks at files that are new or changed, and does not read the
/// RAW data. Originals are only read.
public struct OriginalChecker: Sendable {
    public let catalog: Catalog
    public var depth = OriginalCheck.Depth.everything
    /// How many originals are read at once.
    public var concurrency = PictureWork.backgroundLimit

    private let volumeRoot: @Sendable (String) -> URL?

    /// `volumeRoot` is there for the tests.
    public init(
        catalog: Catalog,
        volumeRoot: @escaping @Sendable (String) -> URL? = { VolumeLocator.rootURL(forVolumeUUID: $0) }
    ) {
        self.catalog = catalog
        self.volumeRoot = volumeRoot
    }

    public func run(
        assetIds: [Int64],
        progress report: @escaping @Sendable (OriginalCheckResult) -> Void = { _ in }
    ) async throws -> OriginalCheckResult {
        var result = OriginalCheckResult()
        result.total = assetIds.count
        report(result)

        var roots = VolumeRoots(locate: volumeRoot)
        let batchSize = max(1, concurrency) * 8
        for start in stride(from: 0, to: assetIds.count, by: batchSize) {
            try Task.checkCancellation()
            let chunk = Array(assetIds[start..<min(start + batchSize, assetIds.count)])
            let files = try await catalog.dbPool.read { db in try AssetFile.fetch(db, assetIds: chunk) }
            // A photo that left the catalog meanwhile is nothing to do.
            result.total -= chunk.count - files.count

            var work: [(file: AssetFile, url: URL)] = []
            for file in files {
                if let root = roots.root(for: file.volumeUUID) {
                    work.append((file, root.appending(path: file.relativePath, directoryHint: .notDirectory)))
                } else {
                    result.offline += 1
                }
            }
            let depth = depth
            // As for an import: at the default priority a busy Mac takes up to three times
            // as long, and a large library already takes half an hour.
            let outcomes = try await PictureWork.map(work, limit: concurrency, qos: .userInitiated) { item in
                Result { try OriginalCheck.run(item.url, depth: depth) }
            }

            var changes: [(assetId: Int64, damage: FileDamage?)] = []
            for (item, outcome) in zip(work, outcomes) {
                let file = item.file
                switch outcome {
                case .failure(let error):
                    // It says nothing about the file: the drive may just have been unplugged.
                    result.errors.add(
                        FileManager.default.fileExists(atPath: item.url.path)
                            ? "\(file.fileName): \(error.localizedDescription)"
                            : L10n.text(
                                "\(file.fileName): Original nicht gefunden", en: "\(file.fileName): original not found"))
                    continue
                case .success(.unsupported): result.unsupported += 1
                case .success: result.checked += 1
                }
                let finding = try outcome.get().finding
                if let finding { result.damaged.add(finding.message(for: file.fileName)) }
                if finding == nil, depth == .structure, file.damage == .corrupt {
                    // Without reading the RAW data nobody can say that they are intact again.
                    result.damaged.add(OriginalCheck.Finding(damage: .corrupt).message(for: file.fileName))
                    continue
                }
                if finding?.damage != file.damage { changes.append((file.assetId, finding?.damage)) }
                if finding == nil, file.damage != nil { result.recovered += 1 }
            }
            if !changes.isEmpty {
                let changes = changes
                try await catalog.dbPool.write { db in
                    for change in changes {
                        try Asset.setDamage(db, assetId: change.assetId, damage: change.damage)
                    }
                }
            }
            report(result)
        }

        result.isFinished = true
        report(result)
        return result
    }
}
