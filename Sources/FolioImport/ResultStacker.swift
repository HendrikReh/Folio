import FolioCatalog
import FolioCore
import Foundation
import GRDB

/// The programs whose files count as results of a RAW: the RAW developers set up, and DxO
/// PureRAW also on a Mac that does not have it.
struct ResultMakers: Sendable {
    let developers: [ExternalDeveloper]

    init(_ db: Database) throws {
        developers = try ExternalDeveloper.fetchAll(db).filter { $0.input == .original }
    }

    func include(_ software: String?) -> Bool {
        guard let software else { return false }
        return ExternalDeveloper.isPureRAW(software) || developers.contains { $0.wrote(software) }
    }

    func ids(for software: String) -> Set<Int64> {
        Set(developers.filter { $0.wrote(software) }.compactMap(\.id))
    }
}

/// Stacks what a RAW developer wrote on the RAW it was made from, wherever the two lie and
/// whichever came into the catalog first.
///
/// The program name in the file tells a result, together with the file name and the capture
/// time. Those two alone would also fit the camera's JPEG or an export. Folio's own exports
/// name Folio, also those of a photo another program developed.
struct ResultStacker: Sendable {
    /// The photos an import has just read.
    struct Incoming: Sendable {
        var assetIds: Set<Int64> = []
        /// The program in the file, for those that are results.
        var software: [Int64: String] = [:]
    }

    struct Outcome: Sendable, Equatable {
        var stacked = 0
        /// Results that fit several RAWs equally well and were left alone.
        var ambiguous: [String] = []
    }

    let catalog: Catalog
    /// There for the tests, like `now`.
    var volumeRoot: @Sendable (String) -> URL? = { VolumeLocator.rootURL(forVolumeUUID: $0) }
    var now: @Sendable () -> Date = { .now }

    private struct Candidate {
        var photo: ResultOriginal
        var name: String
        var raws: [ResultMatcher.Original]
    }

    /// Looks at the pairs a photo of `incoming` belongs to, or without it at the whole
    /// catalog. A photo that was developed from another one already is left alone, also if
    /// the user has dissolved the stack since.
    func stack(_ incoming: Incoming? = nil) async throws -> Outcome {
        var outcome = Outcome()
        let (makers, photos) = try await catalog.dbPool.read { db in
            (try ResultMakers(db), try ResultOriginal.fetchAll(db))
        }
        var rawsByName: [String: [ResultMatcher.Original]] = [:]
        for photo in photos where photo.isRaw {
            let raw = ResultMatcher.Original(photo)
            rawsByName[raw.baseName, default: []].append(raw)
        }

        var software = incoming?.software ?? [:]
        var candidates: [Candidate] = []
        for photo in photos where Self.canBeResult(photo.fileName) {
            let isNew = incoming?.assetIds.contains(photo.assetId) ?? false
            if isNew, software[photo.assetId] == nil { continue }
            let name = ResultMatcher.fold(photo.fileName)
            let raws = ResultMatcher.candidateNames(for: name).flatMap { rawsByName[$0] ?? [] }
                .filter { $0.assetId != photo.assetId }
            guard !raws.isEmpty else { continue }
            if !isNew {
                if let incoming, !raws.contains(where: { incoming.assetIds.contains($0.assetId) }) { continue }
                if Self.isCameraJPEG(photo, of: raws, named: name) { continue }
            }
            candidates.append(Candidate(photo: photo, name: name, raws: raws))
        }

        let known = incoming?.assetIds ?? []
        let unread = candidates.map(\.photo).filter { !known.contains($0.assetId) }
        software.merge(try await programs(in: unread)) { $1 }
        candidates.removeAll { !makers.include(software[$0.photo.assetId]) }
        guard !candidates.isEmpty else { return outcome }

        // A DNG can be a RAW from the camera or a result itself, e.g. of an earlier run.
        let read = known.union(unread.map(\.assetId))
        let dngs = Set(candidates.flatMap(\.raws).map(\.assetId)).subtracting(read)
        software.merge(
            try await programs(in: photos.filter { dngs.contains($0.assetId) && Self.canBeResult($0.fileName) })
        ) { $1 }

        var pairs: [(result: ResultOriginal, raw: Int64, developers: Set<Int64>)] = []
        for candidate in candidates {
            let photo = candidate.photo
            let raws = candidate.raws.filter { !makers.include(software[$0.assetId]) }
            switch ResultMatcher.match(
                resultName: candidate.name, captureTime: photo.captureTime, among: raws, near: photo.nearbyFolders)
            {
            case .none: continue
            case .ambiguous: outcome.ambiguous.append(photo.fileName)
            case .original(let raw):
                pairs.append((photo, raw, software[photo.assetId].map(makers.ids) ?? []))
            }
        }
        guard !pairs.isEmpty else { return outcome }

        // The latest result comes last and so lies on top.
        let ordered = pairs.sorted { ($0.result.mtime, $0.result.fileName) < ($1.result.mtime, $1.result.fileName) }
        let now = now()
        try await catalog.dbPool.write { db in
            let handoffs = try ExternalHandoff.fetchAll(db)
            for pair in ordered {
                try PhotoStack.attach(db, result: pair.result.assetId, to: pair.raw)
                // It came another way than the one Folio watches.
                let served = handoffs.filter {
                    $0.assetId == pair.raw && pair.developers.contains($0.developerId)
                        && $0.sentAt.addingTimeInterval(-2) <= pair.result.mtime
                }
                try ExternalHandoff.markCollected(db, ids: served.map(\.id), at: now)
            }
        }
        outcome.stacked = ordered.count
        return outcome
    }

    /// The program each file names. Files that cannot be reached or read are left out.
    private func programs(in photos: [ResultOriginal]) async throws -> [Int64: String] {
        var roots = VolumeRoots(locate: volumeRoot)
        let files = photos.compactMap { photo in
            roots.root(for: photo.volumeUUID).map { (id: photo.assetId, url: $0.appending(path: photo.relativePath)) }
        }
        let programs = try await PictureWork.map(files, qos: .userInitiated) { ImageReader.software(of: $0.url) }
        return Dictionary(uniqueKeysWithValues: zip(files.map(\.id), programs).compactMap { id, name in name.map { (id, $0) } })
    }

    private static func canBeResult(_ fileName: String) -> Bool {
        let pathExtension = (fileName as NSString).pathExtension.lowercased()
        return ExternalDeveloper.ResultType.allCases.contains { $0.extensions.contains(pathExtension) }
    }

    /// The JPEG the camera wrote with the RAW. In a large library there are too many to
    /// open each.
    static func isCameraJPEG(_ photo: ResultOriginal, of raws: [ResultMatcher.Original], named name: String) -> Bool {
        let pathExtension = (photo.fileName as NSString).pathExtension.lowercased()
        return ExternalDeveloper.ResultType.jpeg.extensions.contains(pathExtension)
            && raws.contains { $0.baseName == name && $0.directoryKey == photo.directoryKey }
    }
}

extension ResultOriginal {
    var isRaw: Bool { SupportedFormats.raw.contains((fileName as NSString).pathExtension.lowercased()) }

    var directoryKey: String { ResultMatcher.directoryKey(volumeUUID, folderPath) }

    /// The photo's own folder and the one above it: where its original most likely lies.
    var nearbyFolders: Set<String> { ResultMatcher.nearbyFolders(volumeUUID, folderPath) }
}
