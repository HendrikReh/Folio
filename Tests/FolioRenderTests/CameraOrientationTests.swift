import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import FolioCore
@testable import FolioRender

/// Which way up a Canon RAW is when its orientation tag keeps it to itself.
@Suite struct CameraOrientationTests {
    private func little(_ value: Int, _ size: Int) -> [UInt8] {
        (0..<size).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }
    }

    /// Canon's block of camera facts: AA AA, some bytes, BB BB, `gap` bytes, 0x101, four
    /// bytes, how the camera was held, and the same number again with another meaning.
    private func cameraInfo(held: UInt8, gap: Int = 64) -> [UInt8] {
        [0xAA, 0xAA] + [UInt8](repeating: 7, count: 49) + [0xBB, 0xBB] + [UInt8](repeating: 9, count: gap)
            + little(0x101, 4) + little(1, 4) + [held] + [UInt8](repeating: 0, count: 151)
            + little(0x101, 4) + little(1, 4) + [1] + [UInt8](repeating: 0, count: 60)
    }

    /// Maker notes that stood at `origin` in the camera's file: another field first, then the block.
    private func makerNote(_ info: [UInt8], origin: Int, type: Int = 7) -> [UInt8] {
        let count = 2
        let start = 2 + count * 12 + 4
        return little(count, 2)
            + little(0x06, 2) + little(3, 2) + little(1, 4) + little(5, 4)
            + little(0x0D, 2) + little(type, 2) + little(info.count, 4) + little(origin + start, 4)
            + little(0, 4) + info
    }

    /// The beginning of a CR2: the main directory, the EXIF directory, the maker notes.
    private func cr2(held: UInt8, tag: Int? = 1, make: String = "Canon", gap: Int = 64, type: Int = 7) -> Data {
        var main = TIFFDirectory([.ascii(271, make), .long(34665, [0])])
        if let tag { main.set(.short(274, [tag])) }
        let exifOffset = 16 + main.byteCount
        main.set(.long(34665, [exifOffset]))
        var exif = TIFFDirectory([.short(34855, [320])])
        // The values begin behind the two entries.
        let origin = exifOffset + 2 + 2 * 12 + 4
        let note = makerNote(cameraInfo(held: held, gap: gap), origin: origin, type: type)
        exif.set(TIFFField(tag: 37500, type: 7, count: note.count, bytes: Data(note)))
        return Data([0x49, 0x49, 42, 0] + little(16, 4) + [UInt8](repeating: 0, count: 8))
            + main.data(at: 16) + exif.data(at: exifOffset)
    }

    /// The beginning of a DNG made of a CR2 whose maker notes stood at `origin`.
    private func dng(held: UInt8, tag: Int = 1, origin: Int = 996, marker: String = "MakN") -> Data {
        let note = makerNote(cameraInfo(held: held), origin: origin)
        let big = (0..<4).map { UInt8(truncatingIfNeeded: note.count >> (8 * (3 - $0))) }
        let bigOrigin = (0..<4).map { UInt8(truncatingIfNeeded: origin >> (8 * (3 - $0))) }
        let data = Array("Adobe\0\(marker)".utf8) + big + [0x49, 0x49] + bigOrigin + note
        let main = TIFFDirectory([.ascii(271, "Canon"), .short(274, [tag]), .bytes(50740, data)])
        return Data([0x49, 0x49, 42, 0] + little(8, 4)) + main.data(at: 8)
    }

    @Test func theCamerasNoteDecidesWhenTheTagSaysUpright() {
        #expect(CameraOrientation.read(head: cr2(held: 0), isDNG: false) == nil)
        #expect(CameraOrientation.read(head: cr2(held: 1), isDNG: false) == .right)
        #expect(CameraOrientation.read(head: cr2(held: 2), isDNG: false) == .left)
        // Some models have the number right behind the mark.
        #expect(CameraOrientation.read(head: cr2(held: 2, gap: 0), isDNG: false) == .left)
        // A file without the tag counts as one that says upright.
        #expect(CameraOrientation.read(head: cr2(held: 1, tag: nil), isDNG: false) == .right)
    }

    @Test func aTagThatSpeaksIsBelieved() {
        for tag in [3, 6, 8] {
            #expect(CameraOrientation.read(head: cr2(held: 1, tag: tag), isDNG: false) == nil)
            #expect(CameraOrientation.read(head: dng(held: 1, tag: tag), isDNG: true) == nil)
        }
    }

    @Test func aDNGCarriesTheNoteInAdobesPrivateData() {
        #expect(CameraOrientation.read(head: dng(held: 1), isDNG: true) == .right)
        #expect(CameraOrientation.read(head: dng(held: 2, origin: 70_000), isDNG: true) == .left)
        #expect(CameraOrientation.read(head: dng(held: 0), isDNG: true) == nil)
        #expect(CameraOrientation.read(head: dng(held: 2, marker: "Nope"), isDNG: true) == nil)
        // The note of a CR2 does not count in a DNG, which says itself what it is.
        #expect(CameraOrientation.read(head: cr2(held: 2), isDNG: true) == nil)
    }

    @Test func othersAreLeftAlone() throws {
        #expect(CameraOrientation.read(head: cr2(held: 2, make: "SONY"), isDNG: false) == nil)
        // An old camera's list of numbers is not the block.
        #expect(CameraOrientation.read(head: cr2(held: 2, type: 3), isDNG: false) == nil)
        // A value no camera writes: the number further on must not stand in for it.
        #expect(CameraOrientation.read(head: cr2(held: 9), isDNG: false) == nil)

        // Only the extensions of a Canon RAW and of a DNG are looked into at all.
        let folder = FileManager.default.temporaryDirectory.appending(path: "folio-orientation-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for (name, expected) in [("a.CR2", CGImagePropertyOrientation.left), ("a.jpg", nil), ("a.arw", nil)] {
            let url = folder.appending(path: name)
            try cr2(held: 2).write(to: url)
            #expect(CameraOrientation.read(from: url) == expected)
        }
        #expect(CameraOrientation.read(from: folder.appending(path: "missing.cr2")) == nil)
    }

    @Test func aBrokenFileIsNoTrouble() {
        for (whole, isDNG) in [(cr2(held: 2), false), (dng(held: 2), true)] {
            for length in 0..<whole.count {
                _ = CameraOrientation.read(head: whole.prefix(length), isDNG: isDNG)
            }
            // Every byte wrong once: offsets and lengths that point anywhere.
            for index in whole.indices {
                var damaged = whole
                damaged[index] = 0xFF
                _ = CameraOrientation.read(head: damaged, isDNG: isDNG)
            }
        }
    }

    /// A picture of 3 × 2 pixels whose top left corner is white and the rest black.
    @Test func aPictureIsTurnedTheRightWay() throws {
        let context = try #require(
            CGContext(
                data: nil, width: 3, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 3, height: 2))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 1, width: 1, height: 1))
        let image = try #require(context.makeImage())

        /// Column and row of the white pixel, counted from the top left.
        func white(_ image: CGImage) throws -> [Int] {
            let data = try #require(image.dataProvider?.data as Data?)
            for y in 0..<image.height {
                for x in 0..<image.width where data[y * image.bytesPerRow + x * image.bitsPerPixel / 8] > 200 {
                    return [x, y]
                }
            }
            return []
        }
        #expect(try white(image) == [0, 0])
        let clockwise = CameraOrientation.turned(image, to: .right)
        #expect(clockwise.width == 2 && clockwise.height == 3)
        #expect(try white(clockwise) == [1, 0])
        let counterclockwise = CameraOrientation.turned(image, to: .left)
        #expect(counterclockwise.width == 2 && counterclockwise.height == 3)
        #expect(try white(counterclockwise) == [0, 2])
        #expect(CameraOrientation.turned(image, to: .up).width == 3)
    }
}

extension RawSampleTests {
    private static func facts(_ url: URL) -> (tag: Int, noted: CGImagePropertyOrientation)? {
        guard let head = try? FileHandle(forReadingFrom: url).read(upToCount: 1 << 20) else { return nil }
        return CameraOrientation.facts(head: head, isDNG: url.pathExtension.lowercased() == "dng")
    }

    private static let toldFiles = (RawSamples.files + RawSamples.pureRawFiles).filter { (facts($0)?.tag ?? 1) != 1 }

    /// Each RAW with the DNG PureRAW made of it.
    private static let pairs: [(raw: URL, dng: URL)] = RawSamples.files.compactMap { raw in
        let name = raw.deletingPathExtension().lastPathComponent + "-"
        return RawSamples.pureRawFiles.first { $0.lastPathComponent.hasPrefix(name) }.map { (raw, $0) }
    }

    /// Where the tag does speak, the camera's note says the same: that is what shows
    /// that the note is read from the right place and turned the right way.
    @Test(.enabled(if: !toldFiles.isEmpty, "no Canon file in portrait whose tag says so"), arguments: toldFiles)
    func theCamerasNoteAgreesWithATagThatSpeaks(_ url: URL) throws {
        let facts = try #require(Self.facts(url))
        #expect(Int(facts.noted.rawValue) == facts.tag)
    }

    /// The DNG PureRAW made of a RAW stands the same way up as the RAW.
    @Test(.enabled(if: !pairs.isEmpty, "no RAW with its DNG from DxO PureRAW"))
    func aDNGStandsLikeTheRawItWasMadeOf() async throws {
        for (url, dng) in Self.pairs {
            let name = url.lastPathComponent
            #expect(CameraOrientation.read(from: dng) == CameraOrientation.read(from: url), "\(name)")
            let (raw, linear) = (try await open(url), try await open(dng))
            #expect((raw.size.width < raw.size.height) == (linear.size.width < linear.size.height), "\(name)")
        }
    }
}
