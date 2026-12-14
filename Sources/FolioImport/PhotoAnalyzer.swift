import FolioCatalog
import FolioCore
import Foundation
import Vision

public struct AnalysisResult: Sendable, Equatable {
    public var analysed = 0
    /// Photos whose thumbnail could not be read. They count as looked at.
    public var failed = 0
    public var total = 0

    public init() {}

    public var fraction: Double { total > 0 ? Double(analysed + failed) / Double(total) : 0 }

    public var summary: String {
        var parts = [
            L10n.text(
                analysed == 1 ? "1 Foto analysiert" : "\(analysed) Fotos analysiert",
                en: analysed == 1 ? "1 photo analysed" : "\(analysed) photos analysed")
        ]
        if failed > 0 {
            parts.append(L10n.text("\(failed) nicht lesbar", en: "\(failed) not readable"))
        }
        return parts.joined(separator: " · ")
    }
}

/// Looks at the thumbnail of every photo that was not looked at yet and keeps what
/// it finds in the catalog: a feature print to find similar pictures with, and the
/// number of faces. It needs no original and nothing leaves the Mac. A cancelled run
/// goes on next time where it stopped.
///
/// Faces are counted on the thumbnail, so small faces in a wide picture are missed.
public struct PhotoAnalyzer: Sendable {
    public let catalog: Catalog
    /// Thumbnails looked at at the same time.
    static let parallel = 4
    static let batchSize = 48

    public init(catalog: Catalog) {
        self.catalog = catalog
    }

    public func run(progress report: @escaping @Sendable (AnalysisResult) -> Void = { _ in }) async throws
        -> AnalysisResult
    {
        var result = AnalysisResult()
        result.total = try await catalog.dbPool.read { try PhotoAnalysis.pendingCount($0) }
        report(result)
        let previews = catalog.previews

        while !Task.isCancelled {
            let batch = try await catalog.dbPool.read { try PhotoAnalysis.pending($0, limit: Self.batchSize) }
            if batch.isEmpty { break }

            var found: [(assetId: Int64, finding: Finding?)] = []
            var waiting = batch[...]
            await withTaskGroup(of: (Int64, Finding?).self) { group in
                func add() {
                    guard let next = waiting.popFirst() else { return }
                    let url = previews.thumbnailURL(for: next.uuid)
                    group.addTask { (next.assetId, Self.analyse(url)) }
                }
                for _ in 0..<Self.parallel { add() }
                for await (assetId, finding) in group {
                    found.append((assetId, finding))
                    if !Task.isCancelled { add() }
                }
            }
            if Task.isCancelled { break }

            let rows = found
            try await catalog.dbPool.write { db in
                for row in rows {
                    try PhotoAnalysis.save(
                        db, assetId: row.assetId, featurePrint: row.finding?.featurePrint,
                        faceCount: row.finding?.faceCount ?? 0)
                }
            }
            result.analysed += rows.filter { $0.finding != nil }.count
            result.failed += rows.filter { $0.finding == nil }.count
            report(result)
        }
        return result
    }

    struct Finding: Sendable {
        var featurePrint: Data?
        var faceCount: Int
    }

    /// Nil if the picture cannot be read.
    static func analyse(_ url: URL) -> Finding? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let print = VNGenerateImageFeaturePrintRequest()
        let faces = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(url: url)
        guard (try? handler.perform([print, faces])) != nil else { return nil }
        var packed: Data?
        if let observation = print.results?.first, observation.elementType == .float {
            let vector = observation.data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
            packed = PhotoAnalysis.pack(vector)
        }
        return Finding(featurePrint: packed, faceCount: faces.results?.count ?? 0)
    }
}
