import CoreGraphics
import Foundation
import ImageIO

/// Which way up a Canon RAW was held when its orientation tag does not say.
///
/// With automatic rotation switched off in the camera, a Canon writes 1 ("upright")
/// into the orientation tag of every photo, also of one taken in portrait. ImageIO and
/// `CIRAWFilter` go by that tag and show the photo lying on its side. The camera noted
/// how it was held all the same, in the maker notes, and other RAW developers read it
/// there. Everything in Folio that decodes an original asks here, so that the catalog,
/// the thumbnails, the previews and the develop pipeline agree on which way is up.
///
/// Read are CR2 files and the DNGs made of them, which carry the maker notes along in
/// Adobe's private data (DxO PureRAW, Adobe's DNG Converter). A JPEG is left alone: a
/// program that turned its pixels may have kept the maker notes, and then they lie.
public enum CameraOrientation {
    /// The orientation to show `url` in instead of the one its tag gives. Nil if the tag
    /// is to be believed: the file is no Canon RAW, the tag says something other than
    /// upright, or the camera was held upright.
    public static func read(from url: URL) -> CGImagePropertyOrientation? {
        let isDNG: Bool
        switch url.pathExtension.lowercased() {
        case "cr2": isDNG = false
        case "dng", "tif", "tiff":
            guard DNGInput.isDNG(url) else { return nil }
            isDNG = true
        default: return nil
        }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let head = try? handle.read(upToCount: headSize) else { return nil }
        return read(head: head, isDNG: isDNG)
    }

    /// `image`, which ImageIO decoded from `url` by the tag, the way up it belongs.
    public static func upright(_ image: CGImage, from url: URL) -> CGImage {
        read(from: url).map { turned(image, to: $0) } ?? image
    }

    /// The directories and the maker notes stand at the beginning of the file. An import
    /// reads the first megabyte anyway, for the partial hash.
    private static let headSize = 1 << 20

    private enum Tag {
        static let make: UInt16 = 271
        static let orientation: UInt16 = 274
        static let exifDirectory: UInt16 = 34665
        static let makerNote: UInt16 = 37500
        static let dngPrivateData: UInt16 = 50740
        /// Canon's own: a block of facts about the camera at the moment of the photo.
        static let cameraInfo = 0x0D
    }

    static func read(head: Data, isDNG: Bool) -> CGImagePropertyOrientation? {
        guard let facts = facts(head: head, isDNG: isDNG), facts.tag == 1, facts.noted != .up else { return nil }
        return facts.noted
    }

    /// What the orientation tag of a Canon RAW says and what the camera noted, `.up` if
    /// it was held upright. Nil if there is no such note.
    static func facts(head: Data, isDNG: Bool) -> (tag: Int, noted: CGImagePropertyOrientation)? {
        guard let reader = TIFFReader(head), !reader.bigEndian,
            let main = reader.directory(at: reader.firstDirectoryOffset),
            main[Tag.make]?.text?.hasPrefix("Canon") == true,
            let note = isDNG ? privateMakerNote(main) : makerNote(reader, main),
            let info = cameraInfo(in: note),
            let noted = orientation(in: info)
        else { return nil }
        return (main[Tag.orientation]?.integers.first ?? 1, noted)
    }

    /// The maker notes and the place they had in the file the camera wrote: the offsets
    /// inside them count from the beginning of that file.
    private struct MakerNote {
        var bytes: [UInt8]
        var origin: Int
    }

    private static func makerNote(_ reader: TIFFReader, _ main: TIFFDirectory) -> MakerNote? {
        guard let exif = main[Tag.exifDirectory]?.integers.first,
            let range = reader.valueRange(of: Tag.makerNote, inDirectoryAt: exif)
        else { return nil }
        let start = reader.data.startIndex
        return MakerNote(
            bytes: Array(reader.data[(start + range.lowerBound)..<(start + range.upperBound)]), origin: range.lowerBound)
    }

    /// The maker notes as Adobe's private data keeps them: "Adobe", a zero, "MakN", the
    /// length, the byte order and the origin, both numbers big-endian, then the notes.
    private static func privateMakerNote(_ main: TIFFDirectory) -> MakerNote? {
        guard let data = main[Tag.dngPrivateData]?.bytes else { return nil }
        let bytes = [UInt8](data)
        let headerSize = 20
        guard bytes.count > headerSize, bytes.starts(with: Array("Adobe\0MakN".utf8)),
            bytes[14] == 0x49, bytes[15] == 0x49
        else { return nil }
        let origin = bytes[16..<20].reduce(0) { $0 << 8 | Int($1) }
        return MakerNote(bytes: Array(bytes[headerSize...]), origin: origin)
    }

    /// The maker notes are a TIFF directory. `TIFFReader` cannot read it, since its
    /// offsets count from somewhere else.
    private static func cameraInfo(in note: MakerNote) -> ArraySlice<UInt8>? {
        let bytes = note.bytes
        guard bytes.count >= 2 else { return nil }
        for index in 0..<number(bytes, 0, size: 2) {
            let entry = 2 + index * 12
            guard entry + 12 <= bytes.count else { return nil }
            guard number(bytes, entry, size: 2) == Tag.cameraInfo else { continue }
            // Compact cameras write a list of numbers here and no block of bytes.
            guard number(bytes, entry + 2, size: 2) == 7 else { return nil }
            let length = number(bytes, entry + 4, size: 4)
            let start = number(bytes, entry + 8, size: 4) - note.origin
            guard length > 4, start >= 0, start + length <= bytes.count else { return nil }
            return bytes[start..<(start + length)]
        }
        return nil
    }

    /// The place differs from model to model, the surroundings do not: the block begins
    /// with AA AA, further on come the bytes BB BB, and some multiple of four bytes behind
    /// them the number 0x101. Eight bytes after that number begins, one byte says how the
    /// camera was held: 0 upright, 1 and 2 on one side or the other. LibRaw finds it this
    /// way for models it has no table for. Checked here with files from an EOS-1D X and a
    /// 5D Mark III only.
    private static func orientation(in info: ArraySlice<UInt8>) -> CGImagePropertyOrientation? {
        let bytes = Array(info)
        guard bytes[0] == 0xAA, bytes[1] == 0xAA,
            let mark = (2..<(bytes.count - 1)).first(where: { bytes[$0] == 0xBB && bytes[$0 + 1] == 0xBB })
        else { return nil }
        // The same number turns up further on with another meaning. In all models whose
        // place is known (ExifTool's tables) it lies between 0x27 and 0x96.
        for start in stride(from: mark + 2, to: min(bytes.count, 256) - 8, by: 4)
        where number(bytes, start, size: 4) == 0x101 {
            switch bytes[start + 8] {
            case 0: return .up
            case 1: return .right
            case 2: return .left
            default: continue
            }
        }
        return nil
    }

    private static func number(_ bytes: [UInt8], _ offset: Int, size: Int) -> Int {
        (0..<size).reduce(0) { $0 | Int(bytes[offset + $1]) << (8 * $1) }
    }

    /// `image` turned by a quarter, as `orientation` asks. Any other orientation than
    /// the two a camera can report leaves it as it is.
    static func turned(_ image: CGImage, to orientation: CGImagePropertyOrientation) -> CGImage {
        let (width, height) = (image.width, image.height)
        let transform: CGAffineTransform
        switch orientation {
        case .right:
            transform = CGAffineTransform(translationX: 0, y: CGFloat(width)).rotated(by: -.pi / 2)
        case .left:
            transform = CGAffineTransform(translationX: CGFloat(height), y: 0).rotated(by: .pi / 2)
        default:
            return image
        }
        guard
            let context = CGContext(
                data: nil, width: height, height: width, bitsPerComponent: 8, bytesPerRow: 0,
                space: image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return image }
        context.interpolationQuality = .none
        context.concatenate(transform)
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? image
    }
}
