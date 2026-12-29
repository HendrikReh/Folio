import FolioCore
import Foundation
import Photos
import Synchronization
import Testing

@testable import FolioImport

@Suite final class LibraryOriginalsTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "folio-originals-\(UUID().uuidString)")

    init() throws { try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: root) }

    private func photo(_ names: String..., day: Int? = nil, failing: (any Error)? = nil) -> LibraryPhoto {
        LibraryPhoto(taken: day.map { Date(timeIntervalSince1970: Double($0) * 86_400) }) {
            names.map { name in
                LibraryPhoto.File(name: name) { url in
                    try Data(name.utf8).write(to: url)
                    if let failing, name == names.last { throw failing }
                }
            }
        }
    }

    private func names(in folder: URL) throws -> [String] {
        try FileManager.default.subpathsOfDirectory(atPath: folder.path).filter { $0.contains(".") }.sorted()
    }

    @Test func everyPhotoHasAFolderInTheOrderOfTheDays() async throws {
        let counts = Mutex<[Int]>([])
        var photos = [
            photo("IMG_1.JPG", "IMG_1.CR2", day: 3), photo("IMG_1.HEIC", day: 1), photo("undated.png"),
            photo("IMG_1.jpg", day: 2),
        ]
        photos += (4..<11).map { photo("later.jpg", day: $0) }
        let originals = try await LibraryOriginals.fetch(photos, into: root) { count in counts.withLock { $0.append(count) } }
        #expect(try names(in: originals.folder) == [
            "01/IMG_1.HEIC", "02/IMG_1.jpg", "03/IMG_1.CR2", "03/IMG_1.JPG", "04/later.jpg", "05/later.jpg",
            "06/later.jpg", "07/later.jpg", "08/later.jpg", "09/later.jpg", "10/later.jpg", "11/undated.png",
        ])
        #expect(originals.errors.count == 0 && counts.withLock { $0 } == Array(1...11))
        let raw = originals.folder.appending(path: "03/IMG_1.CR2")
        #expect(try Data(contentsOf: raw) == Data("IMG_1.CR2".utf8))
        #expect(try FileManager.default.attributesOfItem(atPath: raw.path)[.modificationDate] as? Date == Date(timeIntervalSince1970: 3 * 86_400))
        originals.remove()
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }

    @Test func theFilesOfAPhotoShareOneName() async throws {
        let originals = try await LibraryOriginals.fetch(
            [photo("IMG_1.JPG", "RAW_7.DNG"), photo("a.jpg", "a.JPG"), photo("../out:side.jpg"), photo(".hidden.jpg")],
            into: root)
        #expect(try names(in: originals.folder) == [
            "1/IMG_1.DNG", "1/IMG_1.JPG", "2/a-2.JPG", "2/a.jpg", "3/_.-out-side.jpg", "4/_hidden.jpg",
        ])
    }

    @Test func aPhotoComesWholeOrNotAtAll() async throws {
        let offline = NSError(domain: "Test", code: 1, userInfo: [NSLocalizedDescriptionKey: "offline"])
        let originals = try await LibraryOriginals.fetch([
            photo("one.jpg", "one.CR2", day: 1, failing: offline), photo("two.jpg", day: 2), photo("moving.gif", day: 3),
            LibraryPhoto(taken: nil) { [] }, photo("three.gif", "three.CR3", day: 4),
        ], into: root)
        #expect(try names(in: originals.folder) == ["2/two.jpg", "4/three.CR3"])
        #expect(Set(originals.errors.messages) == Set([
            LibraryError.failed("one.CR2", reason: "offline"), .unsupported("moving.gif"), .notThere,
        ].map(\.localizedDescription)))
    }

    @Test func aFullDiskEndsTheRunAndLeavesNothing() async throws {
        let full = CocoaError(.fileWriteUnknown, userInfo: [NSUnderlyingErrorKey: POSIXError(.ENOSPC)])
        await #expect(throws: LibraryError.diskFull) {
            try await LibraryOriginals.fetch([photo("one.jpg"), photo("two.jpg", failing: full)], into: root)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }

    @Test func cancellingLeavesNothing() async throws {
        let (started, start) = AsyncStream.makeStream(of: Void.self)
        let slow = LibraryPhoto(taken: nil) {
            [LibraryPhoto.File(name: "slow.jpg") { url in
                try Data("part".utf8).write(to: url)
                start.yield()
                try await Task.sleep(for: .seconds(60))
            }]
        }
        let task = Task { [root] in try await LibraryOriginals.fetch([slow, slow], into: root) }
        for await _ in started { break }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }

    /// The number of a process that has ended stands for a Folio that did.
    @Test func leftoversOfAnEndedFolioAreRemoved() async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/true")
        try process.run()
        process.waitUntilExit()
        let own = try await LibraryOriginals.fetch([photo("one.jpg")], into: root).folder.lastPathComponent
        let stays = [own, "Folio-Originals-1-other", "Folio-Originals-x", "Holiday"]
        for name in stays.dropFirst() + ["Folio-Originals-\(process.processIdentifier)-old"] {
            try FileManager.default.createDirectory(at: root.appending(path: name), withIntermediateDirectories: true)
        }
        LibraryOriginals.removeLeftovers(in: root)
        #expect(try Set(FileManager.default.contentsOfDirectory(atPath: root.path)) == Set(stays))
    }

    // MARK: Apple Photos

    @Test func aNameWithoutAKnownExtensionGetsOne() {
        #expect(ApplePhotos.fileName("IMG_1.JPG", type: "public.heic") == "IMG_1.JPG")
        #expect(ApplePhotos.fileName("IMG_1", type: "public.jpeg") == "IMG_1.jpeg")
        #expect(ApplePhotos.fileName("IMG_1", type: "com.canon.cr2-raw-image") == "IMG_1.cr2")
        #expect(ApplePhotos.fileName("moving.gif", type: "com.compuserve.gif") == "moving.gif")
    }

    /// Without a usage description macOS would end the tests.
    @Test func withoutAUsageDescriptionThereIsNoAccess() { #expect(!ApplePhotos.isAvailable) }

    private func transfer(cancelled: @escaping @Sendable (Int32) -> Void = { _ in }) throws -> (ApplePhotos.Transfer, URL) {
        let url = root.appending(path: UUID().uuidString)
        try Data().write(to: url)
        return (ApplePhotos.Transfer(try FileHandle(forWritingTo: url), cancel: cancelled), url)
    }

    @Test func aTransferWritesAllItGets() async throws {
        let (transfer, url) = try transfer { _ in Issue.record("cancelled") }
        try await withCheckedThrowingContinuation { continuation in
            transfer.begin(continuation) {
                // PhotoKit may be through before it returns the number of the request.
                for part in ["one ", "two"] { transfer.write(Data(part.utf8)) }
                transfer.end(nil)
                return 7
            }
        }
        #expect(try String(contentsOf: url, encoding: .utf8) == "one two")
    }

    @Test func aTransferEndsOnce() async throws {
        let requests = Mutex<[Int32]>([])
        let (transfer, url) = try transfer { id in requests.withLock { $0.append(id) } }
        await #expect(throws: CancellationError.self) {
            try await withCheckedThrowingContinuation { continuation in
                transfer.begin(continuation) { 7 }
                transfer.write(Data("one".utf8))
                transfer.end(CancellationError())
                // What still comes in changes nothing.
                transfer.write(Data("two".utf8))
                transfer.end(nil)
            }
        }
        #expect(requests.withLock { $0 } == [7])
        #expect(try String(contentsOf: url, encoding: .utf8) == "one")
    }

    @Test func aTransferCancelledBeforeItBeginsNeverStarts() async throws {
        let (transfer, _) = try transfer()
        transfer.end(CancellationError())
        await #expect(throws: CancellationError.self) {
            try await withCheckedThrowingContinuation { continuation in
                transfer.begin(continuation) {
                    Issue.record("started")
                    return 7
                }
            }
        }
    }
}
