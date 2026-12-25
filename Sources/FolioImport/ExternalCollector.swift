import FolioCatalog
import FolioCore
import Foundation
import GRDB

/// What looking for results of external developers came to.
public struct CollectResult: BatchResult, Sendable, Equatable {
    /// Results that are in the catalog now, stacked with their originals.
    public var collected = 0
    /// Files that changed moments ago: the developer may still be writing them.
    public var young = 0
    /// Files that fit several originals equally well and were left alone.
    public var ambiguous: [String] = []
    /// Files without an original in the catalog. Only counted by `collectAll`.
    public var unmatched = 0
    /// Files that could not be read or imported.
    public var errors = BatchErrors()
    /// Entries whose folder cannot be reached right now.
    public var offline = 0
    /// Entries given up because nothing came back in time.
    public var expired = 0
    /// Originals whose result is still awaited.
    public var waiting = 0

    public init() {}

    /// True if the result is worth a message.
    public var hasNews: Bool {
        collected > 0 || !ambiguous.isEmpty || failed > 0 || expired > 0
    }

    public var summary: String {
        var parts = [
            L10n.text(
                collected == 1 ? "1 Ergebnis abgeholt" : "\(collected) Ergebnisse abgeholt",
                en: collected == 1 ? "1 result collected" : "\(collected) results collected")
        ]
        if waiting > 0 {
            parts.append(L10n.text("\(waiting) stehen noch aus", en: "\(waiting) still awaited"))
        }
        if young > 0 {
            parts.append(L10n.text("\(young) werden noch geschrieben", en: "\(young) still being written"))
        }
        if !ambiguous.isEmpty {
            parts.append(
                L10n.text(
                    "\(ambiguous.count) nicht eindeutig zuzuordnen",
                    en: "\(ambiguous.count) fit more than one original"))
        }
        if unmatched > 0 {
            parts.append(L10n.text("\(unmatched) ohne Original im Katalog", en: "\(unmatched) without an original in the catalog"))
        }
        if offline > 0 {
            parts.append(L10n.text("\(offline) nicht erreichbar", en: "\(offline) not reachable"))
        }
        if expired > 0 {
            parts.append(L10n.text("\(expired) aufgegeben", en: "\(expired) given up"))
        }
        if let errors = errors.text { parts.append(errors) }
        return parts.joined(separator: " · ")
    }
}

/// Decides which original a result belongs to, by file name and capture time.
enum ResultMatcher {
    struct Original: Sendable, Hashable {
        var assetId: Int64
        /// The file name without extension, folded with `fold`.
        var baseName: String
        var captureTime: Date?
        /// Volume and folder, to tell originals of one folder from the rest.
        var directoryKey: String
        var isRaw = false
    }

    enum Match: Equatable {
        case none
        case original(Int64)
        case ambiguous
    }

    static func directoryKey(_ volumeUUID: String, _ folderPath: String) -> String {
        volumeUUID + "\u{1F}" + folderPath
    }

    /// The keys of a folder and of the one above it.
    static func nearbyFolders(_ volumeUUID: String, _ folderPath: String) -> Set<String> {
        [
            directoryKey(volumeUUID, folderPath),
            directoryKey(volumeUUID, (folderPath as NSString).deletingLastPathComponent),
        ]
    }

    /// A file name without its extension, composed and lowercased.
    static func fold(_ fileName: String) -> String {
        (fileName as NSString).deletingPathExtension.precomposedStringWithCanonicalMapping.lowercased()
    }

    /// True if `result` is `original` or continues it after a separator:
    /// `img_1234` fits `img_1234` and `img_1234-dxo_deepprime`, but not `img_12345`.
    static func extends(_ result: String, _ original: String) -> Bool {
        guard !original.isEmpty, result.hasPrefix(original) else { return false }
        guard let next = result.dropFirst(original.count).first else { return true }
        return !(next.isLetter || next.isNumber)
    }

    /// The names a result's original can have: the name itself and every part of it
    /// that ends before a separator, longest first.
    static func candidateNames(for result: String) -> [String] {
        var names = [result]
        var index = result.endIndex
        while index > result.startIndex {
            index = result.index(before: index)
            let character = result[index]
            if !(character.isLetter || character.isNumber), index > result.startIndex {
                names.append(String(result[..<index]))
            }
        }
        return names
    }

    /// Two capture times agree if they are at most two seconds apart, or apart by
    /// whole quarter hours up to fourteen hours: a developer may drop the time zone.
    static func timesAgree(_ first: Date, _ second: Date) -> Bool {
        let difference = abs(first.timeIntervalSince(second))
        let steps = (difference / 900).rounded()
        return steps * 900 <= 14 * 3_600 && abs(difference - steps * 900) <= 2
    }

    /// The original that fits best: the one with the longest name the result extends.
    /// Where both have a capture time it must agree. Among equally good ones a RAW comes
    /// before the camera's JPEG of the same shot, and then one in the `nearby` folders
    /// before a copy elsewhere. If several are left, there is no match.
    static func match(
        resultName: String, captureTime: Date?, among originals: [Original], near nearby: Set<String> = []
    ) -> Match {
        let fitting = originals.filter { original in
            guard extends(resultName, original.baseName) else { return false }
            if let captureTime, let other = original.captureTime { return timesAgree(captureTime, other) }
            return true
        }
        guard let longest = fitting.map(\.baseName.count).max() else { return .none }
        var best = fitting.filter { $0.baseName.count == longest }
        for isPreferred in [{ $0.isRaw }, { nearby.contains($0.directoryKey) }] as [(Original) -> Bool] {
            let preferred = best.filter(isPreferred)
            if !preferred.isEmpty { best = preferred }
        }
        let ids = Set(best.map(\.assetId))
        return ids.count == 1 ? .original(ids.first ?? 0) : .ambiguous
    }
}

extension ResultMatcher.Original {
    init(_ photo: ResultOriginal) {
        self.init(
            assetId: photo.assetId, baseName: ResultMatcher.fold(photo.fileName), captureTime: photo.captureTime,
            directoryKey: photo.directoryKey, isRaw: photo.isRaw)
    }
}

/// Brings what external developers wrote into the catalog: finds new files in the
/// folders where results are expected, decides which original each belongs to, imports
/// it and stacks it on that original. Like every import it leaves the files where
/// they are.
public struct ExternalCollector: Sendable {
    public let catalog: Catalog
    /// The largest preview the results should get, as for an import.
    public var previewLevel = PreviewLevel.thumbnail
    /// A file changed less than this many seconds ago waits for the next look.
    public var settleTime: TimeInterval = 5

    private let volumeRoot: @Sendable (String) -> URL?
    private let now: @Sendable () -> Date

    /// `volumeRoot` and `now` are there for the tests.
    public init(
        catalog: Catalog,
        volumeRoot: @escaping @Sendable (String) -> URL? = { VolumeLocator.rootURL(forVolumeUUID: $0) },
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.catalog = catalog
        self.volumeRoot = volumeRoot
        self.now = now
    }

    private struct Found {
        var url: URL
        var original: Int64
        var handoffs: [Int64]
    }

    private struct Listed {
        var url: URL
        var size: Int64
        var mtime: Date
        var name: String { url.lastPathComponent }
    }

    /// Looks for the results of the originals that are out. Only files written after
    /// an original was handed over count, so a camera JPEG beside a RAW is not taken
    /// for a result.
    public func collect() async throws -> CollectResult {
        let now = now()
        var result = CollectResult()
        let (expired, handoffs, developers) = try await catalog.dbPool.write { db in
            (
                try ExternalHandoff.expire(db, now: now), try ExternalHandoff.fetchAll(db),
                try ExternalDeveloper.fetchAll(db)
            )
        }
        result.expired = expired
        let developerById = Dictionary(developers.compactMap { d in d.id.map { ($0, d) } }, uniquingKeysWith: { a, _ in a })

        struct Entry {
            var handoff: ExternalHandoff
            var developer: ExternalDeveloper
            var originalURL: URL
            var original: ResultMatcher.Original
        }
        var groups: [String: [Entry]] = [:]
        var roots = VolumeRoots(locate: volumeRoot)
        for handoff in handoffs {
            guard let developer = developerById[handoff.developerId] else { continue }
            guard let root = roots.root(for: handoff.volumeUUID) else {
                if handoff.collectedAt == nil { result.offline += 1 }
                continue
            }
            let directory = root.appending(path: handoff.folderPath, directoryHint: .isDirectory)
            let folder = developer.outputFolder(forOriginalIn: directory).standardizedFileURL
            let entry = Entry(
                handoff: handoff, developer: developer,
                originalURL: directory.appending(path: handoff.fileName).standardizedFileURL,
                original: ResultMatcher.Original(
                    assetId: handoff.assetId, baseName: ResultMatcher.fold(handoff.fileName),
                    captureTime: handoff.captureTime, directoryKey: "",
                    isRaw: SupportedFormats.isRaw(directory.appending(path: handoff.fileName))))
            groups[folder.path, default: []].append(entry)
        }

        var found: [Found] = []
        for path in groups.keys.sorted() {
            let entries = groups[path] ?? []
            let folder = URL(filePath: path, directoryHint: .isDirectory)
            guard let files = Self.list(folder) else {
                // A subfolder the developer has not made yet is no reason for a note.
                continue
            }
            let known = try await knownFiles(in: folder)
            let excluded = try await excludedFiles(in: folder)
            // A copy in an image editor is followed on its own, see `EditedCopyTracker`.
            for file in files where known[file.name]?.isEditedCopy != true {
                let name = ResultMatcher.fold(file.name)
                let fitting = entries.filter { entry in
                    entry.developer.accepts(extension: file.url.pathExtension)
                        && file.mtime >= entry.handoff.sentAt.addingTimeInterval(-2)
                        && file.url.standardizedFileURL != entry.originalURL
                        && ResultMatcher.extends(name, entry.original.baseName)
                }
                guard !fitting.isEmpty else { continue }
                if now.timeIntervalSince(file.mtime) < settleTime {
                    result.young += 1
                    continue
                }
                if Self.isIn(known, file) || Self.isIn(excluded, file) { continue }
                guard let captureTime = Self.captureTime(of: file.url, errors: &result.errors) else { continue }
                switch ResultMatcher.match(
                    resultName: name, captureTime: captureTime.value, among: fitting.map(\.original))
                {
                case .none: continue
                case .ambiguous: result.ambiguous.append(file.name)
                case .original(let assetId):
                    found.append(
                        Found(
                            url: file.url, original: assetId,
                            handoffs: fitting.filter { $0.original.assetId == assetId }.map(\.handoff.id)))
                }
            }
        }

        try await take(found, into: &result, now: now)
        return result
    }

    /// Compares the developers' whole output folders with the catalog, so results
    /// from before Folio knew about them find their originals too. Beside the originals
    /// lie other photos of the same name, so there only a file that names its developer
    /// counts, and the same goes for photos that are in the catalog from anywhere else, see
    /// `ResultStacker`. Image editors are left out, as they write no results.
    public func collectAll() async throws -> CollectResult {
        let now = now()
        var result = CollectResult()
        let (makers, catalogOriginals) = try await catalog.dbPool.read { db in
            (try ResultMakers(db), try ResultOriginal.fetchAll(db))
        }
        var originalsByName: [String: [ResultMatcher.Original]] = [:]
        var directories: [String: (volumeUUID: String, folderPath: String)] = [:]
        for original in catalogOriginals {
            directories[original.directoryKey] = (original.volumeUUID, original.folderPath)
            let entry = ResultMatcher.Original(original)
            originalsByName[entry.baseName, default: []].append(entry)
        }

        var found: [Found] = []
        var besideOriginals: [URL] = []
        var seen = Set<String>()
        var roots = VolumeRoots(locate: volumeRoot)
        for developer in makers.developers {
            let isBeside = developer.outputKind == .besideOriginal
            // (output folder, the only directory its originals may be in)
            var folders: [(URL, String?)] = []
            switch developer.outputKind {
            case .fixedFolder:
                folders = [(developer.outputFolder(forOriginalIn: URL(filePath: "/")), nil)]
            case .subfolder, .besideOriginal:
                for (key, directory) in directories.sorted(by: { $0.key < $1.key }) {
                    guard let root = roots.root(for: directory.volumeUUID) else { continue }
                    let url = root.appending(path: directory.folderPath, directoryHint: .isDirectory)
                    folders.append((developer.outputFolder(forOriginalIn: url), key))
                }
            }

            for (folder, parentKey) in folders {
                guard let files = Self.list(folder), let volume = try? VolumeInfo(for: folder) else { continue }
                let ownPath = volume.relativePath(of: folder)
                let ownKey = ResultMatcher.directoryKey(volume.uuid, ownPath)
                let known = try await knownFiles(in: folder)
                let excluded = try await excludedFiles(in: folder)
                for file in files where developer.accepts(extension: file.url.pathExtension) {
                    // What is in the catalog already is looked at below.
                    if isBeside, known[file.name] != nil { continue }
                    guard seen.insert(file.url.standardizedFileURL.path).inserted else { continue }
                    if Self.isIn(known, file) || known[file.name]?.isEditedCopy == true { continue }
                    if Self.isIn(excluded, file) { continue }
                    if now.timeIntervalSince(file.mtime) < settleTime {
                        result.young += 1
                        continue
                    }
                    let name = ResultMatcher.fold(file.name)
                    let ownId = known[file.name]?.assetId
                    // Another result in the same folder is no original.
                    let candidates = ResultMatcher.candidateNames(for: name)
                        .flatMap { originalsByName[$0] ?? [] }
                        .filter { $0.assetId != ownId && (isBeside ? $0.isRaw : $0.directoryKey != ownKey) }
                        .filter { parentKey == nil || $0.directoryKey == parentKey }
                    if isBeside, candidates.isEmpty || !makers.include(ImageReader.software(of: file.url)) { continue }
                    guard !candidates.isEmpty else {
                        result.unmatched += 1
                        continue
                    }
                    guard let captureTime = Self.captureTime(of: file.url, errors: &result.errors) else { continue }
                    switch ResultMatcher.match(
                        resultName: name, captureTime: captureTime.value, among: candidates,
                        near: ResultMatcher.nearbyFolders(volume.uuid, ownPath))
                    {
                    case .none: result.unmatched += 1
                    case .ambiguous: result.ambiguous.append(file.name)
                    // Here the original can be a result itself. `ResultStacker` tells.
                    case .original where isBeside: besideOriginals.append(file.url)
                    case .original(let assetId): found.append(Found(url: file.url, original: assetId, handoffs: []))
                    }
                }
            }
        }

        try await take(found, into: &result, now: now)
        if !besideOriginals.isEmpty {
            var importer = Importer(catalog: catalog)
            importer.previewLevel = previewLevel
            result.errors.add(try await importer.addFiles(besideOriginals).errors)
        }
        let loose = try await ResultStacker(catalog: catalog, volumeRoot: volumeRoot, now: self.now).stack()
        result.collected += loose.stacked
        result.ambiguous += loose.ambiguous.filter { !result.ambiguous.contains($0) }
        if loose.stacked > 0 {
            result.waiting = try await catalog.dbPool.read { db in try HandoffSummary.fetch(db).waiting }
        }
        return result
    }

    /// The folders to watch while originals are out: where each result is expected,
    /// or the original's folder as long as the developer has not made that place.
    public func watchFolders() async throws -> [URL] {
        let (handoffs, developers) = try await catalog.dbPool.read { db in
            (try ExternalHandoff.fetchAll(db), try ExternalDeveloper.fetchAll(db))
        }
        let developerById = Dictionary(developers.compactMap { d in d.id.map { ($0, d) } }, uniquingKeysWith: { a, _ in a })
        var paths = Set<String>()
        var roots = VolumeRoots(locate: volumeRoot)
        for handoff in handoffs {
            guard let developer = developerById[handoff.developerId], let root = roots.root(for: handoff.volumeUUID)
            else { continue }
            let directory = root.appending(path: handoff.folderPath, directoryHint: .isDirectory)
            let folder = developer.outputFolder(forOriginalIn: directory)
            for candidate in [folder, directory] where FileManager.default.fileExists(atPath: candidate.path) {
                paths.insert(candidate.standardizedFileURL.path)
                break
            }
        }
        return paths.sorted().map { URL(filePath: $0, directoryHint: .isDirectory) }
    }

    // MARK: Steps

    /// Imports the files and stacks each on its original.
    private func take(_ found: [Found], into result: inout CollectResult, now: Date) async throws {
        if !found.isEmpty {
            var importer = Importer(catalog: catalog)
            importer.previewLevel = previewLevel
            let progress = try await importer.addFiles(found.map(\.url))
            result.errors.add(progress.errors)

            var located: [(found: Found, volumeUUID: String, folderPath: String)] = []
            for item in found {
                let directory = item.url.deletingLastPathComponent()
                guard let volume = try? VolumeInfo(for: directory) else { continue }
                located.append((item, volume.uuid, volume.relativePath(of: directory)))
            }
            let toAttach = located
            result.collected += try await catalog.dbPool.write { db in
                var collected = 0
                var folders: [String: [String: CatalogFile]] = [:]
                for item in toAttach {
                    let key = ResultMatcher.directoryKey(item.volumeUUID, item.folderPath)
                    let files =
                        try folders[key]
                        ?? CatalogFile.fetch(db, volumeUUID: item.volumeUUID, folderPath: item.folderPath)
                    folders[key] = files
                    // Not in the catalog: the import could not read it and said so.
                    guard let file = files[item.found.url.lastPathComponent] else { continue }
                    try PhotoStack.attach(db, result: file.assetId, to: item.found.original)
                    try ExternalHandoff.markCollected(db, ids: item.found.handoffs, at: now)
                    collected += 1
                }
                return collected
            }
        }
        result.waiting = try await catalog.dbPool.read { db in try HandoffSummary.fetch(db).waiting }
    }

    private func knownFiles(in folder: URL) async throws -> [String: CatalogFile] {
        guard let volume = try? VolumeInfo(for: folder) else { return [:] }
        let path = volume.relativePath(of: folder)
        return try await catalog.dbPool.read { db in
            try CatalogFile.fetch(db, volumeUUID: volume.uuid, folderPath: path)
        }
    }

    private func excludedFiles(in folder: URL) async throws -> [String: ExcludedFile] {
        guard let volume = try? VolumeInfo(for: folder) else { return [:] }
        let path = volume.relativePath(of: folder)
        return try await catalog.dbPool.read { db in
            try ExcludedFile.fetch(db, volumeUUID: volume.uuid, folderPath: path)
        }
    }

    /// True if the user took this very result out of the catalog. A new result of the same
    /// name is welcome.
    private static func isIn(_ excluded: [String: ExcludedFile], _ file: Listed) -> Bool {
        excluded[file.name]?.covers(ScannedFile(url: file.url, size: file.size, mtime: file.mtime)) == true
    }

    /// True if the catalog has this very file as a result already.
    private static func isIn(_ known: [String: CatalogFile], _ file: Listed) -> Bool {
        guard let entry = known[file.name], entry.derivedFromId != nil else { return false }
        return entry.size == file.size && abs(entry.mtime.timeIntervalSince(file.mtime)) < 1
    }

    /// The regular, visible files directly in a folder, or nil if it cannot be read.
    private static func list(_ folder: URL) -> [Listed]? {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard
            let urls = try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
        else { return nil }
        return urls.sorted { $0.lastPathComponent < $1.lastPathComponent }.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else { return nil }
            return Listed(
                url: url, size: Int64(values.fileSize ?? 0), mtime: values.contentModificationDate ?? .distantPast)
        }
    }

    /// The capture time the file itself states, wrapped so "none" and "unreadable"
    /// stay apart. An unreadable file is noted as a failure.
    private static func captureTime(of url: URL, errors: inout BatchErrors) -> (value: Date?, Void)? {
        do {
            return (try ImageReader(url).metadata().captureTime, ())
        } catch {
            errors.add(error.localizedDescription)
            return nil
        }
    }
}
