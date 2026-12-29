import FolioCore
import Foundation

/// A photo of another program's library, with the files of its original.
public struct LibraryPhoto: Sendable {
    public struct File: Sendable {
        /// The name it was imported into that library with.
        public var name: String
        /// Writes the file, which may have to come from the network first.
        public var write: @Sendable (URL) async throws -> Void

        public init(name: String, write: @escaping @Sendable (URL) async throws -> Void) {
            self.name = name
            self.write = write
        }
    }

    public var taken: Date?
    /// Looked up only when the photo is fetched: that takes a while for thousands.
    public var files: @Sendable () -> [File]

    public init(taken: Date?, files: @escaping @Sendable () -> [File]) {
        self.taken = taken
        self.files = files
    }
}

public enum LibraryError: Error, LocalizedError, Equatable {
    case notThere
    case unsupported(String)
    case failed(String, reason: String)
    /// Ends the run: every photo after this one would fail too.
    case diskFull

    public var errorDescription: String? {
        switch self {
        case .notThere:
            L10n.text("Ein Foto ist nicht mehr in der Mediathek.", en: "A photo is no longer in the library.")
        case .unsupported(let name):
            L10n.text("Dateityp wird nicht unterstützt: \(name)", en: "File type not supported: \(name)")
        case .failed(let name, let reason):
            L10n.text("Original nicht geladen: \(name) (\(reason))", en: "Original not loaded: \(name) (\(reason))")
        case .diskFull:
            L10n.text(
                "Auf dem Startlaufwerk ist nicht genug Platz, um die Originale zwischenzuspeichern. Wähle weniger Fotos auf einmal.",
                en: "The startup disk lacks the room to hold the originals for a while. Choose fewer photos at a time.")
        }
    }
}

/// The originals of photos from a library, in a temporary folder until they are copied. The
/// files are Folio's own: the library is only read.
///
/// Every photo has a folder of its own, numbered by the time it was taken. So the RAW and the
/// JPEG of a photo stay together, and another photo of the same name is not taken for a part
/// of it.
public struct LibraryOriginals: Sendable {
    public let folder: URL
    /// The photos of which no file came.
    public private(set) var errors = BatchErrors()

    /// More at once would hardly be faster and hold up Apple Photos.
    private static let atOnce = 4
    private static let prefix = "Folio-Originals-"

    /// Fetches the originals. If that fails or is cancelled, nothing of them stays.
    /// `fetched` hears how many photos are done.
    public static func fetch(
        _ photos: [LibraryPhoto],
        into parent: URL = FileManager.default.temporaryDirectory,
        fetched: @escaping @Sendable (Int) -> Void = { _ in }
    ) async throws -> LibraryOriginals {
        let name = "\(prefix)\(getpid())-\(UUID().uuidString)"
        var originals = LibraryOriginals(folder: parent.appending(path: name, directoryHint: .isDirectory))
        do {
            // The photos are private; the temporary folder is the user's own, but may be another.
            try FileManager.default.createDirectory(
                at: originals.folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try await originals.fill(with: photos, fetched: fetched)
            return originals
        } catch {
            originals.remove()
            throw Self.isDiskFull(error) ? LibraryError.diskFull : error
        }
    }

    /// Deletes the temporary folder.
    public func remove() { try? FileManager.default.removeItem(at: folder) }

    /// Deletes what an earlier Folio left behind when it ended in the middle. That of another
    /// one still running stays.
    public static func removeLeftovers(in parent: URL = FileManager.default.temporaryDirectory) {
        for name in (try? FileManager.default.contentsOfDirectory(atPath: parent.path)) ?? [] {
            guard name.hasPrefix(prefix), let pid = pid_t(name.dropFirst(prefix.count).prefix { $0 != "-" }), pid > 0,
                pid != getpid(), kill(pid, 0) != 0, errno == ESRCH
            else { continue }
            try? FileManager.default.removeItem(at: parent.appending(path: name))
        }
    }

    private init(folder: URL) { self.folder = folder }

    private mutating func fill(with photos: [LibraryPhoto], fetched: @Sendable (Int) -> Void) async throws {
        let sorted = photos.enumerated().sorted {
            ($0.element.taken ?? .distantFuture, $0.offset) < ($1.element.taken ?? .distantFuture, $1.offset)
        }.map(\.element)
        let digits = String(sorted.count).count
        try await withThrowingTaskGroup(of: LibraryError?.self) { group in
            var done = 0
            func finishOne() async throws {
                guard let result = try await group.next() else { return }
                if let error = result { errors.add(error.localizedDescription) }
                done += 1
                fetched(done)
            }
            for (index, photo) in sorted.enumerated() {
                if index >= Self.atOnce { try await finishOne() }
                let number = String(index + 1)
                let folder = folder.appending(
                    path: String(repeating: "0", count: digits - number.count) + number, directoryHint: .isDirectory)
                group.addTask { try await Self.fetch(photo, into: folder) }
            }
            while done < sorted.count { try await finishOne() }
        }
    }

    /// Fetches all files of a photo or none: half a pair would hide that the rest is missing.
    /// Throws only what ends the run.
    private static func fetch(_ photo: LibraryPhoto, into folder: URL) async throws -> LibraryError? {
        try Task.checkCancellation()
        let files = photo.files()
        guard let first = files.first else { return .notThere }
        let wanted = files.filter { SupportedFormats.isSupported(URL(filePath: $0.name)) }
        guard !wanted.isEmpty else { return .unsupported(first.name) }
        var name = first.name
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            var names = Set<String>()
            for file in wanted {
                name = file.name
                let target = folder.appending(path: fileName(for: file, of: wanted, besides: &names), directoryHint: .notDirectory)
                try await file.write(target)
                // For a photo without EXIF the date of the file counts, and it tells a photo
                // copied before from another one.
                if let taken = photo.taken {
                    try FileManager.default.setAttributes([.creationDate: taken, .modificationDate: taken], ofItemAtPath: target.path)
                }
            }
            return nil
        } catch {
            try? FileManager.default.removeItem(at: folder)
            if Task.isCancelled { throw CancellationError() }
            if isDiskFull(error) { throw LibraryError.diskFull }
            return .failed(name, reason: error.localizedDescription)
        }
    }

    /// The name of the first file with the extension of this one: that is what makes a RAW and
    /// a JPEG one shot.
    private static func fileName(
        for file: LibraryPhoto.File, of files: [LibraryPhoto.File], besides names: inout Set<String>
    ) -> String {
        // A name comes from elsewhere and must not lead out of the folder.
        func clean(_ name: String) -> String {
            let name = String(name.map { "/:\0".contains($0) ? "-" : $0 })
            return name.hasPrefix(".") ? "_" + name.dropFirst() : name
        }
        let own = clean(file.name) as NSString
        let shared = (clean(files[0].name) as NSString).deletingPathExtension
        for stem in [shared, own.deletingPathExtension] {
            let name = "\(stem).\(own.pathExtension)"
            if names.insert(name.lowercased()).inserted { return name }
        }
        var number = 2
        while !names.insert("\(shared)-\(number).\(own.pathExtension)".lowercased()).inserted { number += 1 }
        return "\(shared)-\(number).\(own.pathExtension)"
    }

    private static func isDiskFull(_ error: Error) -> Bool {
        if error as? LibraryError == .diskFull { return true }
        let error = error as NSError
        if error.domain == NSCocoaErrorDomain, error.code == CocoaError.fileWriteOutOfSpace.rawValue { return true }
        if error.domain == NSPOSIXErrorDomain, error.code == Int(ENOSPC) { return true }
        return (error.userInfo[NSUnderlyingErrorKey] as? NSError).map(isDiskFull) ?? false
    }
}
