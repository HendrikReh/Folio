import CoreGraphics
import FolioCatalog
import FolioCore
import FolioImport
import Foundation
import ImageIO
import Synchronization
import Testing
import UniformTypeIdentifiers
@testable import Folio

@Suite @MainActor struct FaceCropTests {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    /// A face in the left (red) or right (blue) half of the picture.
    private func face(_ id: Int64, x: Double, of uuid: String = "0123") throws -> FaceInfo {
        let json = #"{"id": \#(id), "assetId": 1, "x": \#(x), "y": 0.4, "w": 0.1, "h": 0.2, "assetUUID": "\#(uuid)"}"#
        return try JSONDecoder().decode(FaceInfo.self, from: Data(json.utf8))
    }

    private func write(width: Int, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let height = width / 2
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: width / 2, y: 0, width: width / 2, height: height))
        let target = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        let image = try #require(context.makeImage())
        CGImageDestinationAddImage(target, image, nil)
        try #require(CGImageDestinationFinalize(target))
    }

    private func isRed(_ image: CGImage) throws -> Bool {
        var pixel = [UInt8](repeating: 0, count: 4)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return pixel[0] > 200 && pixel[2] < 50
    }

    @Test func facesOfOnePhotoShareItsDecoding() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let previews = PreviewStore(root: root)
        try write(width: 2000, to: previews.url(for: "0123", level: .standard))
        try write(width: 2000, to: previews.url(for: "4567", level: .standard))
        let decodes = Mutex<[String]>([])
        let crops = FaceCrops { url in
            decodes.withLock { $0.append(url.lastPathComponent) }
            return PreviewRenderer.facePicture(at: url)
        }

        let faces = try (0..<8).map { try face(Int64($0), x: $0 < 4 ? 0.1 : 0.8) } + [face(8, x: 0.1, of: "4567")]
        let tasks = faces.map { face in Task { await crops.image(for: face, previews: previews) } }
        for (index, task) in tasks.enumerated() {
            let image = try #require(await task.value)
            #expect(try isRed(image) == (index < 4 || index == 8))
            // 1.6 times the longer edge of the face, 200 pixels, made smaller. Whole
            // pixels can make one edge a little longer than the other.
            #expect(max(image.width, image.height) == 256 && min(image.width, image.height) >= 254)
        }
        #expect(decodes.withLock { $0.count } == 2)

        // From the cache.
        _ = await crops.image(for: faces[0], previews: previews)
        #expect(decodes.withLock { $0.count } == 2)
    }

    @Test func aFaceComesFromTheThumbnailWithoutAPreview() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let previews = PreviewStore(root: root)
        let crops = FaceCrops()
        #expect(await crops.image(for: try face(1, x: 0.8), previews: previews) == nil)

        try write(width: 400, to: previews.thumbnailURL(for: "0123"))
        let image = try #require(await crops.image(for: try face(1, x: 0.8), previews: previews))
        #expect(try !isRed(image))
        // 1.6 times 40 pixels, not made larger.
        #expect((64...66).contains(image.width))
    }
}
