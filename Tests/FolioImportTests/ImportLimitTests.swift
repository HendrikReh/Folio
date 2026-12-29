import FolioCore
import Foundation
import ImageIO
import Synchronization
import Testing

@testable import FolioCatalog
@testable import FolioImport
@testable import FolioRender

/// How many files an import works on at once. The decoder uses the whole Mac for one picture
/// already: more of them at once are no faster, and the loupe waits. A JPEG takes one core.
extension ImporterTests {
    /// Holds its callers until `needed` of them are there at the same time. All tests share
    /// the places of `PictureWork`, so on a busy Mac that can take a while.
    private final class Meeting: @unchecked Sendable {
        private let condition = NSCondition()
        private let needed: Int
        private var present = 0
        private var isOver = false
        private(set) var tookPlace = false

        init(needed: Int) { self.needed = needed }

        func join() {
            condition.withLock {
                present += 1
                if present >= needed, !isOver { tookPlace = true }
                let end = Date.now.addingTimeInterval(60)
                while !tookPlace, !isOver { isOver = !condition.wait(until: end) }
                present -= 1
                condition.broadcast()
            }
        }
    }

    /// The most thumbnails under way at once, by file type.
    private func thumbnailsAtOnce(
        _ importer: Importer, jpegs: Meeting? = nil
    ) async throws -> (result: ImportProgress, most: [String: Int]) {
        let running = Mutex([String: Int]()), most = Mutex([String: Int]())
        var importer = importer
        importer.writeThumbnail = { source, url, target in
            let kind = url.pathExtension
            let count = running.withLock { $0[kind, default: 0] += 1; return $0[kind]! }
            most.withLock { $0[kind] = max($0[kind] ?? 0, count) }
            if kind == "jpg", let jpegs { jpegs.join() } else { Thread.sleep(forTimeInterval: 0.05) }
            defer { running.withLock { $0[kind]! -= 1 } }
            try ImageReader.writeThumbnail(from: source, url: url, to: target)
        }
        let result = try await importer.addFolder(photos)
        return (result, most.withLock { $0 })
    }

    @Test func onlyWhatIsReadQuicklyGoesBeyondTheLimitForDecoding() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try makeJPEG(named: "a00.jpg", date: "2016:08:14 10:00:00")
        let source = try #require(CGImageSourceCreateWithURL(photos.appending(path: "a00.jpg") as CFURL, nil))
        let picture = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        try PreviewRenderer.writeHEIC(picture, to: photos.appending(path: "b00.heic"), quality: 0.8, failure: .thumbnailFailed(photos))
        for index in 1..<20 {
            for name in ["a", "b"] {
                let kind = name == "a" ? "jpg" : "heic"
                try FileManager.default.copyItem(
                    at: photos.appending(path: "\(name)00.\(kind)"),
                    to: photos.appending(path: "\(name)\(String(format: "%02d", index)).\(kind)"))
            }
        }
        var importer = Importer(catalog: catalog)
        #expect(importer.concurrency == PictureWork.readLimit)
        importer.concurrency = 8
        let jpegs = Meeting(needed: PictureWork.backgroundLimit + 1)
        let (result, most) = try await thumbnailsAtOnce(importer, jpegs: jpegs)
        #expect(result.imported == 40 && result.failed == 0)
        #expect(jpegs.tookPlace)
        #expect(try #require(most["heic"]) <= PictureWork.backgroundLimit)
        let grid = try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        #expect(grid.count == 40)
        #expect(grid.allSatisfy { PreviewRenderer.cached(.thumbnail, for: $0.uuid, in: catalog.previews) != nil })
    }

    /// Whoever asks for less gets less for everything.
    @Test func aLowerLimitCountsForDecodingToo() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        for index in 0..<4 { try makeJPEG(named: "\(index).jpg", date: "2016:08:14 10:00:00") }
        var importer = Importer(catalog: catalog)
        importer.concurrency = 1
        #expect(try await thumbnailsAtOnce(importer).most == ["jpg": 1])
    }

    /// A CR2 describes its embedded JPEG in the first directory. Old ones embed a small one.
    @Test(arguments: [(5184, 3456, true), (3456, 5184, true), (1536, 1024, false)])
    func fullSizePictureInACR2(width: Int, height: Int, isFullSize: Bool) throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let url = photos.appending(path: "a.CR2")
        let first = TIFFDirectory([.short(256, [width]), .short(257, [height])])
        try (Data([0x49, 0x49, 42, 0, 8, 0, 0, 0]) + first.data(at: 8)).write(to: url)
        #expect(EmbeddedPicture.isFullSize(in: url, longEdge: 5184) == isFullSize)
        #expect(!EmbeddedPicture.isFullSize(in: url, longEdge: 0))
        // The first directory of other RAWs can describe the RAW data.
        let other = photos.appending(path: "a.ARW")
        try FileManager.default.copyItem(at: url, to: other)
        #expect(!EmbeddedPicture.isFullSize(in: other, longEdge: 5184))
    }
}
