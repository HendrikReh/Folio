import CoreGraphics
import FolioCore
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Writes a picture as a linear DNG: 16 bits per channel in linear light, losslessly
/// compressed, with a small thumbnail and a JPEG preview. macOS reads DNG but writes
/// none, so the file is put together here; ImageIO only serialises the metadata.
///
/// The file holds a finished picture, not a camera's sensor data. Its colours are
/// linear Rec. 2020, and the tags say so the way a DNG does: a colour matrix, a
/// neutral of 1, 1, 1 and a profile with a straight tone curve, so that a reader adds
/// no contrast of its own. Apple's RAW decoder and RawTherapee show such a file as the
/// picture that went in.
public enum LinearDNG {
    /// The colour space the pixels are stored in. A picture handed over in another
    /// one is converted.
    public static let colorSpace = CGColorSpace(name: CGColorSpace.linearITUR_2020)!
    /// What readers that look camera profiles up by model find: a name no camera has.
    public static let cameraModel = "Folio Linear Rec.2020"

    static let previewLongEdge = 2560
    package static let thumbnailLongEdge = 256
    private static let tileHeight = 256
    /// The pixels are stored this many stops darker than white, and the tag
    /// BaselineExposure brightens them by as much again, as DxO PureRAW does with its
    /// DNGs. Apple's decoder treats values near the white level as highlights to
    /// reconstruct and changes bright, strong colours there by up to 20 steps of 255;
    /// half a stop below it, Folio reads the picture back exactly. RawTherapee ignores
    /// the tag and shows the file half a stop darker.
    static let headroom = 0.5

    public enum Failure: Error, LocalizedError {
        case cannotRender
        case cannotEncodeMetadata
        case tooLarge
        case cannotWrite(URL)

        public var errorDescription: String? {
            switch self {
            case .cannotRender:
                L10n.text("Das Bild konnte nicht als DNG aufbereitet werden.", en: "The picture could not be prepared as a DNG.")
            case .cannotEncodeMetadata:
                L10n.text("Die DNG-Metadaten konnten nicht geschrieben werden.", en: "Could not encode the DNG metadata.")
            case .tooLarge:
                L10n.text("Das Bild ist für eine DNG-Datei zu groß.", en: "The picture is too large for a DNG file.")
            case .cannotWrite(let url):
                L10n.text(
                    "\(url.lastPathComponent) konnte nicht geschrieben werden.",
                    en: "\(url.lastPathComponent) could not be written.")
            }
        }
    }

    /// Writes `picture` to `url`, replacing a file that is there.
    ///
    /// - Parameters:
    ///   - properties: Metadata as ImageIO takes it for a new file: the TIFF, Exif, GPS
    ///     and IPTC dictionaries. Empty for a file that says nothing about itself.
    ///   - xmp: XMP to write along, e.g. title and people.
    ///   - originalFileName: The RAW file the picture was developed from, if any.
    public static func write(
        _ picture: CGImage, properties: [CFString: Any] = [:], xmp: CGImageMetadata? = nil,
        originalFileName: String? = nil, to url: URL
    ) throws {
        let width = picture.width
        let height = picture.height
        guard width > 0, height > 0, width < 65536, height < 65536, let bitmap = Bitmap(picture, bits: 16, space: colorSpace)
        else { throw Failure.cannotRender }
        // LibRaw and dcraw wrap to the next row at the image width even inside
        // a wider tile. TIFF 6.0 §15 requires tile dimensions in multiples of 16.
        let tileWidth = [16, 32, 64, 128, 256].last { $0 <= width } ?? 16
        let tiles = encodeTiles(bitmap, tileWidth: tileWidth)
        guard let thumbnail = Bitmap(picture, bits: 8, space: sRGB, longEdge: thumbnailLongEdge),
            let previewBitmap = Bitmap(picture, bits: 8, space: sRGB, longEdge: previewLongEdge),
            let previewImage = previewBitmap.context.makeImage(), let preview = jpeg(previewImage)
        else { throw Failure.cannotRender }
        let thumbnailData = thumbnail.rgb8()
        let metadata = try Metadata(properties, xmp: xmp, width: width, height: height)

        // The directories first with stand-ins for every offset: their sizes depend on
        // the number of values only, and the offsets follow from the sizes.
        var main = TIFFDirectory(metadata.main)
        main.set(.long(254, [1]))  // a reduced-resolution picture
        main.set(.long(256, [thumbnail.width]))
        main.set(.long(257, [thumbnail.height]))
        main.set(.short(258, [8, 8, 8]))
        main.set(.short(259, [1]))  // not compressed
        main.set(.short(262, [2]))  // RGB
        main.set(.long(273, [0]))
        main.set(.short(274, [1]))  // upright
        main.set(.short(277, [3]))
        main.set(.long(278, [thumbnail.height]))
        main.set(.long(279, [thumbnailData.count]))
        main.set(.short(284, [1]))
        main.set(.long(330, [0, 0]))
        if metadata.exif != nil { main.set(.long(34665, [0])) }
        if metadata.gps != nil { main.set(.long(34853, [0])) }
        main.set(.bytes(50706, [1, 4, 0, 0]))  // DNG version
        main.set(.bytes(50707, [1, 1, 0, 0]))  // the oldest version that can read it
        main.set(.ascii(50708, cameraModel))
        main.set(.signedRational(50721, Colorimetry.xyzToRec2020.flatMap { $0 }))  // ColorMatrix1
        main.set(.rational(50728, [1, 1, 1]))  // AsShotNeutral: white is equal parts
        main.set(.signedRational(50730, [headroom]))  // BaselineExposure: see `headroom`
        main.set(.short(50778, [21]))  // CalibrationIlluminant1: D65
        main.set(.short(50879, [1]))  // ColorimetricReference: a finished picture, not a scene
        main.set(.bytes(50781, withUnsafeBytes(of: UUID().uuid) { Array($0) }))  // RawDataUniqueID
        if let originalFileName, !originalFileName.isEmpty {
            main.set(.ascii(50827, originalFileName))
        }
        main.set(.ascii(50936, "Folio"))  // ProfileName
        main.set(.float(50940, [0, 0, 1, 1]))  // ProfileToneCurve: straight
        main.set(.long(50941, [3]))  // ProfileEmbedPolicy: no restrictions
        main.set(.signedRational(50964, Colorimetry.rec2020ToXYZD50.flatMap { $0 }))  // ForwardMatrix1
        main.set(.long(51110, [1]))  // DefaultBlackRender: none

        let across = (width + tileWidth - 1) / tileWidth
        var raw = TIFFDirectory()
        raw.set(.long(254, [0]))  // the picture itself
        raw.set(.long(256, [width]))
        raw.set(.long(257, [height]))
        raw.set(.short(258, [16, 16, 16]))
        raw.set(.short(259, [7]))  // JPEG, here the lossless kind
        raw.set(.short(262, [34892]))  // linear raw
        raw.set(.short(277, [3]))
        raw.set(.short(284, [1]))
        raw.set(.long(322, [tileWidth]))
        raw.set(.long(323, [tileHeight]))
        raw.set(.long(324, tiles.map { _ in 0 }))
        raw.set(.long(325, tiles.map(\.count)))
        raw.set(.long(50717, [65535, 65535, 65535]))  // WhiteLevel
        raw.set(.rational(50718, [1, 1]))  // DefaultScale
        raw.set(.long(50719, [0, 0]))  // DefaultCropOrigin
        raw.set(.long(50720, [width, height]))  // DefaultCropSize
        precondition(tiles.count == across * ((height + tileHeight - 1) / tileHeight))

        var previewDirectory = TIFFDirectory()
        previewDirectory.set(.long(254, [1]))
        previewDirectory.set(.long(256, [previewBitmap.width]))
        previewDirectory.set(.long(257, [previewBitmap.height]))
        previewDirectory.set(.short(258, [8, 8, 8]))
        previewDirectory.set(.short(259, [7]))  // JPEG
        previewDirectory.set(.short(262, [6]))  // YCbCr
        previewDirectory.set(.long(273, [0]))
        previewDirectory.set(.short(277, [3]))
        previewDirectory.set(.long(278, [previewBitmap.height]))
        previewDirectory.set(.long(279, [preview.data.count]))
        previewDirectory.set(.short(284, [1]))
        previewDirectory.set(.short(530, [preview.subsampling.horizontal, preview.subsampling.vertical]))
        previewDirectory.set(.short(531, [1]))
        previewDirectory.set(.rational(532, [0, 255, 128, 255, 128, 255]))
        previewDirectory.set(.long(50970, [2]))  // PreviewColorSpace: sRGB

        func even(_ count: Int) -> Int { count + count % 2 }
        var offset = 8
        let mainOffset = offset
        offset += main.byteCount
        let exifOffset = offset
        offset += metadata.exif?.byteCount ?? 0
        let gpsOffset = offset
        offset += metadata.gps?.byteCount ?? 0
        let rawOffset = offset
        offset += raw.byteCount
        let previewOffset = offset
        offset += previewDirectory.byteCount
        // Keep short files recognisable as RAW by ImageIO. Leave an even gap
        // after the directories, outside the byte counts of all three images.
        let payload = even(thumbnailData.count) + even(preview.data.count)
            + tiles.reduce(0) { $0 + even($1.count) }
        let gap = max(0, DNGInput.minimumRenderedBytes - offset - payload)
        offset += gap
        let thumbnailOffset = offset
        offset += even(thumbnailData.count)
        let previewDataOffset = offset
        offset += even(preview.data.count)
        var tileOffsets: [Int] = []
        for tile in tiles {
            tileOffsets.append(offset)
            offset += even(tile.count)
        }
        // A TIFF addresses its content with 32 bits.
        guard offset < Int(UInt32.max) else { throw Failure.tooLarge }

        main.set(.long(273, [thumbnailOffset]))
        main.set(.long(330, [rawOffset, previewOffset]))
        if metadata.exif != nil { main.set(.long(34665, [exifOffset])) }
        if metadata.gps != nil { main.set(.long(34853, [gpsOffset])) }
        raw.set(.long(324, tileOffsets))
        previewDirectory.set(.long(273, [previewDataOffset]))

        var head = Data(capacity: tileOffsets.first ?? offset)
        head.append(contentsOf: [0x49, 0x49, 42, 0, UInt8(mainOffset), 0, 0, 0])
        head.append(main.data(at: mainOffset))
        if let exif = metadata.exif { head.append(exif.data(at: exifOffset)) }
        if let gps = metadata.gps { head.append(gps.data(at: gpsOffset)) }
        head.append(raw.data(at: rawOffset))
        head.append(previewDirectory.data(at: previewOffset))
        if gap > 0 { head.append(Data(count: gap)) }
        head.append(thumbnailData)
        if thumbnailData.count % 2 == 1 { head.append(0) }
        head.append(preview.data)
        if preview.data.count % 2 == 1 { head.append(0) }
        precondition(head.count == (tileOffsets.first ?? offset))

        guard FileManager.default.createFile(atPath: url.path, contents: nil),
            let handle = try? FileHandle(forWritingTo: url)
        else { throw Failure.cannotWrite(url) }
        do {
            try handle.write(contentsOf: head)
            for tile in tiles {
                try handle.write(contentsOf: tile)
                if tile.count % 2 == 1 { try handle.write(contentsOf: Data([0])) }
            }
            try handle.close()
        } catch {
            try? handle.close()
            try? FileManager.default.removeItem(at: url)
            throw Failure.cannotWrite(url)
        }
    }

    // MARK: Pixels

    private static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    /// A picture drawn into memory Folio can read: four samples a pixel, the fourth
    /// unused, rows from the top.
    private final class Bitmap {
        let context: CGContext
        let width: Int
        let height: Int

        init?(_ picture: CGImage, bits: Int, space: CGColorSpace, longEdge: Int? = nil) {
            let scale = longEdge.map { min(1, Double($0) / Double(max(picture.width, picture.height))) } ?? 1
            width = max(1, Int((Double(picture.width) * scale).rounded()))
            height = max(1, Int((Double(picture.height) * scale).rounded()))
            var info = CGImageAlphaInfo.noneSkipLast.rawValue
            if bits == 16 { info |= CGBitmapInfo.byteOrder16Little.rawValue }
            guard
                let context = CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: bits, bytesPerRow: width * bits / 2,
                    space: space, bitmapInfo: info)
            else { return nil }
            context.interpolationQuality = scale < 1 ? .high : .none
            context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
            self.context = context
        }

        /// The pixels as three bytes each. For a bitmap of 8 bits only.
        func rgb8() -> Data {
            guard let memory = context.data else { return Data() }
            let source = memory.assumingMemoryBound(to: UInt8.self)
            var data = Data(count: width * height * 3)
            data.withUnsafeMutableBytes { raw in
                let target = raw.bindMemory(to: UInt8.self).baseAddress!
                for pixel in 0..<(width * height) {
                    target[pixel * 3] = source[pixel * 4]
                    target[pixel * 3 + 1] = source[pixel * 4 + 1]
                    target[pixel * 3 + 2] = source[pixel * 4 + 2]
                }
            }
            return data
        }
    }

    /// The picture cut into tiles from the top left, row by row, each compressed by
    /// itself. A tile that reaches over the edge repeats the last pixel, which costs
    /// next to nothing.
    private static func encodeTiles(_ bitmap: Bitmap, tileWidth: Int) -> [Data] {
        guard let memory = bitmap.context.data else { return [] }
        // Sendable for the closure below: every tile only reads the picture.
        nonisolated(unsafe) let source = memory.assumingMemoryBound(to: UInt16.self)
        // Fixed point: the samples times 2^-headroom, rounded.
        let factor = UInt32((65536 * pow(2, -headroom)).rounded())
        let (width, height) = (bitmap.width, bitmap.height)
        let across = (width + tileWidth - 1) / tileWidth
        let down = (height + tileHeight - 1) / tileHeight
        let sampleCount = tileWidth * tileHeight * 3
        let results = UnsafeMutablePointer<Data>.allocate(capacity: across * down)
        results.initialize(repeating: Data(), count: across * down)
        defer {
            results.deinitialize(count: across * down)
            results.deallocate()
        }
        nonisolated(unsafe) let slots = results
        DispatchQueue.concurrentPerform(iterations: across * down) { index in
            let left = index % across * tileWidth
            let top = index / across * tileHeight
            let samples = UnsafeMutablePointer<UInt16>.allocate(capacity: sampleCount)
            defer { samples.deallocate() }
            for row in 0..<tileHeight {
                let line = source + min(top + row, height - 1) * width * 4
                let target = samples + row * tileWidth * 3
                for column in 0..<tileWidth {
                    let pixel = line + min(left + column, width - 1) * 4
                    target[column * 3] = UInt16(min((UInt32(pixel[0]) * factor + 32768) >> 16, 65535))
                    target[column * 3 + 1] = UInt16(min((UInt32(pixel[1]) * factor + 32768) >> 16, 65535))
                    target[column * 3 + 2] = UInt16(min((UInt32(pixel[2]) * factor + 32768) >> 16, 65535))
                }
            }
            // Every index is written by one iteration only.
            slots[index] = LosslessJPEG.encode(
                UnsafeBufferPointer(start: samples, count: sampleCount), width: tileWidth, height: tileHeight,
                components: 3)
        }
        return (0..<(across * down)).map { results[$0] }
    }

    /// The preview as a JPEG file, and how its colour is subsampled, which the TIFF
    /// directory around it has to state.
    private static func jpeg(_ image: CGImage) -> (data: Data, subsampling: (horizontal: Int, vertical: Int))? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        let bytes = data as Data
        // The frame header (SOF) says how many samples of brightness come to one of colour.
        var subsampling = (horizontal: 2, vertical: 2)
        var position = 2
        while position + 4 <= bytes.count, bytes[position] == 0xFF {
            let marker = bytes[position + 1]
            let length = Int(bytes[position + 2]) << 8 | Int(bytes[position + 3])
            if (0xC0...0xC2).contains(marker), position + 11 < bytes.count {
                subsampling = (Int(bytes[position + 11] >> 4), Int(bytes[position + 11] & 0x0F))
                break
            }
            if marker == 0xDA { break }
            position += 2 + length
        }
        return (bytes, subsampling)
    }

    // MARK: Metadata

    /// The metadata as TIFF fields. ImageIO knows how every Exif, GPS and IPTC value is
    /// stored but writes no DNG, so it writes a TIFF of one pixel into memory, and the
    /// fields are taken over from there.
    private struct Metadata {
        var main: [TIFFField] = []
        var exif: TIFFDirectory?
        var gps: TIFFDirectory?

        /// What of the first directory describes the photo and not the one pixel:
        /// description, software, date, artist, copyright. IPTC and XMP are repacked.
        ///
        /// Make and model go into the XMP only. RawTherapee looks a camera up by the
        /// TIFF fields and replaces the file's colour matrix with that camera's, which
        /// turns the Rec. 2020 colours of a finished picture pink and green.
        private static let kept: [UInt16] = [270, 305, 306, 315, 33432]

        init(_ properties: [CFString: Any], xmp: CGImageMetadata?, width: Int, height: Int) throws {
            if properties.isEmpty {
                if let xmp { main.append(try Self.xmpField(xmp)) }
                return
            }
            guard let context = CGContext(
                    data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: LinearDNG.sRGB,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
                let pixel = context.makeImage()
            else { throw Failure.cannotEncodeMetadata }
            let data = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(data, UTType.tiff.identifier as CFString, 1, nil)
            else { throw Failure.cannotEncodeMetadata }
            if let xmp {
                CGImageDestinationAddImageAndMetadata(destination, pixel, xmp, properties as CFDictionary)
            } else {
                CGImageDestinationAddImage(destination, pixel, properties as CFDictionary)
            }
            guard CGImageDestinationFinalize(destination), let reader = TIFFReader(data as Data),
                let first = reader.directory(at: reader.firstDirectoryOffset)
            else { throw Failure.cannotEncodeMetadata }
            main = Metadata.kept.compactMap { first[$0] }
            if var iptc = first[33723]?.bytes {
                // Photoshop and ExifTool expect LONGs. Count words, but preserve IIM byte order.
                while iptc.count % 4 != 0 { iptc.append(0) }
                main.append(TIFFField(tag: 33723, type: 4, count: iptc.count / 4, bytes: iptc))
            }
            if let merged = try Self.mergedXMP(first[700], fallback: xmp, make: first[271]?.text, model: first[272]?.text) {
                main.append(try Self.xmpField(merged))
            }
            if let offset = first[34665]?.integers.first, var directory = reader.directory(at: offset) {
                // The size is the picture's, not the one pixel's; the colours are those
                // of no standard space; and what points elsewhere in that file stays there.
                if let values = properties[kCGImagePropertyExifDictionary] as? [CFString: Any],
                    let offset = values[kCGImagePropertyExifOffsetTimeOriginal] as? String,
                    ExifDate.zone(fromOffset: offset) != nil, directory[36867] != nil
                {
                    directory.set(.ascii(36881, offset))
                }
                directory.set(.long(40962, [width]))
                directory.set(.long(40963, [height]))
                directory.set(.short(40961, [65535]))
                directory.remove(37500)  // MakerNote
                directory.remove(40965)  // the interoperability directory
                exif = directory
            }
            if let offset = first[34853]?.integers.first, let directory = reader.directory(at: offset), !directory.isEmpty {
                gps = directory
            }
        }

        /// The XMP ImageIO wrote, with `tiff:Make` and `tiff:Model` added.
        private static func mergedXMP(
            _ field: TIFFField?, fallback: CGImageMetadata?, make: String?, model: String?
        ) throws -> CGImageMetadata? {
            let metadata: CGMutableImageMetadata
            if let field {
                guard let packet = CGImageMetadataCreateFromXMPData(field.bytes as CFData),
                    let copy = CGImageMetadataCreateMutableCopy(packet)
                else { throw Failure.cannotEncodeMetadata }
                metadata = copy
            } else if let fallback {
                guard let copy = CGImageMetadataCreateMutableCopy(fallback) else { throw Failure.cannotEncodeMetadata }
                metadata = copy
            } else {
                metadata = CGImageMetadataCreateMutable()
            }
            for (path, value) in [("tiff:Make", make), ("tiff:Model", model)] {
                guard let value = value?.trimmingCharacters(in: .whitespaces), !value.isEmpty else { continue }
                guard CGImageMetadataSetValueWithPath(metadata, nil, path as CFString, value as CFString) else {
                    throw Failure.cannotEncodeMetadata
                }
            }
            guard let tags = CGImageMetadataCopyTags(metadata), CFArrayGetCount(tags) > 0 else { return nil }
            return metadata
        }

        /// ImageIO serialises the XML. TIFF tag 700 holds the entire UTF-8 XMP packet.
        private static func xmpField(_ metadata: CGImageMetadata) throws -> TIFFField {
            guard let data = CGImageMetadataCreateXMPData(metadata, nil) as Data? else {
                throw Failure.cannotEncodeMetadata
            }
            var packet = data
            if !data.starts(with: "<?xpacket".utf8) {
                packet = Data("<?xpacket begin=\"\u{FEFF}\" id=\"W5M0MpCehiHzreSzNTczkc9d\"?>\n".utf8)
                packet.append(data)
                packet.append(contentsOf: "<?xpacket end=\"w\"?>".utf8)
            }
            return TIFFField(tag: 700, type: 1, count: packet.count, bytes: packet)
        }
    }
}

/// The numbers that tell a DNG reader what the stored colours are.
enum Colorimetry {
    typealias Matrix = [[Double]]

    /// CIE XYZ under D65 to linear Rec. 2020: a DNG's colour matrix runs this way.
    static let xyzToRec2020 = inverse(rec2020ToXYZ)
    /// Linear Rec. 2020 to CIE XYZ under D50, the white a DNG's forward matrix assumes.
    static let rec2020ToXYZD50 = multiply(adaptation(from: xyz(d65), to: xyz(d50)), rec2020ToXYZ)

    static let d65 = (x: 0.3127, y: 0.3290)
    static let d50 = (x: 0.3457, y: 0.3585)
    static let rec2020ToXYZ = rgbToXYZ(
        red: (0.708, 0.292), green: (0.170, 0.797), blue: (0.131, 0.046), white: d65)

    static func xyz(_ point: (x: Double, y: Double)) -> [Double] {
        [point.x / point.y, 1, (1 - point.x - point.y) / point.y]
    }

    /// The matrix from RGB with the given primaries and white point to XYZ.
    static func rgbToXYZ(
        red: (x: Double, y: Double), green: (x: Double, y: Double), blue: (x: Double, y: Double),
        white: (x: Double, y: Double)
    ) -> Matrix {
        let primaries = [xyz(red), xyz(green), xyz(blue)]
        let columns: Matrix = (0..<3).map { row in (0..<3).map { primaries[$0][row] } }
        let scale = apply(inverse(columns), xyz(white))
        return (0..<3).map { row in (0..<3).map { columns[row][$0] * scale[$0] } }
    }

    /// Bradford's adaptation from one white to another.
    static func adaptation(from source: [Double], to target: [Double]) -> Matrix {
        let bradford: Matrix = [[0.8951, 0.2664, -0.1614], [-0.7502, 1.7135, 0.0367], [0.0389, -0.0685, 1.0296]]
        let from = apply(bradford, source)
        let to = apply(bradford, target)
        let scale: Matrix = [[to[0] / from[0], 0, 0], [0, to[1] / from[1], 0], [0, 0, to[2] / from[2]]]
        return multiply(inverse(bradford), multiply(scale, bradford))
    }

    static func multiply(_ a: Matrix, _ b: Matrix) -> Matrix {
        (0..<3).map { row in (0..<3).map { column in (0..<3).reduce(0) { $0 + a[row][$1] * b[$1][column] } } }
    }

    static func apply(_ matrix: Matrix, _ vector: [Double]) -> [Double] {
        (0..<3).map { row in (0..<3).reduce(0) { $0 + matrix[row][$1] * vector[$1] } }
    }

    static func inverse(_ m: Matrix) -> Matrix {
        let (a, b, c) = (m[0][0], m[0][1], m[0][2])
        let (d, e, f) = (m[1][0], m[1][1], m[1][2])
        let (g, h, i) = (m[2][0], m[2][1], m[2][2])
        let determinant = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
        return [
            [(e * i - f * h) / determinant, (c * h - b * i) / determinant, (b * f - c * e) / determinant],
            [(f * g - d * i) / determinant, (a * i - c * g) / determinant, (c * d - a * f) / determinant],
            [(d * h - e * g) / determinant, (b * g - a * h) / determinant, (a * e - b * d) / determinant],
        ]
    }
}
