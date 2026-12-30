import CryptoKit
import Darwin
import FolioCatalog
import FolioCore
import Foundation

/// Where an import puts its copies.
public struct CopyDestination: Sendable, Equatable {
    /// Folders by the day a photo was taken, see `ExifDate.day`.
    public enum Subfolders: String, Sendable, CaseIterable {
        case none
        /// `2019-09-29`
        case day
        /// `2019/2019-09-29`
        case yearAndDay = "year-day"

        /// The path for a photo of `day`, "2019-09-29". Empty for the folder itself.
        public func path(for day: String) -> String {
            switch self {
            case .none: ""
            case .day: day
            case .yearAndDay: "\(day.prefix(4))/\(day)"
            }
        }
    }

    public var folder: URL
    public var subfolders: Subfolders
    /// Nil if the copies are called like their sources.
    public var names: NamePattern?

    public init(folder: URL, subfolders: Subfolders = .yearAndDay, names: NamePattern? = nil) {
        self.folder = folder
        self.subfolders = subfolders
        self.names = names
    }

    /// Where the first of `photos` would go, from the folder on: "2019/2019-09-29/Trip_0001.CR2".
    /// This reads the photo and the folder: call it through `PictureWork`.
    public func example(for photos: [URL]) -> String? {
        guard let shot = PhotoCopier.shots(of: photos).first else { return nil }
        var copier = PhotoCopier(destination: self)
        let moment = copier.moment(of: shot)
        guard let stem = try? copier.stem(for: shot, taken: moment, in: copier.directory(for: moment)),
            let rest = PhotoCopier.split(shot.photos[0].lastPathComponent)?.rest
        else { return nil }
        let path = subfolders.path(for: moment.day)
        return (path.isEmpty ? "" : path + "/") + stem + rest
    }

    /// Why nothing can be copied from `sources` to here, before anything is tried.
    public func problem(copying sources: [URL], catalog: URL? = nil) -> CopyError? {
        let path = folder.standardizedFileURL.path
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return .destinationMissing(folder)
        }
        let inCatalog = catalog.map { (path + "/").hasPrefix($0.standardizedFileURL.path + "/") } ?? false
        if inCatalog || folder.standardizedFileURL.pathComponents.contains(where: { $0.lowercased().hasSuffix(".folio") }) {
            return .destinationInCatalog
        }
        if let volume = try? VolumeInfo(for: folder).rootPath,
            MemoryCard.roots(of: sources).contains(where: { $0.path == volume })
        {
            return .destinationOnCard
        }
        return access(path, W_OK) == 0 ? nil : .destinationNotWritable(folder)
    }
}

public enum CopyError: Error, LocalizedError, Equatable {
    case destinationMissing(URL)
    case destinationNotWritable(URL)
    case destinationInCatalog
    case destinationOnCard
    case diskFull
    case sourceGone(URL)
    /// The copy is not what was read from the source.
    case differs(String)
    /// The source changed while it was read.
    case sourceChanged(String)
    /// Another program took the name in the meantime.
    case nameTaken(String)
    case system(String, code: Int32)

    /// True if the photos after this one would fail for the same reason.
    var endsRun: Bool {
        switch self {
        case .differs, .sourceChanged, .nameTaken, .system: false
        default: true
        }
    }

    public var errorDescription: String? {
        switch self {
        case .destinationMissing(let url):
            L10n.text("Zielordner nicht gefunden: \(url.path)", en: "Destination folder not found: \(url.path)")
        case .destinationNotWritable(let url):
            L10n.text(
                "In den Zielordner lässt sich nichts schreiben: \(url.path)",
                en: "Cannot write to the destination folder: \(url.path)")
        case .destinationInCatalog:
            L10n.text(
                "Der Zielordner liegt in einem Folio-Katalog. Wähle einen Ordner außerhalb.",
                en: "The destination folder is inside a Folio catalog. Choose one outside.")
        case .destinationOnCard:
            L10n.text(
                "Der Zielordner liegt auf der Speicherkarte. Wähle einen auf einem anderen Laufwerk.",
                en: "The destination folder is on the memory card. Choose one on another drive.")
        case .diskFull:
            L10n.text("Auf dem Ziellaufwerk ist kein Platz mehr.", en: "The destination drive is full.")
        case .sourceGone(let url):
            L10n.text("Ordner nicht mehr erreichbar: \(url.path)", en: "Folder no longer available: \(url.path)")
        case .differs(let name):
            L10n.text(
                "Kopie stimmt nicht mit der Quelle überein und wurde verworfen: \(name)",
                en: "The copy differs from the source and was discarded: \(name)")
        case .sourceChanged(let name):
            L10n.text("Datei hat sich beim Kopieren geändert: \(name)", en: "File changed while being copied: \(name)")
        case .nameTaken(let name):
            L10n.text("Dateiname inzwischen vergeben: \(name)", en: "File name was taken in the meantime: \(name)")
        case .system(let name, let code):
            L10n.text("Kopieren fehlgeschlagen: \(name)", en: "Could not copy: \(name)")
                + " (\(String(cString: strerror(code))))"
        }
    }
}

/// Memory cards, whose photos are meant to be copied: a card is emptied and used again.
public enum MemoryCard {
    public static func holds(_ url: URL) -> Bool { root(of: url) != nil }

    static func roots(of urls: [URL]) -> Set<URL> { Set(urls.compactMap(root)) }

    /// The root of the card `url` is on. Nil for any other volume. Card readers call their
    /// medium removable; one that does not still shows the folder every camera makes.
    private static func root(of url: URL) -> URL? {
        guard
            let values = try? url.resourceValues(forKeys: [
                .volumeURLKey, .volumeIsLocalKey, .volumeIsRemovableKey,
            ]), let root = values.volume?.standardizedFileURL, root.path != "/", values.volumeIsLocal == true
        else { return nil }
        if values.volumeIsRemovable == true { return root }
        var isDirectory: ObjCBool = false
        let hasCameraFolder = FileManager.default.fileExists(
            atPath: root.appending(path: "DCIM").path, isDirectory: &isDirectory)
        return hasCameraFolder && isDirectory.boolValue ? root : nil
    }
}

/// Copies photos into a folder, one shot after the other: a RAW, the JPEG of the same name
/// and their sidecars stay together, in one folder and under one name.
///
/// Sources are only read. A copy is written under a temporary name, read back from the disk
/// and compared, and only then gets its name. A file that is there already is never
/// replaced: if it is the same photo it counts as copied, which lets an interrupted run
/// continue, and otherwise the shot gets a number behind its name, or with a running number
/// in the pattern the next one.
struct PhotoCopier: Sendable {
    /// The files of one folder that share a name.
    struct Shot: Sendable, Equatable {
        var directory: URL
        var stem: String
        /// The photos to copy.
        var photos: [URL]
        /// Every photo and sidecar of that name, wanted or not.
        var files: [URL]
        /// The name of the RAW this was developed from, if that one is copied too.
        var raw: String?
    }

    /// When a shot was taken, by the clock of the camera, as it stands in names.
    struct Moment {
        var day = ""
        var time = ""
    }

    /// Two files of the same stamp may be the same photo: a copy keeps the date.
    private struct Stamp: Hashable {
        var size: Int64
        var second: Int
    }

    struct Outcome: Sendable {
        /// The photos in the destination, those that were there already included.
        var photos: [URL] = []
        var copied = 0
        var errors: [CopyError] = []
        /// What would stop every further photo too.
        var stop: CopyError?
    }

    let destination: CopyDestination
    /// Runs between writing a copy and comparing it. There for the tests.
    var written: @Sendable (URL) throws -> Void = { _ in }

    /// Nil if the copies keep the names of their sources.
    private let pattern: NamePattern?
    /// The names in the folders of the destination used so far, by what `key` makes of them.
    private var taken: [String: [String: [String]]] = [:]
    /// The keys of the photos in those folders by their stamps. Only used with a pattern.
    private var stamps: [String: [Stamp: Set<String>]] = [:]
    /// The next running number. It goes on from one folder to the next.
    private var next: Int
    /// The highest running number by folder and `NumberedName.series`.
    private var highest: [String: Int] = [:]
    /// The new names of the shots so far, by folder and key.
    private var given: [String: String] = [:]

    init(destination: CopyDestination) {
        self.destination = destination
        pattern = destination.names.flatMap { $0.keepsNames ? nil : $0 }
        next = pattern?.start ?? 1
    }

    // MARK: Shots

    /// Groups photos by folder and name, in the order they come in. What was developed from a
    /// RAW follows it.
    static func shots(of photos: [URL]) -> [Shot] {
        var listings: [String: [String: [String]]] = [:]
        var positions: [String: Int] = [:]
        var shots: [Shot] = []
        for photo in photos.map(\.standardizedFileURL) {
            guard let stem = split(photo.lastPathComponent)?.stem else { continue }
            let directory = photo.deletingLastPathComponent()
            let key = directory.path + "/" + key(stem)
            if let position = positions[key] {
                if !shots[position].photos.contains(photo) { shots[position].photos.append(photo) }
                continue
            }
            let listing = listings[directory.path] ?? names(in: directory)
            listings[directory.path] = listing
            var names = listing[self.key(stem)] ?? []
            if !names.contains(photo.lastPathComponent) { names.append(photo.lastPathComponent) }
            let files = names.map { directory.appending(path: $0, directoryHint: .notDirectory) }
            positions[key] = shots.count
            shots.append(Shot(directory: directory, stem: stem, photos: [photo], files: files))
        }
        return joiningResults(shots)
    }

    /// Finds the RAWs of files such as "IMG_1-DxO.dng". `ResultStacker` tells by the name what
    /// such a file was made from, so a new name has to be the new one of its RAW, with "-DxO"
    /// behind it. A mere number, "IMG_1-2.jpg", is a photo of its own.
    private static func joiningResults(_ shots: [Shot]) -> [Shot] {
        var raws: [String: String] = [:]
        for shot in shots where shot.photos.contains(where: SupportedFormats.isRaw) { raws[shot.key] = shot.stem }
        let types = ExternalDeveloper.ResultType.allCases.reduce(into: Set<String>()) { $0.formUnion($1.extensions) }
        var others: [Shot] = []
        var results: [String: [Shot]] = [:]
        for var shot in shots {
            let canBeResult = shot.photos.allSatisfy { types.contains($0.pathExtension.lowercased()) }
            // The shortest name: the RAW itself and not another result.
            let raw = !canBeResult ? nil : ResultMatcher.candidateNames(for: key(shot.stem)).dropFirst()
                .last { name in
                    raws[shot.directory.path + "/" + name] != nil && key(shot.stem).dropFirst(name.count).contains(where: \.isLetter)
                }
            if let raw {
                let key = shot.directory.path + "/" + raw
                shot.raw = raws[key]
                results[key, default: []].append(shot)
            } else {
                others.append(shot)
            }
        }
        return results.isEmpty ? shots : others.flatMap { [$0] + (results[$0.key] ?? []) }
    }

    /// "IMG_1.CR2" is "IMG_1" and ".CR2", and "IMG_1.CR2.xmp" is "IMG_1" and ".CR2.xmp". Nil
    /// for a file that is neither a photo nor a sidecar.
    static func split(_ name: String) -> (stem: String, rest: String)? {
        var stem = name as NSString
        if isSidecar(name) {
            stem = stem.deletingPathExtension as NSString
            if SupportedFormats.all.contains(stem.pathExtension.lowercased()) {
                stem = stem.deletingPathExtension as NSString
            }
        } else {
            guard SupportedFormats.all.contains(stem.pathExtension.lowercased()) else { return nil }
            stem = stem.deletingPathExtension as NSString
        }
        return (stem as String, String(name.dropFirst((stem as String).count)))
    }

    private static func isSidecar(_ name: String) -> Bool {
        (name as NSString).pathExtension.lowercased() == "xmp"
    }

    /// Most volumes take "img_1" and "IMG_1" for the same name.
    static func key(_ stem: String) -> String {
        stem.precomposedStringWithCanonicalMapping.lowercased()
    }

    /// Photos and sidecars in a folder by the key of their stem.
    private static func names(in directory: URL) -> [String: [String]] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        let visible = names.filter { !$0.hasPrefix(".") }.sorted()
        return Dictionary(grouping: visible) { split($0).map { key($0.stem) } ?? "" }
    }

    // MARK: Copying

    /// Copies one shot. This blocks: call it through `PictureWork`.
    mutating func copy(_ shot: Shot) -> Outcome {
        var outcome = Outcome()
        func add(_ error: any Error, for photos: [URL]) {
            let error = error as? CopyError ?? .system(shot.stem, code: EIO)
            if let stop = reasonToStop(after: error, shot) {
                outcome.stop = stop
            } else {
                outcome.errors += photos.map { _ in error }
            }
        }
        do {
            let moment = moment(of: shot)
            let directory = directory(for: moment)
            try make(directory)
            if taken[directory.path] == nil { Self.removeLeftovers(in: directory) }
            let stem = try stem(for: shot, taken: moment, in: directory)
            func target(_ file: URL) -> URL {
                let rest = Self.split(file.lastPathComponent)?.rest ?? ""
                return directory.appending(path: stem + rest, directoryHint: .notDirectory)
            }
            // The sidecars come first, so that no photo is there without what they say.
            let unwanted = Set(shot.files.map(\.lastPathComponent)).subtracting(shot.photos.map(\.lastPathComponent))
            for sidecar in shot.files where Self.isSidecar(sidecar.lastPathComponent) {
                if unwanted.contains(sidecar.deletingPathExtension().lastPathComponent) { continue }
                _ = try copy(sidecar, to: target(sidecar))
            }
            for photo in shot.photos {
                do {
                    let copy = target(photo)
                    if try self.copy(photo, to: copy) { outcome.copied += 1 }
                    outcome.photos.append(copy)
                } catch {
                    add(error, for: [photo])
                    if outcome.stop != nil { break }
                }
            }
        } catch {
            // None of its photos has been copied yet.
            add(error, for: shot.photos)
        }
        return outcome
    }

    /// What ends the run after `error`: a full disk, or a drive that is gone.
    private func reasonToStop(after error: CopyError, _ shot: Shot) -> CopyError? {
        if error.endsRun { return error }
        if !FileManager.default.fileExists(atPath: destination.folder.path) {
            return .destinationMissing(destination.folder)
        }
        return FileManager.default.fileExists(atPath: shot.directory.path) ? nil : .sourceGone(shot.directory)
    }

    /// Reads the photo only if its folder or name depends on it. Without a capture time the
    /// date of the file counts.
    func moment(of shot: Shot) -> Moment {
        let isNamed = [NamePattern.Placeholder.date, .time].contains { pattern?.text.contains($0.token) == true }
        guard destination.subfolders != .none || isNamed else { return Moment() }
        let first = shot.photos.first(where: SupportedFormats.isRaw) ?? shot.photos[0]
        if let text = ImageReader.captureText(of: first), let day = ExifDate.day(text) {
            return Moment(day: day, time: ExifDate.time(text) ?? "000000")
        }
        let parts = Calendar(identifier: .gregorian).dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: Scanner.file(at: first)?.mtime ?? .now)
        return Moment(
            day: String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0),
            time: String(format: "%02d%02d%02d", parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0))
    }

    func directory(for moment: Moment) -> URL {
        guard destination.subfolders != .none else { return destination.folder }
        return destination.folder.appending(
            path: destination.subfolders.path(for: moment.day), directoryHint: .isDirectory)
    }

    /// Makes a folder in the destination if need be. The destination itself is never made: if
    /// it is missing, its drive is not connected.
    private func make(_ directory: URL) throws {
        guard FileManager.default.fileExists(atPath: destination.folder.path) else {
            throw CopyError.destinationMissing(destination.folder)
        }
        guard destination.subfolders != .none else { return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            let code = ((error as NSError).userInfo[NSUnderlyingErrorKey] as? NSError)?.code ?? Int(EIO)
            throw Self.failure(directory.lastPathComponent, Int32(code))
        }
    }

    // MARK: Names

    /// The name for the shot in `directory`, free for all its files. It counts as taken from
    /// now on.
    mutating func stem(for shot: Shot, taken moment: Moment, in directory: URL) throws -> String {
        let listing = taken[directory.path] ?? Self.names(in: directory)
        taken[directory.path] = listing
        let stem: String
        if let pattern {
            if stamps[directory.path] == nil { stamps[directory.path] = Self.stamps(of: listing, in: directory) }
            if let raw = shot.raw, let new = given[shot.directory.path + "/" + Self.key(raw)] {
                stem = try freeStem(new + shot.stem.dropFirst(raw.count), for: shot, among: listing, in: directory)
            } else {
                let names = pattern.names(for: shot.stem, day: moment.day, time: moment.time)
                stem = try self.stem(names, for: shot, among: listing, in: directory)
            }
            given[shot.key] = stem
            for stamp in Self.stamps(of: shot.photos) {
                stamps[directory.path]?[stamp, default: []].insert(Self.key(stem))
            }
        } else {
            stem = try freeStem(shot.stem, for: shot, among: listing, in: directory)
        }
        let names = shot.files.compactMap { Self.split($0.lastPathComponent) }.map { stem + $0.rest }
        taken[directory.path]?[Self.key(stem)] = Array(Set((listing[Self.key(stem)] ?? []) + names)).sorted()
        return stem
    }

    /// `name`, or that with the first number that is free.
    private func freeStem(
        _ name: String, for shot: Shot, among listing: [String: [String]], in directory: URL
    ) throws -> String {
        var number = 1
        while true {
            let stem = number == 1 ? name : "\(name)-\(number)"
            if try isFree(stem, for: shot, among: listing[Self.key(stem)] ?? [], in: directory) { return stem }
            number += 1
        }
    }

    /// The name by the pattern. A photo that is there already keeps the one it has, which lets
    /// an interrupted run continue. Any other gets a number behind the highest in the folder:
    /// a gap is where a photo was taken out, and the new one does not belong there.
    private mutating func stem(
        _ names: NumberedName, for shot: Shot, among listing: [String: [String]], in directory: URL
    ) throws -> String {
        // FAT keeps only every other second.
        let alike = Self.stamps(of: shot.files).flatMap { stamp in
            (-2...2).flatMap { stamps[directory.path]?[Stamp(size: stamp.size, second: stamp.second + $0)] ?? [] }
        }
        func isFree(_ number: Int) throws -> Bool {
            let stem = names.stem(number)
            return try self.isFree(stem, for: shot, among: listing[Self.key(stem)] ?? [], in: directory)
        }
        var number = 0
        if let own = try Set(alike.compactMap(names.number)).sorted().first(where: isFree) {
            number = own
        } else {
            // Looking through the folder for every photo again would take long in a large one.
            let known = names.isNumbered ? highest[directory.path + names.series] : nil
            number = max(names.isNumbered ? next : 1, (known ?? names.highest(in: listing.keys)).map { $0 + 1 } ?? 0)
            while try !isFree(number) { number += 1 }
            if names.isNumbered { highest[directory.path + names.series] = number }
        }
        if names.isNumbered { next = max(next, number + 1) }
        return names.stem(number)
    }

    /// The keys of the photos in a folder by their stamps.
    private static func stamps(of listing: [String: [String]], in directory: URL) -> [Stamp: Set<String>] {
        var keys: [Stamp: Set<String>] = [:]
        for (key, names) in listing where !key.isEmpty {
            for stamp in stamps(of: names.map { directory.appending(path: $0, directoryHint: .notDirectory) }) {
                keys[stamp, default: []].insert(key)
            }
        }
        return keys
    }

    private static func stamps(of files: [URL]) -> [Stamp] {
        files.filter { !isSidecar($0.lastPathComponent) }.compactMap { file in
            Scanner.file(at: file).map { Stamp(size: $0.size, second: Int($0.mtime.timeIntervalSince1970)) }
        }
    }

    /// True if every file that bears the name already is a copy of one of the shot. A sidecar
    /// may differ beside a photo that is the same: Folio or another program wrote it since.
    private func isFree(_ stem: String, for shot: Shot, among names: [String], in directory: URL) throws -> Bool {
        var hasPhoto = false
        var strangeSidecars = false
        // The photos first: they decide about the sidecars.
        for name in names.sorted(by: { !Self.isSidecar($0) && Self.isSidecar($1) }) {
            let present = directory.appending(path: name, directoryHint: .notDirectory)
            guard FileManager.default.fileExists(atPath: present.path) else { continue }
            let rest = Self.split(name)?.rest.lowercased()
            let own = shot.files.first { Self.split($0.lastPathComponent)?.rest.lowercased() == rest }
            let isSame = try own.map { try Self.isSame($0, present) } ?? false
            if Self.isSidecar(name) {
                if !isSame { strangeSidecars = true }
            } else {
                guard isSame else { return false }
                hasPhoto = true
            }
        }
        return hasPhoto || !strangeSidecars
    }

    /// Returns false if the file was there already.
    private func copy(_ source: URL, to target: URL) throws -> Bool {
        if FileManager.default.fileExists(atPath: target.path) { return false }
        let name = source.lastPathComponent
        let temporary = target.deletingLastPathComponent()
            .appending(path: Self.temporaryName(), directoryHint: .notDirectory)
        defer { unlink(temporary.path) }

        let input = try Descriptor(source, O_RDONLY)
        let before = try input.status()
        let digest: SHA256.Digest
        do {
            let output = try Descriptor(temporary, O_WRONLY | O_CREAT | O_EXCL, name: name)
            // Without the cache, so that the comparison reads what is on the disk.
            _ = fcntl(output.number, F_NOCACHE, 1)
            digest = try input.forEachChunk { try output.write($0) }
            guard fsync(output.number) == 0 else { throw Self.failure(name, errno) }
        }
        let after = try input.status()
        guard before.st_size == after.st_size, before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec else {
            throw CopyError.sourceChanged(name)
        }
        try written(temporary)
        let copy = try Descriptor(temporary, O_RDONLY, name: name)
        _ = fcntl(copy.number, F_NOCACHE, 1)
        guard try copy.status().st_size == before.st_size, try copy.forEachChunk({ _ in }) == digest else {
            throw CopyError.differs(name)
        }
        // A photo without a capture time goes by the date of its file. Not every volume keeps
        // the date of creation.
        let (created, modified) = (before.st_birthtimespec.date, before.st_mtimespec.date)
        do {
            try FileManager.default.setAttributes(
                [.creationDate: created, .modificationDate: modified], ofItemAtPath: temporary.path)
        } catch {
            do {
                try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: temporary.path)
            } catch { throw Self.failure(name, EIO) }
        }
        try Self.publish(temporary, as: target)
        return true
    }

    /// Not hidden: a FAT volume would keep that for the finished photo.
    static func temporaryName() -> String { "Folio-\(UUID().uuidString).partial" }

    /// Removes copies Folio began and never finished, because the Mac lost power or Folio
    /// was ended. A fresh one may belong to another run.
    static func removeLeftovers(in directory: URL, now: Date = .now) {
        for name in (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [] {
            guard name.hasPrefix("Folio-"), name.hasSuffix(".partial"),
                UUID(uuidString: String(name.dropFirst(6).dropLast(8))) != nil
            else { continue }
            let path = directory.appending(path: name).path
            var status = stat()
            guard lstat(path, &status) == 0, status.st_mode & S_IFMT == S_IFREG,
                now.timeIntervalSince(status.st_mtimespec.date) > 86_400
            else { continue }
            unlink(path)
        }
    }

    /// Gives a finished copy its name without ever replacing a file.
    static func publish(_ temporary: URL, as target: URL) throws {
        let name = target.lastPathComponent
        if renamex_np(temporary.path, target.path, UInt32(RENAME_EXCL)) == 0 { return }
        if errno == EEXIST { throw CopyError.nameTaken(name) }
        guard errno == ENOTSUP || errno == EINVAL else { throw failure(name, errno) }
        // exFAT and FAT cannot do this in one step. An empty file of our own takes the name,
        // which fails if anything has it, and the copy replaces that one.
        let placeholder = open(target.path, O_WRONLY | O_CREAT | O_EXCL, 0o644)
        guard placeholder >= 0 else { throw errno == EEXIST ? CopyError.nameTaken(name) : failure(name, errno) }
        close(placeholder)
        guard rename(temporary.path, target.path) == 0 else {
            let code = errno
            var status = stat()
            if stat(target.path, &status) == 0, status.st_size == 0 { unlink(target.path) }
            throw failure(name, code)
        }
    }

    /// Compares two files byte by byte.
    static func isSame(_ first: URL, _ second: URL, requireDistinct: Bool = false) throws -> Bool {
        let flags = O_RDONLY | O_NONBLOCK | O_NOFOLLOW
        let (a, b) = (try Descriptor(first, flags), try Descriptor(second, flags))
        let (source, other) = (try a.status(), try b.status())
        guard source.st_mode & S_IFMT == S_IFREG, other.st_mode & S_IFMT == S_IFREG,
            source.st_size == other.st_size
        else { return false }
        // Neither the selected file itself nor a hard link is an independent copy.
        if requireDistinct && source.st_dev == other.st_dev && source.st_ino == other.st_ino { return false }
        let (left, right) = (Buffer(), Buffer())
        var compared: Int64 = 0
        while true {
            let (m, n) = (try a.read(into: left), try b.read(into: right))
            guard m == n else { return false }
            if m == 0 { return compared == source.st_size }
            compared += Int64(m)
            guard memcmp(left.bytes.baseAddress, right.bytes.baseAddress, m) == 0 else { return false }
        }
    }

    fileprivate static func failure(_ name: String, _ code: Int32) -> CopyError {
        code == ENOSPC || code == EDQUOT ? .diskFull : .system(name, code: code)
    }
}

/// Memory for one piece of a file, aligned as reading and writing without the cache wants it.
private final class Buffer {
    let bytes = UnsafeMutableRawBufferPointer.allocate(byteCount: 4 << 20, alignment: 16_384)
    deinit { bytes.deallocate() }
}

/// An open file that closes itself.
private final class Descriptor {
    let number: Int32
    private let name: String

    /// `name` is what an error calls the file, if not by its own name.
    init(_ url: URL, _ flags: Int32, name: String? = nil) throws {
        self.name = name ?? url.lastPathComponent
        number = open(url.path, flags, 0o644)
        guard number >= 0 else { throw PhotoCopier.failure(self.name, errno) }
    }

    deinit { close(number) }

    func status() throws -> stat {
        var status = stat()
        guard fstat(number, &status) == 0 else { throw PhotoCopier.failure(name, errno) }
        return status
    }

    /// Fills the buffer unless the file ends before. Returns the number of bytes.
    func read(into buffer: Buffer) throws -> Int {
        var count = 0
        while count < buffer.bytes.count {
            let read = Darwin.read(number, buffer.bytes.baseAddress! + count, buffer.bytes.count - count)
            if read < 0, errno == EINTR { continue }
            guard read >= 0 else { throw PhotoCopier.failure(name, errno) }
            if read == 0 { break }
            count += read
        }
        return count
    }

    func write(_ bytes: UnsafeRawBufferPointer) throws {
        var count = 0
        while count < bytes.count {
            let written = Darwin.write(number, bytes.baseAddress! + count, bytes.count - count)
            if written < 0, errno == EINTR { continue }
            guard written > 0 else { throw PhotoCopier.failure(name, written == 0 ? EIO : errno) }
            count += written
        }
    }

    /// Reads the file from the start and returns the SHA-256 of all of it.
    func forEachChunk(_ body: (UnsafeRawBufferPointer) throws -> Void) throws -> SHA256.Digest {
        let buffer = Buffer()
        var hash = SHA256()
        while true {
            let count = try read(into: buffer)
            if count == 0 { return hash.finalize() }
            let chunk = UnsafeRawBufferPointer(rebasing: buffer.bytes[..<count])
            hash.update(bufferPointer: chunk)
            try body(chunk)
        }
    }
}

extension PhotoCopier.Shot {
    /// Tells it from the shots of other folders and names.
    fileprivate var key: String { directory.path + "/" + PhotoCopier.key(stem) }
}

extension timespec {
    fileprivate var date: Date {
        Date(timeIntervalSince1970: Double(tv_sec) + Double(tv_nsec) / 1_000_000_000)
    }
}
