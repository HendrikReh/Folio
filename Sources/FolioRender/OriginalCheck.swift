import FolioCore
import Foundation

/// Tells whether an original is damaged, without developing it.
///
/// Neither ImageIO nor `CIRAWFilter` says so: a RAW cut off after its embedded preview opens
/// and shows that preview, and one with a few foreign blocks in the middle develops into a
/// black picture without an error.
///
/// The check reads through `FileHandle` and does not map the file: a drive that fails or is
/// unplugged meanwhile then gives an error and does not end the app.
public enum OriginalCheck {
    public enum Depth: Sendable {
        /// Compares the length of the file with what its directories point to. Takes a few
        /// reads near the beginning, so an import does it for every file.
        case structure
        /// Reads the RAW data too, as far as it is lossless JPEG: CR2 and most DNGs.
        case everything
    }

    public enum Outcome: Sendable, Equatable {
        case intact
        case damaged(Finding)
        /// Not a format whose structure Folio reads: JPEG, PNG, HEIC, CR3, ORF and RW2.
        case unsupported

        public var finding: Finding? {
            guard case .damaged(let finding) = self else { return nil }
            return finding
        }
    }

    public struct Finding: Sendable, Equatable {
        public var damage: FileDamage
        /// How many bytes are missing at least, if the file says so.
        public var missingBytes: Int?

        public init(damage: FileDamage, missingBytes: Int? = nil) {
            self.damage = damage
            self.missingBytes = missingBytes
        }

        public func message(for fileName: String) -> String {
            guard let missingBytes else { return "\(fileName): \(damage.title)" }
            let size = missingBytes.formatted(.byteCount(style: .file).locale(L10n.locale))
            return "\(fileName): \(damage.title), "
                + L10n.text("es fehlen mindestens \(size)", en: "at least \(size) missing")
        }
    }

    public static func run(_ url: URL, depth: Depth) throws -> Outcome {
        // FileHandle leaves autoreleased buffers behind, here up to a whole RAW per file.
        try autoreleasepool {
            let file = try OriginalFile(url)
            defer { file.close() }
            let head = try file.read(0..<min(file.size, 8)) ?? Data()
            if head.starts(with: Data("FUJIFILM".utf8)) { return try checkRAF(file) }
            if let bigEndian = TIFFWalk.byteOrder(head) {
                return try TIFFWalk(file: file, bigEndian: bigEndian).check(depth)
            }
            // The beginning of a file that must be one of the two is gone. A JPEG that
            // somebody renamed is none of our business.
            let isKnown = ["arw", "cr2", "dng", "nef", "raf"].contains(url.pathExtension.lowercased())
            guard isKnown, !head.starts(with: [0xFF, 0xD8]) else { return .unsupported }
            return .damaged(Finding(damage: file.size < 8 ? .truncated : .corrupt))
        }
    }

    /// A RAF begins with the places and lengths of its three parts: the preview, the
    /// description of the sensor data and the sensor data.
    private static func checkRAF(_ file: OriginalFile) throws -> Outcome {
        guard let head = try file.read(84..<108) else { return .damaged(Finding(damage: .truncated)) }
        let numbers = stride(from: 0, to: 24, by: 4).map { TIFFWalk.number(head, $0, 4, bigEndian: true) }
        let end = stride(from: 0, to: 6, by: 2).map { numbers[$0] + numbers[$0 + 1] }.max() ?? 0
        return end > file.size
            ? .damaged(Finding(damage: .truncated, missingBytes: end - file.size)) : .intact
    }
}

/// An original opened for reading at any place.
private struct OriginalFile {
    let size: Int
    private let handle: FileHandle
    /// The directories of a RAW stand at its beginning, so most reads are answered from here.
    private let head: Data

    init(_ url: URL) throws {
        handle = try FileHandle(forReadingFrom: url)
        size = Int(try handle.seekToEnd())
        try handle.seek(toOffset: 0)
        head = try handle.read(upToCount: 128 << 10) ?? Data()
    }

    func close() { try? handle.close() }

    /// The bytes in this range, nil if it reaches beyond the end.
    func read(_ range: Range<Int>) throws -> Data? {
        guard range.lowerBound >= 0, range.upperBound <= size else { return nil }
        if range.upperBound <= head.count { return Data(head[range]) }
        try handle.seek(toOffset: UInt64(range.lowerBound))
        guard let data = try handle.read(upToCount: range.count), data.count == range.count else { return nil }
        return data
    }
}

/// Follows every directory of a TIFF-based file: CR2, ARW, NEF, DNG and TIFF itself.
///
/// Unlike `DNGInput`, which decides whether the primary image of a DNG can be decoded, this
/// looks at everything the file is said to hold and asks only whether it is there.
private struct TIFFWalk {
    let file: OriginalFile
    let bigEndian: Bool

    private enum Tag {
        static let compression = 259
        static let subdirectories = 330
        /// Where parts of the picture stand and how long they are: strips, tiles and the
        /// JPEG of a thumbnail.
        static let parts = [(273, 279), (324, 325), (513, 514)]
        static let all = Set([compression, subdirectories] + parts.flatMap { [$0.0, $0.1] })
    }

    /// Enough for any camera. A damaged file can point anywhere.
    private static let directoryLimit = 64

    static func byteOrder(_ head: Data) -> Bool? {
        if head.starts(with: [0x49, 0x49, 42, 0]) { return false }
        if head.starts(with: [0x4D, 0x4D, 0, 42]) { return true }
        return nil
    }

    static func number(_ data: Data, _ offset: Int, _ size: Int, bigEndian: Bool) -> Int {
        (0..<size).reduce(0) { value, index in
            value << 8 | Int(data[data.startIndex + offset + (bigEndian ? index : size - 1 - index)])
        }
    }

    private func number(_ data: Data, _ offset: Int, _ size: Int) -> Int {
        Self.number(data, offset, size, bigEndian: bigEndian)
    }

    func check(_ depth: OriginalCheck.Depth) throws -> OriginalCheck.Outcome {
        guard let head = try file.read(0..<min(file.size, 16)), head.count >= 8 else {
            return .damaged(.init(damage: .truncated))
        }
        // A CR2 says in its header which directory holds the RAW data.
        let isCR2 = head.count == 16 && head[8..<10] == Data("CR".utf8)
        let rawDirectory = isCR2 ? number(head, 12, 4) : nil
        var waiting = [number(head, 4, 4)]
        var seen = Set<Int>()
        /// Where the last thing the file points to ends.
        var end = 0
        var streams: [Range<Int>] = []

        while let offset = waiting.popLast() {
            guard offset >= 8, seen.count < Self.directoryLimit, seen.insert(offset).inserted else { continue }
            guard let count = try file.read(offset..<(offset + 2)).map({ number($0, 0, 2) }),
                let entries = try file.read((offset + 2)..<(offset + 2 + count * 12 + 4))
            else {
                end = max(end, offset + 2, file.size + 1)
                continue
            }
            var values: [Int: [Int]] = [:]
            for entry in stride(from: 0, to: count * 12, by: 12) {
                let tag = number(entries, entry, 2)
                guard Tag.all.contains(tag) else { continue }
                let width = [3: 2, 4: 4, 13: 4][number(entries, entry + 2, 2)]
                guard let width else { continue }
                let length = number(entries, entry + 4, 4) * width
                if length <= 4 {
                    values[tag] = numbers(entries[(entries.startIndex + entry + 8)...].prefix(length), width)
                } else {
                    let start = number(entries, entry + 8, 4)
                    end = max(end, start + length)
                    if let data = try file.read(start..<(start + length)) { values[tag] = numbers(data, width) }
                }
            }
            waiting += values[Tag.subdirectories] ?? []
            waiting.append(number(entries, count * 12, 4))

            let compression = values[Tag.compression]?.first
            for (offsets, lengths) in Tag.parts {
                guard let starts = values[offsets], let lengths = values[lengths], starts.count == lengths.count else {
                    continue
                }
                for (start, length) in zip(starts, lengths) where length > 0 {
                    end = max(end, start + length)
                    // 7 is JPEG. 6 is its older form, whose strips need not be complete
                    // streams, and a PowerShot even writes it for uncompressed pixels.
                    // Only the RAW data of a CR2 is certain to be one.
                    if offsets != 513, compression == 7 || compression == 6 && offset == rawDirectory {
                        streams.append(start..<(start + length))
                    }
                }
            }
        }
        if end > file.size {
            return .damaged(.init(damage: .truncated, missingBytes: end - file.size))
        }
        guard depth == .everything else { return .intact }
        for stream in streams {
            guard let data = try file.read(stream) else { return .damaged(.init(damage: .truncated)) }
            if !LosslessJPEG.isUndamaged(data) { return .damaged(.init(damage: .corrupt)) }
        }
        return .intact
    }

    private func numbers(_ data: Data, _ width: Int) -> [Int] {
        stride(from: 0, to: data.count - width + 1, by: width).map { number(data, $0, width) }
    }
}

extension LosslessJPEG {
    /// False if something else than the picture stands in `stream`, a complete JPEG.
    ///
    /// The samples are counted, not decoded: every code says how many bits it and its
    /// difference take, and the last one must end where the data does. A foreign block
    /// throws the count off whatever it holds, blocks of another photo included. Text or
    /// zeros mostly fail before that, at a marker where none can be or a code that does not
    /// exist.
    ///
    /// A stream of another JPEG process, such as an embedded preview, counts as undamaged.
    static func isUndamaged(_ stream: Data) -> Bool {
        stream.withUnsafeBytes { bytes in
            guard let header = Header(bytes) else { return false }
            guard header.isLossless else { return true }

            // The data without the zeros that follow a byte of ones, and room to read a
            // little beyond the end.
            let data = UnsafeMutableRawPointer.allocate(byteCount: bytes.count + 8, alignment: 8)
            defer { data.deallocate() }
            guard let base = bytes.baseAddress, let length = unstuff(base + header.end, bytes.count - header.end, to: data)
            else { return false }
            data.storeBytes(of: 0, toByteOffset: length, as: UInt64.self)
            guard let pixels = header.pixels else { return true }
            return hasSamples(pixels, components: header.tables, in: data, bitCount: length * 8)
        }
    }

    /// Copies the data up to the end marker and says how long it is. Nil if another marker
    /// stands in it, if there is no end marker or if something follows it.
    private static func unstuff(
        _ source: UnsafeRawPointer, _ count: Int, to target: UnsafeMutableRawPointer
    ) -> Int? {
        var (position, length) = (0, 0)
        while let found = memchr(source + position, 0xFF, count - position) {
            let next = UnsafeRawPointer(found) - source
            guard next + 1 < count else { return nil }
            let marker = source.load(fromByteOffset: next + 1, as: UInt8.self)
            let keeps = marker == 0xD9 ? 0 : 1
            (target + length).copyMemory(from: source + position, byteCount: next - position + keeps)
            length += next - position + keeps
            position = next + 2
            switch marker {
            case 0, 0xD0...0xD7: continue
            // A tile may be filled up to an even length.
            case 0xD9: return count - position < 4 ? length : nil
            default: return nil
            }
        }
        return nil
    }

    /// True if the data holds the codes of exactly this many pixels, except for the bits that
    /// fill its last byte.
    private static func hasSamples(
        _ pixels: Int, components: [[UInt8]], in data: UnsafeMutableRawPointer, bitCount: Int
    ) -> Bool {
        // Two samples at a time: what is read at once is enough for one of up to 31 bits and
        // the code of the next. An odd number of components takes two pixels for that.
        let count = pixels * components.count
        let order = components.count % 2 == 0 ? components : components + components
        let tables = order.flatMap { $0 }
        return tables.withUnsafeBufferPointer { tables in
            var position = 0
            var component = 0
            func next(_ word: UInt64, _ component: Int) -> UInt64 {
                UInt64(tables[component << 16 | Int(truncatingIfNeeded: word >> 48)])
            }
            for _ in 0..<(count / 2) {
                guard position < bitCount else { return false }
                let word = read(data, position)
                let first = next(word, component)
                let second = next(word &<< first, component + 1)
                guard first > 0, second > 0 else { return false }
                position += Int(first + second)
                component = component + 2 == order.count ? 0 : component + 2
            }
            if count % 2 == 1 {
                guard position < bitCount else { return false }
                let last = next(read(data, position), component)
                guard last > 0 else { return false }
                position += Int(last)
            }
            return (0..<8).contains(bitCount - position)
        }
    }

    /// The next 57 bits or more, beginning with the highest.
    @inline(__always)
    private static func read(_ data: UnsafeMutableRawPointer, _ position: Int) -> UInt64 {
        UInt64(bigEndian: data.loadUnaligned(fromByteOffset: position >> 3, as: UInt64.self)) &<< UInt64(position & 7)
    }

    /// What stands before the data. Nil if that is not a JPEG header.
    private struct Header {
        var isLossless = false
        /// Nil if the samples cannot be counted this simply: the reduced RAWs of a Canon
        /// store the components of a pixel in different numbers.
        var pixels: Int?
        /// For each component and the next 16 bits: how many of them its code and its
        /// difference take, up to 31. 0 stands for no code.
        var tables: [[UInt8]] = []
        /// Where the data begins.
        var end = 2

        init?(_ bytes: UnsafeRawBufferPointer) {
            guard bytes.count >= 4, bytes[0] == 0xFF, bytes[1] == 0xD8 else { return nil }
            var tableSegments: [[UInt8]] = []
            var hasRestarts = false
            while true {
                guard end + 4 <= bytes.count, bytes[end] == 0xFF else { return nil }
                let marker = bytes[end + 1]
                let length = Int(bytes[end + 2]) << 8 | Int(bytes[end + 3])
                guard length >= 2, end + 2 + length <= bytes.count else { return nil }
                let segment = Array(bytes[(end + 4)..<(end + 2 + length)])
                end += 2 + length
                switch marker {
                case 0xC3:
                    guard segment.count >= 6, segment.count >= 6 + Int(segment[5]) * 3 else { return nil }
                    isLossless = true
                    let isPlain = (0..<Int(segment[5])).allSatisfy { segment[7 + $0 * 3] == 0x11 }
                    let (rows, columns) = (Int(segment[1]) << 8 | Int(segment[2]), Int(segment[3]) << 8 | Int(segment[4]))
                    pixels = isPlain && rows > 0 ? rows * columns : nil
                // Read later: the tables of other processes hold other things.
                case 0xC4: tableSegments.append(segment)
                case 0xDD: hasRestarts = segment.contains { $0 != 0 }
                case 0xDA:
                    guard isLossless else { return }
                    var byNumber: [UInt8: [UInt8]] = [:]
                    for segment in tableSegments {
                        var start = 0
                        while start < segment.count {
                            guard let (table, count) = Self.table(segment[start...]) else { return nil }
                            byNumber[segment[start]] = table
                            start += count
                        }
                    }
                    guard let count = segment.first, segment.count >= 1 + Int(count) * 2 else { return nil }
                    for component in 0..<Int(count) {
                        guard let table = byNumber[segment[2 + component * 2] >> 4] else { return nil }
                        tables.append(table)
                    }
                    if hasRestarts || tables.isEmpty { pixels = nil }
                    return
                default: break
                }
            }
        }

        /// Builds the table of a code from its number, how many codes there are of each length
        /// up to 16 bits, and the sizes of the differences in the order of their codes.
        private static func table(_ segment: ArraySlice<UInt8>) -> (table: [UInt8], count: Int)? {
            let counts = segment.dropFirst().prefix(16)
            let total = counts.reduce(0) { $0 + Int($1) }
            guard counts.count == 16, segment.count >= 17 + total else { return nil }
            var sizes = segment.dropFirst(17).makeIterator()
            var table = [UInt8](repeating: 0, count: 1 << 16)
            var next = 0
            for (index, count) in counts.enumerated() {
                let length = index + 1
                for _ in 0..<count {
                    let span = 1 << (16 - length)
                    guard let size = sizes.next(), size <= 16, next + span <= table.count else { return nil }
                    // A difference of 16 bits is always the same one and has none of its own.
                    let bits = UInt8(length) + (size == 16 ? 0 : size)
                    for code in next..<(next + span) { table[code] = bits }
                    next += span
                }
            }
            return (table, 17 + total)
        }
    }
}
