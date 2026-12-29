import FolioCatalog
import FolioCore
import FolioRender
import Foundation

/// The photos a selection of files and folders holds, and what the catalog already knows of
/// them, so the user can choose before anything is imported. Looking changes neither the
/// catalog nor a file.
public struct ImportCandidates: Sendable {
    public enum State: Sendable, Hashable {
        case new
        /// In the catalog, but the file is another one than the catalog read.
        case changed
        case inCatalog
        case excluded
    }

    public struct File: Sendable, Hashable {
        public var url: URL
        public var state: State
        /// Whether an import would bring it in without being asked: anything new or changed,
        /// and an excluded photo only if it was selected by itself.
        public var isSuggested: Bool
        public var size: Int64 = 0
        /// Selected by itself and not with its folder.
        var isChosen = false
    }

    /// A folder with photos in it or below it.
    public struct Folder: Sendable, Hashable {
        public var url: URL
        /// 0 for a selected folder.
        public var depth: Int
        /// The folder's photos and those of all folders below it, as positions in `files`.
        public var files: Range<Int>

        public var name: String { url.lastPathComponent }
    }

    /// In the order of `folders`: the photos of a folder come before those of its subfolders.
    public private(set) var files: [File] = []
    /// Every folder stands before its subfolders.
    public private(set) var folders: [Folder] = []

    public init() {}

    public static func find(
        _ urls: [URL], in catalog: Catalog, found: @escaping @Sendable (Int) -> Void = { _ in }
    ) async throws -> ImportCandidates {
        let (scanned, chosen) = try Scanner.scan(selection: urls, found: found)
        let byDirectory = Dictionary(grouping: scanned) { $0.directory.standardizedFileURL.path }

        var places: [(directory: String, volumeUUID: String, path: String)] = []
        for directory in byDirectory.keys {
            let url = URL(filePath: directory, directoryHint: .isDirectory)
            let volume = try VolumeInfo(for: url)
            places.append((directory, volume.uuid, volume.relativePath(of: url)))
        }
        let wanted = places
        let records = try await catalog.dbPool.read { db in
            try wanted.map { place in
                (
                    known: try KnownFile.fetchKnown(db, volumeUUID: place.volumeUUID, folderPath: place.path),
                    excluded: try ExcludedFile.fetch(db, volumeUUID: place.volumeUUID, folderPath: place.path)
                )
            }
        }

        var filesByDirectory: [String: [File]] = [:]
        for (place, record) in zip(places, records) {
            try Task.checkCancellation()
            let files = byDirectory[place.directory] ?? []
            let excluded = try await ExcludedFile.names(
                of: files.filter { record.known[$0.name] == nil }, among: record.excluded)
            filesByDirectory[place.directory] =
                files
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                .map { file in
                    let isChosen = chosen.contains(file.url.standardizedFileURL.path)
                    let state: State
                    if let known = record.known[file.name] {
                        state = file.isSame(size: known.size, mtime: known.mtime) ? .inCatalog : .changed
                    } else {
                        state = excluded.contains(file.name) ? .excluded : .new
                    }
                    return File(
                        url: file.url, state: state, isSuggested: isSuggested(state, isChosen: isChosen),
                        size: file.size, isChosen: isChosen)
                }
        }
        let selected = urls.map(\.standardizedFileURL.path).filter { !chosen.contains($0) }
        return ImportCandidates(filesByDirectory, selectedFolders: Set(selected))
    }

    private static func isSuggested(_ state: State, isChosen: Bool) -> Bool {
        switch state {
        case .new, .changed: true
        case .inCatalog: false
        case .excluded: isChosen
        }
    }

    /// The same photos as an import that copies them sees them: a photo is in the catalog, or
    /// excluded from it, if one of the same content is, under whatever name. An intact photo is
    /// new if the catalog only has it with damaged RAW data. `checked` hears how many photos
    /// have been looked at.
    public func forCopying(
        in catalog: Catalog, checked: @escaping @Sendable (Int) -> Void = { _ in }
    ) async throws -> ImportCandidates {
        let cards = Set(try MemoryCard.roots(of: folders.map(\.url)).map { try VolumeInfo(for: $0).uuid })
        return try await forCopying(in: catalog, cards: cards, checked: checked)
    }

    /// `cards` are the volumes that are memory cards.
    func forCopying(
        in catalog: Catalog, cards: Set<String>, checked: @escaping @Sendable (Int) -> Void = { _ in }
    ) async throws -> ImportCandidates {
        let known = try await catalog.dbPool.read { db in try KnownContent.fetch(db, besides: cards) }
        var result = self
        var done = 0
        try await PictureWork.forEach(files, qos: .userInitiated) { file -> State in
            if file.state == .inCatalog, cards.isEmpty { return .inCatalog }
            // Most photos of a card have a size no other photo has and need not be opened.
            guard known.mayHold(size: file.size), let hash = try? PartialHash.compute(file.url, size: file.size)
            else { return file.state == .excluded ? .excluded : .new }
            switch known.kind(ofHash: hash) {
            case .inCatalog: return .inCatalog
            case .excluded: return .excluded
            case .damaged:
                // Hardly any photo gets here, so there is time to read this one in full.
                let isDamaged = (try? OriginalCheck.run(file.url, depth: .everything))?.finding != nil
                if isDamaged { return .inCatalog }
                return file.state == .excluded ? .excluded : .new
            case nil: return file.state == .excluded ? .excluded : .new
            }
        } finished: { index, state in
            result.files[index].state = state
            result.files[index].isSuggested = Self.isSuggested(state, isChosen: files[index].isChosen)
            done += 1
            if done.isMultiple(of: 50) { checked(done) }
        }
        return result
    }

    /// Puts the photos in the order of a folder tree whose roots are the selected folders.
    init(_ filesByDirectory: [String: [File]], selectedFolders: Set<String>) {
        var children: [String: Set<String>] = [:]
        var roots: Set<String> = []
        for directory in filesByDirectory.keys {
            // The outermost selected folder above: one of them may lie within another.
            var line = [directory]
            var top = 0
            while let last = line.last, last != "/", !last.isEmpty {
                if selectedFolders.contains(last) { top = line.count - 1 }
                line.append((last as NSString).deletingLastPathComponent)
            }
            line = Array(line.prefix(top + 1))
            roots.insert(line[top])
            for (child, parent) in zip(line, line.dropFirst()) { children[parent, default: []].insert(child) }
        }

        func add(_ directory: String, depth: Int) {
            let position = folders.count
            let first = files.count
            let url = URL(filePath: directory, directoryHint: .isDirectory)
            folders.append(Folder(url: url, depth: depth, files: first..<first))
            files += filesByDirectory[directory] ?? []
            for child in Self.sorted(children[directory] ?? []) { add(child, depth: depth + 1) }
            folders[position].files = first..<files.count
        }
        for root in Self.sorted(roots) { add(root, depth: 0) }
    }

    private static func sorted(_ paths: Set<String>) -> [String] {
        paths.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

extension ImportCandidates.File {
    /// A quick thumbnail, for a RAW from the preview embedded in it: whole RAWs take too long
    /// to read from a memory card. The import's own can be darker (`ImageReader.thumbnail`).
    /// Nil if the file cannot be read. This blocks: call it through `PictureWork`.
    public static func thumbnail(of url: URL) -> DecodedImage? {
        guard let reader = try? ImageReader(url),
            let image = try? ImageReader.thumbnail(from: reader.source, url: url, quick: true)
        else { return nil }
        return DecodedImage(image)
    }
}
