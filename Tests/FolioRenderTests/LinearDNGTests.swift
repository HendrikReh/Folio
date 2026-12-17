import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FolioCore
@testable import FolioRender

/// Reads a lossless JPEG stream back, to check the encoder against the standard and
/// not against itself: the tables are taken from the stream, and so is the predictor.
private struct LosslessJPEGDecoder {
    var width = 0
    var height = 0
    var components = 0
    var samples: [UInt16] = []

    private var codes: [[(code: UInt32, length: Int, symbol: Int)]] = Array(repeating: [], count: 4)
    private var tableOfComponent: [Int] = []
    private var predictor = 0

    init?(_ data: Data) {
        let bytes = [UInt8](data)
        guard bytes.count > 4, bytes[0] == 0xFF, bytes[1] == 0xD8 else { return nil }
        var position = 2
        while position + 4 <= bytes.count {
            guard bytes[position] == 0xFF else { return nil }
            let marker = bytes[position + 1]
            let length = Int(bytes[position + 2]) << 8 | Int(bytes[position + 3])
            let body = Array(bytes[(position + 4)..<(position + 2 + length)])
            position += 2 + length
            switch marker {
            case 0xC4:
                var symbols = Array(body[17...])
                var code: UInt32 = 0
                var table: [(UInt32, Int, Int)] = []
                for bits in 1...16 {
                    for _ in 0..<Int(body[bits]) {
                        table.append((code, bits, Int(symbols.removeFirst())))
                        code += 1
                    }
                    code <<= 1
                }
                codes[Int(body[0] & 0x0F)] = table.map { (code: $0.0, length: $0.1, symbol: $0.2) }
            case 0xC3:
                guard body[0] == 16 else { return nil }
                height = Int(body[1]) << 8 | Int(body[2])
                width = Int(body[3]) << 8 | Int(body[4])
                components = Int(body[5])
            case 0xDA:
                let count = Int(body[0])
                tableOfComponent = (0..<count).map { Int(body[2 + $0 * 2] >> 4) }
                predictor = Int(body[1 + count * 2])
                guard predictor == 1, count == components else { return nil }
                guard decode(Array(bytes[position...])) else { return nil }
                return
            default:
                break
            }
        }
        return nil
    }

    private mutating func decode(_ scan: [UInt8]) -> Bool {
        var position = 0
        var accumulator: UInt64 = 0
        var available = 0
        func fill(_ position: inout Int, _ accumulator: inout UInt64, _ available: inout Int) {
            while available <= 48, position < scan.count {
                let byte = scan[position]
                if byte == 0xFF {
                    // A zero after a byte of ones is stuffing; anything else ends the scan.
                    guard position + 1 < scan.count, scan[position + 1] == 0 else { return }
                    position += 1
                }
                position += 1
                accumulator = accumulator << 8 | UInt64(byte)
                available += 8
            }
        }
        samples = [UInt16](repeating: 0, count: width * height * components)
        let rowLength = width * components
        for index in 0..<samples.count {
            fill(&position, &accumulator, &available)
            let table = codes[tableOfComponent[index % components]]
            var size = -1
            for entry in table where entry.length <= available {
                if UInt32(truncatingIfNeeded: accumulator >> UInt64(available - entry.length)) & ((1 << UInt32(entry.length)) - 1)
                    == entry.code
                {
                    size = entry.symbol
                    available -= entry.length
                    break
                }
            }
            guard size >= 0 else { return false }
            var difference: Int32 = 0
            if size == 16 {
                difference = 32768
            } else if size > 0 {
                guard available >= size else { return false }
                let bits = Int32(truncatingIfNeeded: accumulator >> UInt64(available - size)) & ((1 << Int32(size)) - 1)
                available -= size
                difference = bits < (1 << Int32(size - 1)) ? bits - (1 << Int32(size)) + 1 : bits
            }
            let column = index % rowLength
            let prediction: Int32
            if column >= components {
                prediction = Int32(samples[index - components])
            } else if index >= rowLength {
                prediction = Int32(samples[index - rowLength])
            } else {
                prediction = 32768
            }
            samples[index] = UInt16(truncatingIfNeeded: prediction + difference)
        }
        return true
    }
}

@Suite struct LosslessJPEGTests {
    private func roundTrip(_ samples: [UInt16], width: Int, height: Int, components: Int) throws -> Data {
        let stream = samples.withUnsafeBufferPointer {
            LosslessJPEG.encode($0, width: width, height: height, components: components)
        }
        let decoded = try #require(LosslessJPEGDecoder(stream))
        #expect(decoded.width == width && decoded.height == height && decoded.components == components)
        #expect(decoded.samples == samples)
        #expect(stream.suffix(2) == Data([0xFF, 0xD9]))
        return stream
    }

    @Test func everySampleComesBackBitForBit() throws {
        var generator = SystemRandomNumberGenerator()
        let noise = (0..<(64 * 48 * 3)).map { _ in UInt16.random(in: 0...UInt16.max, using: &generator) }
        _ = try roundTrip(noise, width: 64, height: 48, components: 3)

        // A photo is smooth with a little noise on top: that is what compresses.
        let smooth = (0..<(256 * 256 * 3)).map { index -> UInt16 in
            let x = index / 3 % 256
            let y = index / 3 / 256
            return UInt16(clamping: 8000 + x * 90 + y * 60 + index % 3 * 2000 + Int.random(in: -10...10, using: &generator))
        }
        let stream = try roundTrip(smooth, width: 256, height: 256, components: 3)
        #expect(stream.count < smooth.count * 2 * 6 / 10)
    }

    @Test func theEndsOfTheRangeAndTheSmallestPicturesWork() throws {
        // From black to white and back is a difference of half the range and more,
        // the cases that need all 16 bits or none.
        let jumps: [UInt16] = [0, 65535, 0, 32768, 0, 32767, 65535, 32767, 1, 65534, 32768, 32768]
        _ = try roundTrip(jumps, width: 4, height: 1, components: 3)
        _ = try roundTrip(jumps, width: 1, height: 4, components: 3)
        _ = try roundTrip(jumps, width: 12, height: 1, components: 1)
        _ = try roundTrip([32768], width: 1, height: 1, components: 1)
        _ = try roundTrip([12345, 0, 65535], width: 1, height: 1, components: 3)
        // One colour all over: only one size of difference occurs.
        _ = try roundTrip([UInt16](repeating: 32768, count: 16 * 16 * 3), width: 16, height: 16, components: 3)
        _ = try roundTrip([UInt16](repeating: 500, count: 7 * 5 * 3), width: 7, height: 5, components: 3)
    }

    @Test func noCodeIsLongerThan16BitsOrMadeOfOnesOnly() {
        // Frequencies that fall like Fibonacci numbers make the deepest tree there is.
        var skewed = [Int](repeating: 0, count: 17)
        var (a, b) = (1, 1)
        for index in 0..<17 {
            skewed[index] = a
            (a, b) = (b, a + b)
        }
        for frequencies in [skewed, [Int](repeating: 1000, count: 17), [5] + [Int](repeating: 0, count: 16), skewed.reversed()] {
            let table = LosslessJPEG.HuffmanTable(frequencies: frequencies)
            let used = frequencies.indices.filter { frequencies[$0] > 0 }
            #expect(Set(table.symbols.map(Int.init)) == Set(used))
            #expect(table.counts.reduce(0) { $0 + Int($1) } == used.count)
            for symbol in used {
                let length = Int(table.lengths[symbol])
                #expect((1...16).contains(length))
                #expect(table.codes[symbol] != (1 << UInt32(length)) - 1)
                // No code begins another one.
                for other in used where other != symbol && Int(table.lengths[other]) >= length {
                    #expect(table.codes[other] >> UInt32(Int(table.lengths[other]) - length) != table.codes[symbol])
                }
            }
        }
    }
}

@Suite struct TIFFDirectoryTests {
    @Test func aDirectoryIsWrittenInTagOrderWithLongValuesBehindIt() throws {
        var directory = TIFFDirectory()
        directory.set(.ascii(272, "Canon EOS-1D X Mark II"))
        directory.set(.short(274, [1]))
        directory.set(.long(256, [6000]))
        directory.set(.signedRational(50730, [-0.25]))
        let offset = 8
        var file = Data([0x49, 0x49, 42, 0, 8, 0, 0, 0])
        file.append(directory.data(at: offset))
        #expect(file.count == 8 + directory.byteCount)
        #expect(directory.byteCount % 2 == 0)

        let reader = try #require(TIFFReader(file))
        #expect(!reader.bigEndian)
        let read = try #require(reader.directory(at: reader.firstDirectoryOffset))
        #expect(read == directory)
        #expect(read[256]?.integers == [6000])
        // The tags stand in rising order, as TIFF asks.
        let tags = (0..<4).map { Int(file[10 + $0 * 12]) | Int(file[11 + $0 * 12]) << 8 }
        #expect(tags == [256, 272, 274, 50730])
    }

    @Test func aBigEndianFileIsReadIntoTheSameFields() throws {
        // What ImageIO writes: "MM", and every number the other way round.
        var file = Data([0x4D, 0x4D, 0, 42, 0, 0, 0, 8])
        file.append(contentsOf: [0, 3])
        file.append(contentsOf: [0x01, 0x00, 0, 4, 0, 0, 0, 1, 0, 0, 0x17, 0x70])  // 256 long 6000
        file.append(contentsOf: [0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, 6, 0, 0])  // 274 short 6
        file.append(contentsOf: [0x82, 0x9A, 0, 5, 0, 0, 0, 1, 0, 0, 0, 50])  // 33434 rational at 50
        file.append(contentsOf: [0, 0, 0, 0])
        file.append(contentsOf: [0, 0, 0, 1, 0, 0, 0, 160])  // 1/160
        #expect(file.count == 58)

        let reader = try #require(TIFFReader(file))
        #expect(reader.bigEndian)
        let directory = try #require(reader.directory(at: reader.firstDirectoryOffset))
        #expect(directory[256] == .long(256, [6000]))
        #expect(directory[274] == .short(274, [6]))
        #expect(directory[33434]?.bytes == Data([1, 0, 0, 0, 160, 0, 0, 0]))
    }

    @Test func whatIsNotATiffIsRefused() {
        #expect(TIFFReader(Data([0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0])) == nil)
        #expect(TIFFReader(Data()) == nil)
    }
}

@Suite struct ColorimetryTests {
    @Test func whiteStaysWhiteThroughTheMatrices() {
        // Equal parts of the three primaries are the white of the colour space, D65 …
        let white = Colorimetry.apply(Colorimetry.rec2020ToXYZ, [1, 1, 1])
        #expect(abs(white[0] - 0.9505) < 0.001 && abs(white[1] - 1) < 0.0001 && abs(white[2] - 1.0891) < 0.001)
        // … and the forward matrix of a DNG has to turn them into D50.
        let adapted = Colorimetry.apply(Colorimetry.rec2020ToXYZD50, [1, 1, 1])
        #expect(abs(adapted[0] - 0.9643) < 0.001 && abs(adapted[1] - 1) < 0.0001 && abs(adapted[2] - 0.8251) < 0.001)
        // The published matrix of Rec. 2020.
        #expect(abs(Colorimetry.rec2020ToXYZ[0][0] - 0.6370) < 0.0005)
        #expect(abs(Colorimetry.rec2020ToXYZ[1][1] - 0.6780) < 0.0005)
        let identity = Colorimetry.multiply(Colorimetry.xyzToRec2020, Colorimetry.rec2020ToXYZ)
        for row in 0..<3 {
            for column in 0..<3 {
                #expect(abs(identity[row][column] - (row == column ? 1 : 0)) < 1e-9)
            }
        }
    }
}

/// Writing a DNG and reading it back with the system's RAW decoder, as the develop
/// pipeline does for every RAW.
@Suite struct LinearDNGTests {
    let picture: TestPicture
    let url: URL

    init() throws {
        picture = try TestPicture()
        url = picture.directory.appending(path: "bild.dng")
    }

    /// The test picture developed in the colour space and depth a DNG is written from.
    private func rendered(_ picture: TestPicture) async throws -> CGImage {
        let url = picture.url
        return try #require(
            await PictureWork.run {
                RenderSource(url: url).flatMap {
                    RenderEngine.shared.develop($0, settings: DevelopSettings(), colorSpace: LinearDNG.colorSpace, deep: true)
                }
            }
        ).image
    }

    private func develop(_ url: URL, _ change: (inout DevelopSettings) -> Void = { _ in }) async throws -> Pixels {
        var changed = DevelopSettings()
        change(&changed)
        let settings = changed
        let rendered = try #require(
            await PictureWork.run {
                RenderSource(url: url).flatMap { RenderEngine.shared.develop($0, settings: settings) }
            })
        return Pixels(rendered)
    }

    private func properties(of url: URL) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    @Test func theFileIsADngAndShowsThePictureThatWentIn() async throws {
        defer { picture.remove() }
        try LinearDNG.write(try await rendered(picture), to: url)

        let file = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        #expect(CGImageSourceGetType(file) as String? == "com.adobe.raw-image")
        let properties = try properties(of: url)
        #expect(properties[kCGImagePropertyPixelWidth] as? Int == 600)
        #expect(properties[kCGImagePropertyPixelHeight] as? Int == 400)
        let tiff = try #require(properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any])
        #expect(tiff[kCGImagePropertyTIFFPhotometricInterpretation] as? Int == 34892)
        let dng = try #require(properties[kCGImagePropertyDNGDictionary] as? [CFString: Any])
        #expect(dng[kCGImagePropertyDNGUniqueCameraModel] as? String == LinearDNG.cameraModel)
        #expect((dng[kCGImagePropertyDNGVersion] as? [Int])?.prefix(2) == [1, 4])

        #expect(dng[kCGImagePropertyDNGColorimetricReference] as? Int == 1)
        // Stored half a stop below white, and brightened by as much when read.
        #expect((dng[kCGImagePropertyDNGBaselineExposure] as? NSNumber)?.doubleValue == LinearDNG.headroom)

        let source = try #require(RenderSource(url: url))
        #expect(source.isRaw && source.isLinearRaw && source.isRendered)
        #expect(RenderSource.holdsRenderedPicture(url))
        #expect(!RenderSource.holdsRenderedPicture(picture.url))
        #expect(source.size == CGSize(width: 600, height: 400))
        // The decoder adds no contrast and no colour of its own.
        let pixels = try await develop(url)
        #expect(pixels.width == 600 && pixels.height == 400)
        #expect(isClose(pixels.grey, TestPicture.grey, within: 3))
        #expect(isClose(pixels.red, TestPicture.red, within: 3))
        #expect(isClose(pixels.blue, TestPicture.blue, within: 3))
        #expect(isClose(pixels.dark, (30, 30, 30), within: 3))
        #expect(isClose(pixels.bright, (225, 225, 225), within: 3))
    }

    @Test(arguments: [(13, 16), (22, 16), (32, 32), (95, 64), (128, 128),
                      (213, 128), (255, 128), (256, 256), (257, 256)])
    func narrowDNGsKeepRowsAligned(width: Int, tileWidth: Int) async throws {
        defer { picture.remove() }
        let chart = try TestPicture(width: width, height: 320)
        defer { chart.remove() }
        try LinearDNG.write(try await rendered(chart), to: url)
        let data = try Data(contentsOf: url)
        let reader = try #require(TIFFReader(data))
        let main = try #require(reader.directory(at: reader.firstDirectoryOffset))
        let rawOffset = try #require(main[330]?.integers.first)
        let raw = try #require(reader.directory(at: rawOffset))
        #expect(raw[256]?.integers == [width])
        #expect(raw[50720]?.integers == [width, 320])
        // LibRaw wraps rows early when the sole tile is wider than the image.
        // Below 16 px even the smallest allowed TIFF tile must overhang.
        try #require(raw[322]?.integers == [tileWidth])
        #expect(raw[323]?.integers == [256])
        let offsets = try #require(raw[324]?.integers)
        let counts = try #require(raw[325]?.integers)
        #expect(offsets.count == (width <= tileWidth ? 2 : 4))
        #expect(offsets.count == counts.count)
        for (start, count) in zip(offsets, counts) {
            try #require(start.isMultiple(of: 2) && start + count <= data.count)
            let tile = try #require(LosslessJPEGDecoder(data[start..<(start + count)]))
            #expect(tile.width == tileWidth && tile.height == 256 && tile.components == 3)
        }
        let pixels = try await develop(url)
        #expect(pixels.width == width && pixels.height == 320)
        #expect(isClose(pixels.at(0.99, 0.02), TestPicture.red, within: 3))
        #expect(isClose(pixels.at(0.99, 0.99), TestPicture.blue, within: 3))
        #expect(isClose(pixels.grey, TestPicture.grey, within: 3))
    }

    @Test(arguments: [
        (1, 1), (1, 32), (32, 1), (15, 32), (15, 257), (16, 32),
        (21, 21), (21, 32), (32, 21), (22, 32), (32, 22), (22, 22),
    ])
    func tinyDNGsKeepTheRequestedRasterAndPixels(width: Int, height: Int) async throws {
        defer { picture.remove() }
        let url = self.url
        let reference = try await PictureWork.run {
            // Alternating blue makes a one-pixel shift visible even on a long, narrow strip.
            let context = try #require(CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: RenderEngine.sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            let bytes = try #require(context.data).assumingMemoryBound(to: UInt8.self)
            for y in 0..<height {
                for x in 0..<width {
                    let i = (y * width + x) * 4
                    bytes[i] = UInt8(64 + x * 128 / width)
                    bytes[i + 1] = UInt8(64 + y * 128 / height)
                    bytes[i + 2] = (x + y).isMultiple(of: 2) ? 96 : 160
                }
            }
            let image = try #require(context.makeImage())
            try LinearDNG.write(image, to: url)
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            #expect(CGImageSourceGetType(source) as String? == "com.adobe.raw-image")
            let primary = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(primary.width == width && primary.height == height && primary.bitsPerComponent == 16)
            return Pixels(RenderedImage(image))
        }

        // A larger backing raster with the right DefaultCropSize would pass a Folio-only read.
        let data = try Data(contentsOf: url)
        #expect(data.count >= 102_400)
        let reader = try #require(TIFFReader(data))
        let main = try #require(reader.directory(at: reader.firstDirectoryOffset))
        let offset = try #require(main[330]?.integers.first)
        let raw = try #require(reader.directory(at: offset))
        #expect(raw[256]?.integers == [width])
        #expect(raw[257]?.integers == [height])
        #expect(raw[50719]?.integers == [0, 0])
        #expect(raw[50720]?.integers == [width, height])
        #expect(raw[258]?.integers == [16, 16, 16])
        #expect(raw[259]?.integers == [7])
        #expect(raw[262]?.integers == [34892])

        let pixels = try await develop(url)
        try #require(pixels.width == width && pixels.height == height)
        for y in 0..<height {
            for x in 0..<width {
                let u = (Double(x) + 0.5) / Double(width)
                let v = (Double(y) + 0.5) / Double(height)
                try #require(isClose(pixels.at(u, v), reference.at(u, v), within: 3), "Pixel (\(x), \(y))")
            }
        }
    }

    @Test(arguments: [false, true])
    func smallDNGsOpenAsSixteenBitRawWithOrWithoutMetadata(metadata: Bool) throws {
        defer { picture.remove() }
        let context = try #require(CGContext(
            data: nil, width: 320, height: 58, bitsPerComponent: 8, bytesPerRow: 0,
            space: RenderEngine.sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 320, height: 58))
        let exif = [kCGImagePropertyExifDateTimeOriginal: "2026:03:07 09:00:00"]
        let properties: [CFString: Any] = metadata ? [kCGImagePropertyExifDictionary: exif] : [:]
        try LinearDNG.write(try #require(context.makeImage()), properties: properties, to: url)
        let data = try Data(contentsOf: url)
        #expect(data.count == 102_400)
        // Bypass Folio's compatibility path. The file itself must select the primary.
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        #expect(CGImageSourceGetType(source) as String? == "com.adobe.raw-image")
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(image.width == 320 && image.height == 58 && image.bitsPerComponent == 16)
        let reader = try #require(TIFFReader(data))
        let main = try #require(reader.directory(at: reader.firstDirectoryOffset))
        #expect((main[34665] != nil) == metadata)
        let children = try #require(main[330]?.integers)
        try #require(children.count == 2)
        let preview = try #require(reader.directory(at: children[1]))
        let start = try #require(preview[273]?.integers.first)
        let count = try #require(preview[279]?.integers.first)
        try #require(start.isMultiple(of: 2) && start + count <= data.count)
        let jpeg = try #require(CGImageSourceCreateWithData(data[start..<(start + count)] as CFData, nil))
        #expect(CGImageSourceCreateImageAtIndex(jpeg, 0, nil)?.width == 320)
        let raw = try #require(reader.directory(at: children[0]))
        let end = try #require(raw[324]?.integers.last) + (try #require(raw[325]?.integers.last))
        #expect(end == data.count || end == data.count - 1)
    }

    @Test func aPictureThatEndsInsideATileKeepsItsEdges() async throws {
        // 301 × 203: the last tile of each row and the whole second row are filled up.
        let odd = try TestPicture(width: 301, height: 203)
        defer {
            odd.remove()
            picture.remove()
        }
        let file = odd.directory.appending(path: "rand.dng")
        try LinearDNG.write(try await rendered(odd), to: file)

        #expect(try #require(RenderSource(url: file)).size == CGSize(width: 301, height: 203))
        let pixels = try await develop(file)
        #expect(pixels.width == 301 && pixels.height == 203)
        #expect(isClose(pixels.at(0.995, 0.02), TestPicture.red, within: 3))
        #expect(isClose(pixels.at(0.995, 0.99), TestPicture.blue, within: 3))
        #expect(isClose(pixels.at(0.3, 0.99), TestPicture.grey, within: 3))
    }

    @Test func theFileCarriesAPreviewSoNobodyHasToDecodeItForAThumbnail() async throws {
        defer { picture.remove() }
        try LinearDNG.write(try await rendered(picture), to: url)

        let file = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageIfAbsent: false, kCGImageSourceCreateThumbnailFromImageAlways: false,
            kCGImageSourceThumbnailMaxPixelSize: 600,
        ]
        let embedded = try #require(CGImageSourceCreateThumbnailAtIndex(file, 0, options as CFDictionary))
        #expect(max(embedded.width, embedded.height) >= 256)
        let pixels = Pixels(RenderedImage(embedded))
        #expect(isClose(pixels.grey, TestPicture.grey, within: 6))
        #expect(isClose(pixels.red, TestPicture.red, within: 6))
    }

    @Test func metadataGoesIntoTheFileAsImageIOWouldWriteIt() async throws {
        defer { picture.remove() }
        let metadata: [CFString: Any] = [
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "Canon", kCGImagePropertyTIFFModel: "Canon EOS-1D X Mark II",
                kCGImagePropertyTIFFSoftware: "Folio", kCGImagePropertyTIFFOrientation: 1,
            ],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2016:08:14 10:00:00", kCGImagePropertyExifExposureTime: 0.004,
                kCGImagePropertyExifFNumber: 2.8, kCGImagePropertyExifISOSpeedRatings: [320],
                kCGImagePropertyExifFocalLength: 70.0, kCGImagePropertyExifLensModel: "EF70-200mm f/2.8L IS II USM",
            ],
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 64.1, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 21.9, kCGImagePropertyGPSLongitudeRef: "W",
            ],
            kCGImagePropertyIPTCDictionary: [
                kCGImagePropertyIPTCKeywords: ["Island", "Küste"], kCGImagePropertyIPTCStarRating: 4,
            ],
        ]
        try LinearDNG.write(try await rendered(picture), properties: metadata, originalFileName: "IMG_0001.CR2", to: url)

        let properties = try properties(of: url)
        let tiff = try #require(properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any])
        #expect(tiff[kCGImagePropertyTIFFMake] as? String == "Canon")
        #expect(tiff[kCGImagePropertyTIFFModel] as? String == "Canon EOS-1D X Mark II")
        #expect(tiff[kCGImagePropertyTIFFSoftware] as? String == "Folio")
        #expect(properties[kCGImagePropertyOrientation] as? Int ?? 1 == 1)
        let exif = try #require(properties[kCGImagePropertyExifDictionary] as? [CFString: Any])
        #expect(exif[kCGImagePropertyExifDateTimeOriginal] as? String == "2016:08:14 10:00:00")
        #expect(abs((exif[kCGImagePropertyExifExposureTime] as? Double ?? 0) - 0.004) < 0.00001)
        #expect(exif[kCGImagePropertyExifFNumber] as? Double == 2.8)
        #expect(exif[kCGImagePropertyExifISOSpeedRatings] as? [Int] == [320])
        #expect(exif[kCGImagePropertyExifLensModel] as? String == "EF70-200mm f/2.8L IS II USM")
        // The size the Exif block states is the picture's.
        #expect(exif[kCGImagePropertyExifPixelXDimension] as? Int == 600)
        let gps = try #require(properties[kCGImagePropertyGPSDictionary] as? [CFString: Any])
        #expect(abs((gps[kCGImagePropertyGPSLatitude] as? Double ?? 0) - 64.1) < 0.0001)
        #expect(gps[kCGImagePropertyGPSLongitudeRef] as? String == "W")
        let iptc = try #require(properties[kCGImagePropertyIPTCDictionary] as? [CFString: Any])
        #expect(iptc[kCGImagePropertyIPTCKeywords] as? [String] == ["Island", "Küste"])
        let dng = try #require(properties[kCGImagePropertyDNGDictionary] as? [CFString: Any])
        #expect(dng["OriginalRawFileName" as CFString] as? String == "IMG_0001.CR2")
        // Make and model are in the XMP, not in the TIFF fields where RawTherapee would
        // look the camera up and use its colours instead of the file's.
        let reader = try #require(TIFFReader(try Data(contentsOf: url)))
        let first = try #require(reader.directory(at: reader.firstDirectoryOffset))
        #expect(first[271] == nil && first[272] == nil)
        #expect(first[700] != nil)
        // A camera's name in the file does not make the decoder use that camera's colours.
        let pixels = try await develop(url)
        #expect(isClose(pixels.red, TestPicture.red, within: 3))
        #expect(isClose(pixels.blue, TestPicture.blue, within: 3))
    }

    @Test func aDngFromFolioDevelopsLikeAnyOtherRaw() async throws {
        defer { picture.remove() }
        try LinearDNG.write(try await rendered(picture), to: url)

        let plain = try await develop(url)
        let brighter = try await develop(url) { $0.tone.exposure = 1 }
        let warmer = try await develop(url) {
            $0.whiteBalance = DevelopSettings.WhiteBalance(temperature: 9000, tint: 0)
        }
        // One stop doubles the light: middle grey 128 becomes 174.
        #expect(abs(brighter.grey.g - 174) <= 5)
        #expect(warmer.grey.r > plain.grey.r + 8 && warmer.grey.b < plain.grey.b)
    }

    @Test func whiteBalanceWarmsGreyThroughoutTheDaylightRange() async throws {
        defer { picture.remove() }
        try LinearDNG.write(try await rendered(picture), to: url)

        // The D50/D65 experiment gave almost the same grey at both ends and
        // reversed direction near 5800 K. Hold tint fixed and allow for rounding.
        var previous: Int?
        for kelvin in [5000.0, 5400, 5800, 6100, 6500] {
            let frame = try await develop(url) {
                $0.whiteBalance = .init(temperature: kelvin, tint: 10)
            }
            let warmth = frame.grey.r - frame.grey.b
            if let previous {
                #expect(warmth >= previous + 2, "Red minus blue at \(kelvin) K")
            }
            previous = warmth
        }
    }

    @Test func whiteBalanceStartsAtD65AndTintCanBeReset() async throws {
        defer { picture.remove() }
        try LinearDNG.write(try await rendered(picture), to: url)
        let file = url
        let start = try #require(await PictureWork.run { RenderSource(url: file)?.asShot })
        #expect(abs(start.temperature - 6500) < 100)

        let plain = try await develop(url)
        let magenta = try await develop(url) {
            $0.whiteBalance = .init(temperature: start.temperature, tint: start.tint + 25)
        }
        let reset = try await develop(url) { $0.whiteBalance = start }
        #expect(magenta.grey.r - magenta.grey.g > plain.grey.r - plain.grey.g + 5)
        #expect(magenta.grey.b - magenta.grey.g > plain.grey.b - plain.grey.g + 5)
        #expect(isClose(reset.grey, plain.grey, within: 1))
        #expect(isClose(reset.red, plain.red, within: 1))
        #expect(isClose(reset.blue, plain.blue, within: 1))
    }

    @Test func strongColoursComeBackAsTheyWentIn() async throws {
        defer { picture.remove() }
        // A cube of colours, five steps a channel, one patch of 8 pixels each. Left to
        // itself the decoder pulls the strong blues and purples towards grey by 60
        // steps and more: for a finished picture the pipeline switches that off.
        let steps = [32, 96, 160, 224]
        var colours: [(r: Int, g: Int, b: Int)] = []
        for r in steps { for g in steps { for b in steps { colours.append((r, g, b)) } } }
        let side = 8
        let context = try #require(
            CGContext(
                data: nil, width: side * side, height: side * side, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        for (index, colour) in colours.enumerated() {
            context.setFillColor(
                red: Double(colour.r) / 255, green: Double(colour.g) / 255, blue: Double(colour.b) / 255, alpha: 1)
            // The first row at the top.
            context.fill(CGRect(x: index % side * side, y: (side - 1 - index / side) * side, width: side, height: side))
        }
        try LinearDNG.write(try #require(context.makeImage()), to: url)

        let pixels = try await develop(url)
        for (index, colour) in colours.enumerated() {
            let x = (Double(index % side) + 0.5) / Double(side)
            let y = (Double(index / side) + 0.5) / Double(side)
            #expect(isClose(pixels.at(x, y), colour, within: 2), "\(colour) came back as \(pixels.at(x, y))")
        }
    }

    @Test func noiseReductionWorksOnALinearDng() async throws {
        defer { picture.remove() }
        // Grey with noise. The decoder takes no noise out of a linear DNG, so the
        // pipeline has to, or the control does nothing.
        let side = 256
        var bytes = [UInt8](repeating: 255, count: side * side * 4)
        var generator = SystemRandomNumberGenerator()
        for pixel in 0..<(side * side) {
            let value = UInt8(128 + Int.random(in: -10...10, using: &generator))
            bytes[pixel * 4] = value
            bytes[pixel * 4 + 1] = value
            bytes[pixel * 4 + 2] = value
        }
        let image = try bytes.withUnsafeMutableBytes { raw in
            try #require(
                CGContext(
                    data: raw.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                )?.makeImage())
        }
        try LinearDNG.write(image, to: url)
        #expect(try #require(RenderSource(url: url)).decoderReducesNoise == false)

        func spread(_ pixels: Pixels) -> Double {
            var values: [Double] = []
            for y in stride(from: 0.1, to: 0.9, by: 0.02) {
                for x in stride(from: 0.1, to: 0.9, by: 0.02) { values.append(Double(pixels.at(x, y).g)) }
            }
            let mean = values.reduce(0, +) / Double(values.count)
            return (values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)).squareRoot()
        }
        let noisy = spread(try await develop(url))
        let calm = spread(try await develop(url) { $0.detail.noiseReduction = 100 })
        #expect(noisy > 4)
        #expect(calm < noisy * 0.7)
    }

    @Test func aPictureInAnotherColourSpaceIsConverted() async throws {
        defer { picture.remove() }
        // Eight bits in sRGB, as a caller might hand it over.
        let source = try #require(CGImageSourceCreateWithURL(picture.url as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        try LinearDNG.write(image, to: url)

        let pixels = try await develop(url)
        #expect(isClose(pixels.grey, TestPicture.grey, within: 3))
        #expect(isClose(pixels.red, TestPicture.red, within: 3))
        #expect(isClose(pixels.blue, TestPicture.blue, within: 3))
    }
}
