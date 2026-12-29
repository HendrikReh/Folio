import FolioCore
import Foundation
import Testing

@testable import FolioRender

/// Files laid out like a CR2: small directories at the beginning, a preview, and the RAW
/// data as lossless JPEG at the end.
@Suite struct OriginalCheckTests {
    private func check(
        _ data: Data, as name: String = "a.cr2", _ depth: OriginalCheck.Depth = .everything
    ) throws -> OriginalCheck.Outcome {
        let url = Self.url(name)
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        return try OriginalCheck.run(url, depth: depth)
    }

    private static func url(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appending(path: "folio-check-\(UUID().uuidString)-\(name)")
    }

    /// A noisy picture like a sensor's, or a plain one.
    private static func stream(plain: Bool = false, seed: UInt64 = 7) -> Data {
        var state = seed
        let samples = (0..<(512 * 256)).map { index -> UInt16 in
            guard !plain else { return 15_000 }
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return UInt16(2_000 + index % 512 + Int(state >> 58))
        }
        return samples.withUnsafeBufferPointer { LosslessJPEG.encode($0, width: 256, height: 256, components: 2) }
    }

    /// The first directory holds a preview of 3,000 bytes, the second one the RAW data. The
    /// second is reached as `SubIFD` or, as in a CR2, as the next one.
    private static func file(_ raw: Data, chained: Bool = false, compression: Int = 6) -> (data: Data, rawStart: Int) {
        let (second, preview) = (512, 1_024)
        let start = preview + 3_000
        // A PowerShot calls uncompressed pixels JPEG.
        var main = TIFFDirectory([.short(259, [6]), .long(273, [preview]), .long(279, [3_000])])
        if !chained { main.set(.long(330, [second])) }
        var data = Data([0x49, 0x49, 42, 0, 16, 0, 0, 0]) + Data("CR\u{2}\0".utf8)
        data += Data([UInt8(second & 0xFF), UInt8(second >> 8), 0, 0])
        data += main.data(at: 16)
        if chained {
            // The number after the entries says where the next directory stands.
            let next = 16 + 2 + 3 * 12
            data.replaceSubrange(next..<(next + 4), with: [UInt8(second & 0xFF), UInt8(second >> 8), 0, 0])
        }
        data.count = second
        data += TIFFDirectory([.short(259, [compression]), .long(273, [start]), .long(279, [raw.count])]).data(at: second)
        data.count = preview
        data += Data(repeating: 0x5A, count: 3_000) + raw
        return (data, start)
    }

    @Test(arguments: [false, true]) func aCompleteFileIsIntact(chained: Bool) throws {
        let (data, _) = Self.file(Self.stream(), chained: chained)
        #expect(data.count > 60_000)
        #expect(try check(data) == .intact)
        #expect(try check(data, .structure) == .intact)
    }

    @Test(arguments: [false, true]) func aFileCutOffSaysHowMuchIsMissing(chained: Bool) throws {
        let (data, start) = Self.file(Self.stream(), chained: chained)
        for length in [data.count - 1, start + 100, start, 2_000] {
            for depth in [OriginalCheck.Depth.structure, .everything] {
                let expected = OriginalCheck.Finding(damage: .truncated, missingBytes: data.count - length)
                #expect(try check(data.prefix(length), depth) == .damaged(expected), "\(length)")
            }
        }
        // Too short to say what it held.
        for length in [0, 7, 100, 600] {
            #expect(try check(data.prefix(length), .structure).finding?.damage == .truncated, "\(length)")
        }
    }

    /// Blocks of another file in the middle: the length is right, the picture is not.
    @Test func foreignBlocksInTheRawDataAreFound() throws {
        let (data, start) = Self.file(Self.stream())
        let other = Data((0..<4_096).map { UInt8(truncatingIfNeeded: $0 &* 197 &+ $0 >> 3) })
        let words = (0..<200).map { "<rdf:li>Keyword \($0 * 7_919 % 1_000)</rdf:li>" }.joined(separator: "\n")
        let text = Data(words.utf8.prefix(4_096))
        let wideText = Data(words.utf16.prefix(2_048).flatMap { [UInt8($0), 0] })
        // From another photo, and so without anything that cannot stand in one.
        let photo = Self.stream(seed: 99)[30_000..<34_096]
        for block in [other, Data(count: 4_096), text, wideText, photo] {
            #expect(block.count == 4_096)
            for offset in [start, start + 60, start + 20_000, data.count - block.count] {
                var damaged = data
                damaged.replaceSubrange(offset..<(offset + block.count), with: block)
                #expect(damaged.count == data.count)
                #expect(try check(damaged).finding == .init(damage: .corrupt), "\(block.prefix(3)) at \(offset)")
                // The length alone cannot tell.
                #expect(try check(damaged, .structure) == .intact)
            }
        }
    }

    /// A sky burnt out to one value is stored as a long row of zeros.
    @Test func aPlainAreaIsNoDamage() throws {
        let plain = Self.stream(plain: true)
        #expect(plain.range(of: Data(count: 2_048)) != nil)
        #expect(try check(Self.file(plain).data) == .intact)
    }

    /// One to four components with their own numbers of rows, as the cameras write them.
    @Test func everyShapeIsCounted() throws {
        for (width, height, components) in [(1, 1, 1), (7, 3, 1), (640, 9, 2), (31, 77, 3), (100, 40, 4)] {
            let samples = (0..<(width * height * components)).map { UInt16(truncatingIfNeeded: $0 * $0 * 31 % 16_000) }
            let stream = samples.withUnsafeBufferPointer {
                LosslessJPEG.encode($0, width: width, height: height, components: components)
            }
            #expect(LosslessJPEG.isUndamaged(stream), "\(width) × \(height) × \(components)")
            // A row more or less than the header says.
            let rows = try #require(stream.range(of: Data([0xFF, 0xC3]))).lowerBound + 5
            for change in [1, -1] where height + change > 0 {
                var other = stream
                other[rows + 1] = UInt8(height + change)
                #expect(!LosslessJPEG.isUndamaged(other) || width * components < 8)
            }
        }
    }

    @Test func otherCompressionsAreOnlyCheckedForTheirLength() throws {
        let noise = Data((0..<9_000).map { UInt8(truncatingIfNeeded: $0 &* 197) })
        for compression in [1, 32_767, 34_713] {
            let (data, _) = Self.file(noise, compression: compression)
            #expect(try check(data) == .intact)
            #expect(try check(data.dropLast(50)).finding == .init(damage: .truncated, missingBytes: 50))
        }
    }

    @Test func aRAFSaysWhereItsPartsEnd() throws {
        var data = Data("FUJIFILMCCD-RAW ".utf8)
        data.count = 84
        for number in [160, 1_000, 1_160, 200, 1_360, 5_000] {
            data.append(contentsOf: [0, 0, UInt8(number >> 8), UInt8(number & 0xFF)])
        }
        data.count = 6_360
        #expect(try check(data, as: "a.raf") == .intact)
        #expect(
            try check(data.prefix(4_000), as: "a.raf") == .damaged(.init(damage: .truncated, missingBytes: 2_360)))
        #expect(try check(data.prefix(90), as: "a.raf").finding?.damage == .truncated)
    }

    @Test func aFileWithoutItsBeginningIsDamaged() throws {
        let (data, _) = Self.file(Self.stream())
        #expect(try check(Data(count: 4_096) + data.dropFirst(4_096)).finding?.damage == .corrupt)
        // Nothing to say about other formats, nor about a JPEG that calls itself CR2.
        #expect(try check(Data(count: 4_096), as: "a.cr3") == .unsupported)
        #expect(try check(Data("picture".utf8), as: "a.png") == .unsupported)
        #expect(try check(Data([0xFF, 0xD8, 0xFF, 0xE0]) + Data(count: 99)) == .unsupported)
        #expect(throws: (any Error).self) { try OriginalCheck.run(Self.url("gone.cr2"), depth: .structure) }
    }

    /// Numbers that point anywhere must not end in a crash or go round in circles.
    @Test func aBrokenDirectoryIsNoTrouble() throws {
        let samples = (0..<128).map { UInt16($0 * 37 % 101) }
        let small = samples.withUnsafeBufferPointer { LosslessJPEG.encode($0, width: 8, height: 8, components: 2) }
        let (data, start) = Self.file(small)
        for index in Array(0..<150) + Array(512..<600) + Array(start..<(start + 120)) {
            for value in [UInt8(0), 0x7F, 0xFF] {
                var damaged = data
                damaged[index] = value
                _ = try check(damaged)
            }
        }
        var circle = Self.file(Self.stream(), chained: true).data
        circle.replaceSubrange((512 + 2 + 3 * 12)..<(512 + 2 + 3 * 12 + 4), with: [16, 0, 0, 0])
        #expect(try check(circle) == .intact)
    }

    @Test func messagesNameTheFileAndWhatIsMissing() {
        let cut = OriginalCheck.Finding(damage: .truncated, missingBytes: 26_975_383)
        #expect(cut.message(for: "a.cr2").hasPrefix("a.cr2: \(FileDamage.truncated.title), "))
        #expect(cut.message(for: "a.cr2").contains("27"))
        #expect(OriginalCheck.Finding(damage: .corrupt).message(for: "a.cr2") == "a.cr2: \(FileDamage.corrupt.title)")
    }
}
