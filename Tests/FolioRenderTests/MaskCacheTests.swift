import CoreImage
import FolioCore
import Foundation
import Testing

@testable import FolioRender

/// What the subject and the sky detection share: when a picture is searched again.
@Suite struct MaskCacheTests {
    private struct Broken: Error {}

    private final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        var value: Int { lock.withLock { count } }
        func add() { lock.withLock { count += 1 } }
    }

    private let mask = CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 4, height: 4))

    /// A file that is no picture, so a real detector finds nothing in it.
    private func file() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "mask-\(UUID().uuidString)")
        try Data([1]).write(to: url)
        return url
    }

    @Test func rendersAtTheSameTimeSearchAPictureOnce() async throws {
        let url = try file()
        defer { try? FileManager.default.removeItem(at: url) }
        let cache = MaskCache(), searches = Counter(), mask = mask
        let found = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    await PictureWork.run {
                        let result = try? cache.mask(for: url) {
                            searches.add()
                            Thread.sleep(forTimeInterval: 0.1)
                            return mask
                        }
                        return result === mask
                    }
                }
            }
            return await group.reduce(into: 0) { $0 += $1 ? 1 : 0 }
        }
        #expect(found == 8)
        #expect(searches.value == 1)
    }

    /// Each search waits until the other one has started, which never happens if the
    /// pictures are searched one after the other.
    @Test func differentPicturesAreSearchedSideBySide() async throws {
        let first = try file(), second = try file()
        defer { for url in [first, second] { try? FileManager.default.removeItem(at: url) } }
        let cache = MaskCache()
        let started = [DispatchSemaphore(value: 0), DispatchSemaphore(value: 0)]
        @Sendable func search(_ url: URL, own: Int) async -> Bool {
            await PictureWork.run {
                var met = false
                _ = try? cache.mask(for: url) {
                    started[own].signal()
                    met = started[1 - own].wait(timeout: .now() + 60) == .success
                    return nil
                }
                return met
            }
        }
        async let one = search(first, own: 0)
        async let two = search(second, own: 1)
        let met = await (one, two)
        #expect(met.0 && met.1)
    }

    @Test func aMissIsKeptAndAFailureIsNot() throws {
        let url = try file()
        defer { try? FileManager.default.removeItem(at: url) }
        let cache = MaskCache()
        #expect(throws: Broken.self) { try cache.mask(for: url) { throw Broken() } }
        #expect(try cache.mask(for: url) { nil } == nil)
        // A second search would find something.
        #expect(try cache.mask(for: url) { mask } == nil)
    }

    /// The same URL value is asked both times: it remembers the date it read first.
    @Test func aChangedFileIsSearchedAgain() throws {
        let url = try file()
        defer { try? FileManager.default.removeItem(at: url) }
        let subjects = SubjectMask()
        subjects.set(mask, for: url)
        #expect(subjects.mask(for: url) === mask)
        try Data([1, 2]).write(to: url)
        #expect(subjects.mask(for: url) == nil)
    }
}
