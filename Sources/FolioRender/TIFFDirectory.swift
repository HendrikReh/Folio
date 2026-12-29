import Foundation

/// One field of a TIFF directory: a tag, the type of its values and the values
/// themselves, always kept little-endian whatever the file they came from used.
struct TIFFField: Equatable, Sendable {
    var tag: UInt16
    var type: UInt16
    var count: Int
    var bytes: Data

    /// The size of one value of a TIFF type and of the unit that changes with the
    /// byte order (a rational is two numbers of four bytes). Nil for an unknown type.
    static func sizes(ofType type: UInt16) -> (value: Int, unit: Int)? {
        switch type {
        case 1, 2, 6, 7: (1, 1)  // byte, ASCII, signed byte, undefined
        case 3, 8: (2, 2)  // short
        case 4, 9, 11, 13: (4, 4)  // long, float, directory offset
        case 5, 10: (8, 4)  // rational
        case 12: (8, 8)  // double
        default: nil
        }
    }

    static func bytes(_ tag: UInt16, _ values: [UInt8]) -> TIFFField {
        TIFFField(tag: tag, type: 1, count: values.count, bytes: Data(values))
    }

    static func ascii(_ tag: UInt16, _ text: String) -> TIFFField {
        let bytes = Data(text.utf8) + Data([0])
        return TIFFField(tag: tag, type: 2, count: bytes.count, bytes: bytes)
    }

    static func short(_ tag: UInt16, _ values: [Int]) -> TIFFField {
        TIFFField(tag: tag, type: 3, count: values.count, bytes: pack(values.map { UInt16(clamping: $0) }))
    }

    static func long(_ tag: UInt16, _ values: [Int]) -> TIFFField {
        TIFFField(tag: tag, type: 4, count: values.count, bytes: pack(values.map { UInt32(clamping: $0) }))
    }

    static func rational(_ tag: UInt16, _ values: [Double]) -> TIFFField {
        let parts = values.flatMap { [UInt32(clamping: Int(($0 * 1_000_000).rounded())), 1_000_000] }
        return TIFFField(tag: tag, type: 5, count: values.count, bytes: pack(parts))
    }

    static func signedRational(_ tag: UInt16, _ values: [Double]) -> TIFFField {
        let parts = values.flatMap { [Int32(clamping: Int(($0 * 1_000_000).rounded())), 1_000_000] }
        return TIFFField(tag: tag, type: 10, count: values.count, bytes: pack(parts))
    }

    static func float(_ tag: UInt16, _ values: [Float]) -> TIFFField {
        TIFFField(tag: tag, type: 11, count: values.count, bytes: pack(values.map(\.bitPattern)))
    }

    private static func pack<T: FixedWidthInteger>(_ values: [T]) -> Data {
        var data = Data(capacity: values.count * MemoryLayout<T>.size)
        for value in values {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        return data
    }

    /// The text of an ASCII field, without the closing zero.
    var text: String? {
        guard type == 2 else { return nil }
        return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
    }

    /// The values of a short, long or IFD offset field.
    var integers: [Int] {
        switch type {
        case 3: stride(from: 0, to: bytes.count - 1, by: 2).map { Int(TIFFField.read(UInt16.self, bytes, $0)) }
        case 4, 13: stride(from: 0, to: bytes.count - 3, by: 4).map { Int(TIFFField.read(UInt32.self, bytes, $0)) }
        default: []
        }
    }

    /// The values of a rational or signed rational field. One without a value is left out.
    var rationals: [Double] {
        guard type == 5 || type == 10 else { return [] }
        return stride(from: 0, to: bytes.count - 7, by: 8).compactMap { offset in
            let parts = [0, 4].map { TIFFField.read(UInt32.self, bytes, offset + $0) }
            let numbers = parts.map { type == 10 ? Double(Int32(bitPattern: $0)) : Double($0) }
            return numbers[1] == 0 ? nil : numbers[0] / numbers[1]
        }
    }

    fileprivate static func read<T: FixedWidthInteger>(_: T.Type, _ data: Data, _ offset: Int, bigEndian: Bool = false) -> T {
        var value: T = 0
        for index in 0..<MemoryLayout<T>.size {
            let byte = T(data[data.startIndex + offset + index])
            value |= bigEndian ? byte << (8 * (MemoryLayout<T>.size - 1 - index)) : byte << (8 * index)
        }
        return value
    }
}

/// A TIFF directory under construction: fields by tag, written in tag order with the
/// values that do not fit into an entry right behind the entries.
struct TIFFDirectory: Equatable, Sendable {
    private(set) var fields: [UInt16: TIFFField] = [:]

    init(_ fields: [TIFFField] = []) {
        for field in fields { set(field) }
    }

    mutating func set(_ field: TIFFField) {
        fields[field.tag] = field
    }

    mutating func remove(_ tag: UInt16) {
        fields[tag] = nil
    }

    subscript(tag: UInt16) -> TIFFField? { fields[tag] }

    var isEmpty: Bool { fields.isEmpty }

    /// What `data(at:)` returns has this many bytes, whatever the values are: the size
    /// depends on the types and counts only. Always even.
    var byteCount: Int {
        2 + fields.count * 12 + 4 + fields.values.reduce(0) { $0 + TIFFDirectory.external($1.bytes.count) }
    }

    private static func external(_ count: Int) -> Int {
        count > 4 ? count + count % 2 : 0
    }

    /// The directory as it stands at `offset` in a little-endian file. Values begin on
    /// even offsets, as TIFF asks, so `offset` must be even.
    func data(at offset: Int) -> Data {
        let sorted = fields.values.sorted { $0.tag < $1.tag }
        var entries = Data(capacity: byteCount)
        var values = Data()
        let valuesStart = offset + 2 + sorted.count * 12 + 4
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { entries.append(contentsOf: $0) }
        }
        append(UInt16(sorted.count))
        for field in sorted {
            append(field.tag)
            append(field.type)
            append(UInt32(field.count))
            if field.bytes.count <= 4 {
                entries.append(field.bytes)
                entries.append(Data(count: 4 - field.bytes.count))
            } else {
                append(UInt32(valuesStart + values.count))
                values.append(field.bytes)
                if field.bytes.count % 2 == 1 { values.append(0) }
            }
        }
        append(UInt32(0))
        return entries + values
    }
}

/// Reads the directories of a mapped DNG or the in-memory TIFF ImageIO
/// writes to serialise metadata for `LinearDNG`.
struct TIFFReader {
    let data: Data
    let bigEndian: Bool
    let firstDirectoryOffset: Int

    init?(_ data: Data) {
        guard data.count >= 8 else { return nil }
        let order = (data[data.startIndex], data[data.startIndex + 1])
        if order == (0x49, 0x49) {
            bigEndian = false
        } else if order == (0x4D, 0x4D) {
            bigEndian = true
        } else {
            return nil
        }
        self.data = data
        guard TIFFField.read(UInt16.self, data, 2, bigEndian: bigEndian) == 42 else { return nil }
        firstDirectoryOffset = Int(TIFFField.read(UInt32.self, data, 4, bigEndian: bigEndian))
    }

    /// Where in the file the values of one field stand. Nil if the directory has no such
    /// field or it points outside the file.
    func valueRange(of tag: UInt16, inDirectoryAt offset: Int) -> Range<Int>? {
        guard offset >= 8, offset + 2 <= data.count else { return nil }
        let count = Int(TIFFField.read(UInt16.self, data, offset, bigEndian: bigEndian))
        guard offset + 2 + count * 12 <= data.count else { return nil }
        for entry in stride(from: offset + 2, to: offset + 2 + count * 12, by: 12)
        where TIFFField.read(UInt16.self, data, entry, bigEndian: bigEndian) == tag {
            let type = TIFFField.read(UInt16.self, data, entry + 2, bigEndian: bigEndian)
            let valueCount = Int(TIFFField.read(UInt32.self, data, entry + 4, bigEndian: bigEndian))
            guard let sizes = TIFFField.sizes(ofType: type), valueCount <= data.count else { return nil }
            let length = valueCount * sizes.value
            let start = length <= 4 ? entry + 8 : Int(TIFFField.read(UInt32.self, data, entry + 8, bigEndian: bigEndian))
            return start + length <= data.count ? start..<(start + length) : nil
        }
        return nil
    }

    /// Read only the selected fields, failing if any is malformed or the copy
    /// budget is exceeded. General metadata reads skip unrecognised or broken fields.
    func directory(at offset: Int, selecting tags: Set<UInt16>? = nil, byteLimit: Int = .max) -> TIFFDirectory? {
        guard offset >= 8, offset + 2 <= data.count else { return nil }
        let count = Int(TIFFField.read(UInt16.self, data, offset, bigEndian: bigEndian))
        guard offset + 2 + count * 12 + 4 <= data.count else { return nil }
        var remaining = byteLimit
        var directory = TIFFDirectory()
        for index in 0..<count {
            let entry = offset + 2 + index * 12
            let tag = TIFFField.read(UInt16.self, data, entry, bigEndian: bigEndian)
            if let tags, !tags.contains(tag) { continue }
            let type = TIFFField.read(UInt16.self, data, entry + 2, bigEndian: bigEndian)
            let valueCount = Int(TIFFField.read(UInt32.self, data, entry + 4, bigEndian: bigEndian))
            guard let sizes = TIFFField.sizes(ofType: type), valueCount <= data.count else {
                if tags != nil { return nil }
                continue
            }
            let length = valueCount * sizes.value
            let start = length <= 4 ? entry + 8 : Int(TIFFField.read(UInt32.self, data, entry + 8, bigEndian: bigEndian))
            guard start + length <= data.count else {
                if tags != nil { return nil }
                continue
            }
            guard length <= remaining else { return nil }
            remaining -= length
            var bytes = Data(data[(data.startIndex + start)..<(data.startIndex + start + length)])
            if bigEndian, sizes.unit > 1 {
                for unit in stride(from: 0, to: length, by: sizes.unit) {
                    bytes[unit..<(unit + sizes.unit)].reverse()
                }
            }
            directory.set(TIFFField(tag: tag, type: type, count: valueCount, bytes: bytes))
        }
        return directory
    }
}
