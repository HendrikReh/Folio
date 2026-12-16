import FolioCatalog
import FolioCore
import Foundation
import ImageIO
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
/// faces, each with where it is and a feature print of its own, which the user can name
/// (`People`). It needs no original and nothing leaves the Mac. A cancelled run goes on
/// next time where it stopped. Photos analysed before faces were kept, and that have
/// faces, get their faces looked for again after the others.
///
/// Faces are looked for on the standard preview if the photo has one, else on the
/// thumbnail, where small faces in a wide picture are missed and the feature prints of
/// those found say less.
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
        result.total = try await catalog.dbPool.read {
            try PhotoAnalysis.pendingCount($0) + People.pendingFacesCount($0)
        }
        report(result)
        let previews = catalog.previews

        // First the photos never looked at, then the faces of those only counted.
        for onlyFaces in [false, true] {
            while !Task.isCancelled {
                let batch = try await catalog.dbPool.read { db in
                    onlyFaces
                        ? try People.pendingFaces(db, limit: Self.batchSize)
                        : try PhotoAnalysis.pending(db, limit: Self.batchSize)
                }
                if batch.isEmpty { break }

                var found: [(assetId: Int64, finding: Finding?)] = []
                var waiting = batch[...]
                await withTaskGroup(of: (Int64, Finding?).self) { group in
                    func add() {
                        guard let next = waiting.popFirst() else { return }
                        let thumbnail = previews.thumbnailURL(for: next.uuid)
                        let standard = previews.url(for: next.uuid, level: .standard)
                        group.addTask {
                            let larger = FileManager.default.fileExists(atPath: standard.path) ? standard : nil
                            let finding =
                                onlyFaces
                                ? Self.faces(in: larger ?? thumbnail).map { Finding(featurePrint: nil, faces: $0) }
                                : Self.analyse(thumbnail: thumbnail, larger: larger)
                            return (next.assetId, finding)
                        }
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
                        if !onlyFaces {
                            try PhotoAnalysis.save(
                                db, assetId: row.assetId, featurePrint: row.finding?.featurePrint,
                                faceCount: row.finding?.faces.count ?? 0)
                        }
                        if let finding = row.finding {
                            try People.keep(db, assetId: row.assetId, faces: finding.faces)
                        } else {
                            // Not readable: the photo keeps what it has and is not tried again.
                            try People.markFacesKept(db, assetId: row.assetId)
                        }
                    }
                }
                result.analysed += rows.filter { $0.finding != nil }.count
                result.failed += rows.filter { $0.finding == nil }.count
                report(result)
            }
        }
        return result
    }

    struct Finding: Sendable {
        var featurePrint: Data?
        var faces: [People.FoundFace]
    }

    /// The thumbnail's feature print, and the faces on `larger` if there is such a
    /// picture, else on the thumbnail. Nil if the thumbnail cannot be read.
    static func analyse(thumbnail: URL, larger: URL?) -> Finding? {
        guard FileManager.default.fileExists(atPath: thumbnail.path) else { return nil }
        let print = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(url: thumbnail)
        guard (try? handler.perform([print])) != nil else { return nil }
        let faces = Self.faces(in: larger ?? thumbnail) ?? (larger.flatMap { _ in Self.faces(in: thumbnail) } ?? [])
        return Finding(featurePrint: print.results?.first.flatMap(packed), faces: faces)
    }

    /// The faces on the picture at `url`, with a feature print of each. Nil if the
    /// picture cannot be read.
    static func faces(in url: URL) -> [People.FoundFace]? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let picture = CGImageSourceCreateThumbnailAtIndex(
                source, 0,
                [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 4096,
                ] as CFDictionary)
        else { return nil }
        let request = VNDetectFaceRectanglesRequest()
        guard (try? VNImageRequestHandler(cgImage: picture).perform([request])) != nil else { return nil }
        let width = Double(picture.width)
        let height = Double(picture.height)
        return (request.results ?? []).map { observation in
            // Vision counts from the bottom left.
            let box = observation.boundingBox
            let rect = CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
            // The feature print looks at the face with a little of the head around it.
            let around = rect.insetBy(dx: -rect.width * 0.25, dy: -rect.height * 0.25)
                .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            let pixels = CGRect(
                x: around.minX * width, y: around.minY * height, width: around.width * width,
                height: around.height * height
            ).integral
            var print: Data?
            if pixels.width >= 24, pixels.height >= 24, let crop = picture.cropping(to: pixels) {
                let request = VNGenerateImageFeaturePrintRequest()
                if (try? VNImageRequestHandler(cgImage: crop).perform([request])) != nil {
                    print = request.results?.first.flatMap(packed)
                }
            }
            return People.FoundFace(rect: rect, featurePrint: print)
        }
    }

    private static func packed(_ observation: VNFeaturePrintObservation) -> Data? {
        guard observation.elementType == .float else { return nil }
        let vector = observation.data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        return PhotoAnalysis.pack(vector)
    }
}
