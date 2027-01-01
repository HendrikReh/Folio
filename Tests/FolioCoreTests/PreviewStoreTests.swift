import Foundation
import Testing

@testable import FolioCore

@Suite struct PreviewStoreTests {
    let store: PreviewStore

    init() {
        store = PreviewStore(
            root: FileManager.default.temporaryDirectory
                .appending(path: "folio-previews-\(UUID().uuidString)", directoryHint: .isDirectory))
    }

    /// Writes a stand-in for a preview of `bytes` bytes that was last used `daysAgo` days ago.
    @discardableResult
    private func put(_ uuid: String, _ level: PreviewLevel, bytes: Int = 100, daysAgo: Double = 0) throws -> URL {
        let url = store.url(for: uuid, level: level)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(count: bytes).write(to: url)
        try FileManager.default.setAttributes(
            [.modificationDate: Date.now.addingTimeInterval(-daysAgo * 86_400)], ofItemAtPath: url.path)
        return url
    }

    @Test func everyLevelHasItsOwnFannedOutFolder() {
        let uuid = "ABCDEF12-0000-4000-8000-000000000001"
        let name = "abcdef12-0000-4000-8000-000000000001.heic"
        #expect(store.url(for: uuid, level: .thumbnail).path.hasSuffix("/thumb/ab/cd/\(name)"))
        #expect(store.url(for: uuid, level: .standard).path.hasSuffix("/standard/ab/cd/\(name)"))
        #expect(store.url(for: uuid, level: .full).path.hasSuffix("/full/ab/cd/\(name)"))
        #expect(store.thumbnailURL(for: uuid) == store.url(for: uuid, level: .thumbnail))
        #expect(PreviewLevel.thumbnail < .standard && PreviewLevel.standard < .full)
    }

    @Test func usageCountsTheFilesOfOneLevel() throws {
        #expect(store.usage(of: .standard) == PreviewStore.Usage())
        try put("aa000000-1", .standard, bytes: 300)
        try put("bb000000-2", .standard, bytes: 200)
        try put("aa000000-1", .full, bytes: 5_000)

        #expect(store.usage(of: .standard) == PreviewStore.Usage(fileCount: 2, bytes: 500))
        #expect(store.usage(of: .full) == PreviewStore.Usage(fileCount: 1, bytes: 5_000))
        #expect(store.usage(of: .thumbnail) == PreviewStore.Usage())
        #expect(store.has(.standard, for: "AA000000-1"))
        #expect(!store.has(.full, for: "bb000000-2"))
    }

    @Test func clearingEmptiesALevelButNeverTheThumbnails() throws {
        try put("aa000000-1", .thumbnail)
        try put("aa000000-1", .standard, bytes: 300)
        try put("aa000000-1", .full)

        #expect(store.clear(.standard) == PreviewStore.Usage(fileCount: 1, bytes: 300))
        #expect(store.usage(of: .standard).fileCount == 0)
        #expect(store.usage(of: .full).fileCount == 1)

        #expect(store.clear(.thumbnail) == PreviewStore.Usage())
        #expect(store.shrink(.thumbnail, toBytes: 0) == PreviewStore.Usage())
        #expect(store.removeUnused(.thumbnail, since: .distantFuture) == PreviewStore.Usage())
        #expect(store.has(.thumbnail, for: "aa000000-1"))
    }

    @Test func previewsNotUsedForLongAreRemoved() throws {
        try put("aa000000-1", .full, daysAgo: 10)
        try put("bb000000-2", .full, daysAgo: 6)
        try put("cc000000-3", .full, daysAgo: 0)

        let removed = store.removeUnused(.full, since: Date.now.addingTimeInterval(-7 * 86_400))

        #expect(removed.fileCount == 1)
        #expect(!store.has(.full, for: "aa000000-1"))
        #expect(store.has(.full, for: "bb000000-2"))
        #expect(store.has(.full, for: "cc000000-3"))
    }

    @Test func usingAPreviewKeepsIt() throws {
        let old = try put("aa000000-1", .full, daysAgo: 10)
        store.markUsed(old)
        #expect(store.removeUnused(.full, since: Date.now.addingTimeInterval(-7 * 86_400)).fileCount == 0)
        #expect(store.has(.full, for: "aa000000-1"))
    }

    @Test func onlyAnotherFileHasAnotherNumber() throws {
        let file = try put("aa000000-1", .standard, daysAgo: 10)
        let number = try #require(store.fileNumber(.standard, for: "aa000000-1"))
        store.markUsed(file)
        #expect(store.fileNumber(.standard, for: "aa000000-1") == number)
        #expect(store.fileNumber(.full, for: "aa000000-1") == nil)

        // The way every preview is written: under another name, then renamed.
        let next = file.deletingLastPathComponent().appending(path: "next.tmp")
        try Data(contentsOf: file).write(to: next)
        try #require(rename(next.path, file.path) == 0)
        #expect(store.fileNumber(.standard, for: "aa000000-1") != number)
        store.remove(for: "aa000000-1")
        #expect(store.fileNumber(.standard, for: "aa000000-1") == nil)
    }

    @Test func shrinkingRemovesWhatWasUsedLongestAgo() throws {
        try put("aa000000-1", .standard, bytes: 400, daysAgo: 3)
        try put("bb000000-2", .standard, bytes: 400, daysAgo: 30)
        try put("cc000000-3", .standard, bytes: 400, daysAgo: 1)
        try put("dd000000-4", .standard, bytes: 400, daysAgo: 20)

        // Within the limit nothing goes.
        #expect(store.shrink(.standard, toBytes: 1_600).fileCount == 0)

        let removed = store.shrink(.standard, toBytes: 900)

        #expect(removed == PreviewStore.Usage(fileCount: 2, bytes: 800))
        #expect(store.has(.standard, for: "aa000000-1"))
        #expect(!store.has(.standard, for: "bb000000-2"))
        #expect(store.has(.standard, for: "cc000000-3"))
        #expect(!store.has(.standard, for: "dd000000-4"))
    }

    @Test func removingAPhotoTakesAllItsPreviews() throws {
        for level in PreviewLevel.allCases {
            try put("aa000000-1", level)
            try put("bb000000-2", level)
        }
        store.remove([.standard, .full], for: "aa000000-1")
        #expect(store.has(.thumbnail, for: "aa000000-1"))
        #expect(!store.has(.standard, for: "aa000000-1") && !store.has(.full, for: "aa000000-1"))

        store.remove(for: "bb000000-2")
        #expect(PreviewLevel.allCases.allSatisfy { !store.has($0, for: "bb000000-2") })
    }
}
