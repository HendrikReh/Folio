import Foundation

/// Lossless JPEG as a DNG uses it for 16-bit data (ITU-T T.81, the lossless process
/// with Huffman coding): every sample is predicted from its left neighbour, and only
/// the difference is stored, the common small ones in few bits. One call encodes one
/// tile and returns a complete JPEG stream.
enum LosslessJPEG {
    /// Encodes `height` rows of `width` pixels with `components` interleaved 16-bit
    /// samples each.
    static func encode(_ samples: UnsafeBufferPointer<UInt16>, width: Int, height: Int, components: Int) -> Data {
        precondition(width > 0 && width < 65536 && height > 0 && height < 65536 && (1...4).contains(components))
        let rowLength = width * components
        let count = rowLength * height
        precondition(samples.count >= count)
        let source = samples.baseAddress!
        let differences = UnsafeMutablePointer<UInt16>.allocate(capacity: count)
        defer { differences.deallocate() }

        // First pass: the differences, modulo 65536 as the standard says, and how
        // often each size of difference occurs.
        var frequencies = [Int](repeating: 0, count: 17)
        frequencies.withUnsafeMutableBufferPointer { frequency in
            for y in 0..<height {
                let row = source + y * rowLength
                let out = differences + y * rowLength
                // The first pixel of a row is predicted from the one above it, the
                // very first from the middle of the range.
                for c in 0..<components {
                    let prediction: UInt16 = y == 0 ? 0x8000 : (row - rowLength)[c]
                    let difference = row[c] &- prediction
                    out[c] = difference
                    frequency[category(difference)] += 1
                }
                var index = components
                while index < rowLength {
                    let difference = row[index] &- row[index - components]
                    out[index] = difference
                    frequency[category(difference)] += 1
                    index += 1
                }
            }
        }
        let table = HuffmanTable(frequencies: frequencies)

        // Second pass: the code of the size, then the bits of the difference itself.
        // No sample takes more than 31 bits, and a byte of ones is followed by a zero.
        let capacity = count * 8 + 16
        let output = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
        defer { output.deallocate() }
        var length = 0
        var accumulator: UInt64 = 0
        var pending = 0
        table.codes.withUnsafeBufferPointer { codes in
            table.lengths.withUnsafeBufferPointer { lengths in
                for index in 0..<count {
                    let difference = differences[index]
                    let size = category(difference)
                    var bits = UInt64(codes[size])
                    var bitCount = Int(lengths[size])
                    if size > 0, size < 16 {
                        let signed = Int32(Int16(bitPattern: difference))
                        let value = UInt32(truncatingIfNeeded: signed >= 0 ? signed : signed - 1) & ((1 << UInt32(size)) - 1)
                        bits = bits << UInt64(size) | UInt64(value)
                        bitCount += size
                    }
                    accumulator = accumulator << UInt64(bitCount) | bits
                    pending += bitCount
                    while pending >= 8 {
                        let byte = UInt8(truncatingIfNeeded: accumulator >> UInt64(pending - 8))
                        output[length] = byte
                        length += 1
                        if byte == 0xFF {
                            output[length] = 0
                            length += 1
                        }
                        pending -= 8
                    }
                }
            }
        }
        if pending > 0 {
            // The last byte is filled up with ones.
            let byte = UInt8(truncatingIfNeeded: accumulator << UInt64(8 - pending)) | UInt8((1 << (8 - pending)) - 1)
            output[length] = byte
            length += 1
            if byte == 0xFF {
                output[length] = 0
                length += 1
            }
        }

        var stream = Data(capacity: length + 64)
        func marker(_ code: UInt8, _ body: [UInt8]) {
            stream.append(contentsOf: [0xFF, code, UInt8((body.count + 2) >> 8), UInt8((body.count + 2) & 0xFF)])
            stream.append(contentsOf: body)
        }
        stream.append(contentsOf: [0xFF, 0xD8])
        // One table for all components.
        marker(0xC4, [0x00] + table.counts + table.symbols)
        // SOF3: 16 bits, rows, columns, the components without subsampling.
        var frame: [UInt8] = [
            16, UInt8(height >> 8), UInt8(height & 0xFF), UInt8(width >> 8), UInt8(width & 0xFF), UInt8(components),
        ]
        for component in 0..<components {
            frame += [UInt8(component), 0x11, 0]
        }
        marker(0xC3, frame)
        // The scan: all components, table 0, predictor 1 (the sample to the left).
        var scan: [UInt8] = [UInt8(components)]
        for component in 0..<components {
            scan += [UInt8(component), 0x00]
        }
        scan += [1, 0, 0]
        marker(0xDA, scan)
        stream.append(UnsafeBufferPointer(start: output, count: length))
        stream.append(contentsOf: [0xFF, 0xD9])
        return stream
    }

    /// How many bits the difference takes: 0 for none, 16 for the one value that is
    /// half the range away and needs no bits of its own.
    @inline(__always)
    static func category(_ difference: UInt16) -> Int {
        if difference == 0x8000 { return 16 }
        return 16 - Int16(bitPattern: difference).magnitude.leadingZeroBitCount
    }

    /// A Huffman code for the 17 sizes a difference can have, built from how often
    /// each occurs: the way Annex K of the standard describes it, so no code is
    /// longer than 16 bits and none consists of ones only.
    struct HuffmanTable {
        /// How many codes there are of each length, 1 to 16 bits.
        var counts = [UInt8](repeating: 0, count: 16)
        /// The sizes in the order of their codes.
        var symbols: [UInt8] = []
        var codes = [UInt32](repeating: 0, count: 17)
        var lengths = [UInt8](repeating: 0, count: 17)

        init(frequencies: [Int]) {
            precondition(frequencies.count == 17)
            // A last symbol that never occurs takes the code of ones.
            var frequency = frequencies + [1]
            var codeSize = [Int](repeating: 0, count: 18)
            var others = [Int](repeating: -1, count: 18)
            while true {
                var first = -1
                var least = Int.max
                for index in 0..<18 where frequency[index] > 0 && frequency[index] <= least {
                    least = frequency[index]
                    first = index
                }
                var second = -1
                least = Int.max
                for index in 0..<18 where frequency[index] > 0 && frequency[index] <= least && index != first {
                    least = frequency[index]
                    second = index
                }
                guard second >= 0 else { break }
                frequency[first] += frequency[second]
                frequency[second] = 0
                codeSize[first] += 1
                while others[first] >= 0 {
                    first = others[first]
                    codeSize[first] += 1
                }
                others[first] = second
                codeSize[second] += 1
                while others[second] >= 0 {
                    second = others[second]
                    codeSize[second] += 1
                }
            }
            var bits = [Int](repeating: 0, count: 33)
            for index in 0..<18 where codeSize[index] > 0 {
                bits[codeSize[index]] += 1
            }
            // Codes longer than 16 bits are shortened at the cost of shorter ones.
            var size = 32
            while size > 16 {
                while bits[size] > 0 {
                    var shorter = size - 2
                    while bits[shorter] == 0 { shorter -= 1 }
                    bits[size] -= 2
                    bits[size - 1] += 1
                    bits[shorter + 1] += 2
                    bits[shorter] -= 1
                }
                size -= 1
            }
            // The symbol that never occurs gives its code back: the longest one.
            size = 16
            while bits[size] == 0 { size -= 1 }
            bits[size] -= 1

            for length in 1...16 {
                counts[length - 1] = UInt8(bits[length])
            }
            for length in 1...32 {
                for symbol in 0..<17 where codeSize[symbol] == length {
                    symbols.append(UInt8(symbol))
                }
            }
            var code: UInt32 = 0
            var next = 0
            for length in 1...16 {
                for _ in 0..<bits[length] {
                    codes[Int(symbols[next])] = code
                    lengths[Int(symbols[next])] = UInt8(length)
                    code += 1
                    next += 1
                }
                code <<= 1
            }
        }
    }
}
