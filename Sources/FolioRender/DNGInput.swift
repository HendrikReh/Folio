import FolioCore
import Foundation

/// Inspect the primary image before letting ImageIO use a thumbnail or Core Image
/// build a lazy graph. A preview can be intact even when every RAW tile is gone.
package struct DNGInput: Sendable, Equatable {
    // Below 100 KiB ImageIO and Core Image can select the 8-bit TIFF thumbnail
    // even with a RAW hint. This is a decoder threshold, not a DNG requirement.
    static let minimumRenderedBytes = 100 * 1024
    /// Only small, validated, display-referred LinearRaw files need a copy.
    package let paddedData: Data?
    let linear: Bool
    let rendered: Bool
    package let offsetTimeOriginal: String?
    package let originalRawFileName: String?
    /// How many stops the whole picture has to be lifted before anything else.
    let baselineExposure: Double?
    /// True if a preview of about the size of the picture is in the file. ImageIO shows that
    /// one instead of decoding the picture.
    package let embedsFullSize: Bool

    enum Failure: LocalizedError {
        case damaged(URL)
        case unsupported(URL)
        case unsupportedFloatDepth(URL, Int)
        case unsupportedFloatDeflate(URL)

        var errorDescription: String? {
            switch self {
            case .damaged(let url):
                L10n.text("Ungültige DNG-Bilddaten in \(url.lastPathComponent).",
                          en: "Invalid DNG image data in \(url.lastPathComponent).")
            case .unsupported(let url):
                L10n.text("Unkomprimierte lineare 8-Bit-DNGs werden nicht unterstützt: \(url.lastPathComponent)",
                          en: "Unsupported uncompressed 8-bit linear DNG: \(url.lastPathComponent)")
            case .unsupportedFloatDepth(let url, let bits):
                L10n.text("Lineares DNG mit \(bits)-Bit-Gleitkommawerten wird nicht unterstützt: \(url.lastPathComponent)",
                          en: "Unsupported \(bits)-bit floating-point linear DNG: \(url.lastPathComponent)")
            case .unsupportedFloatDeflate(let url):
                L10n.text("Float16-DNG mit Deflate ohne Prädiktor wird nicht unterstützt: \(url.lastPathComponent)",
                          en: "Unsupported Float16 DNG with Deflate and no predictor: \(url.lastPathComponent)")
            }
        }
    }

    /// The DNGVersion tag distinguishes a DNG with a TIFF suffix from ordinary TIFF.
    package static func isDNG(_ url: URL) -> Bool {
        switch url.pathExtension.lowercased() {
        case "dng": return true
        case "tif", "tiff":
            guard let reader = try? TIFFReader(Data(contentsOf: url, options: .alwaysMapped)) else { return false }
            return reader.valueRange(of: 50706, inDirectoryAt: reader.firstDirectoryOffset) != nil
        default: return false
        }
    }

    /// Map the file so even a late IFD is addressable without reading the pixels.
    /// Copy only the requested fields, with a byte budget per directory.
    package static func read(_ url: URL) throws -> DNGInput? {
        let ext = url.pathExtension.lowercased()
        guard ext == "dng" || ext == "tif" || ext == "tiff" else { return nil }
        guard let reader = TIFFReader(try Data(contentsOf: url, options: .alwaysMapped)),
            reader.valueRange(of: 50706, inDirectoryAt: reader.firstDirectoryOffset)?.count == 4
        else {
            if ext == "dng" { throw Failure.damaged(url) }
            return nil
        }

        let first = reader.firstDirectoryOffset
        guard let main = reader.directory(at: first, selecting: [330, 34665, 50879], byteLimit: 4096) else {
            throw Failure.damaged(url)
        }
        let candidates = [first] + (main[330]?.integers ?? [])
        for offset in candidates {
            guard let image = reader.directory(
                at: offset, selecting: [254, 256, 257, 258, 259, 262, 277, 278, 284, 317, 322, 323, 339],
                byteLimit: 512),
                (image[254]?.integers.first ?? 0) == 0,
                let kind = image[262]?.integers.first, kind == 32803 || kind == 34892
            else { continue }
            let linear = kind == 34892
            if linear { try checkLinearEncoding(image, url: url) }
            guard validStorage(of: image, in: reader, at: offset) else { throw Failure.damaged(url) }
            // ImageIO omits OffsetTimeOriginal on some DNGs. Read only the
            // optional fields needed for import and export, independently of pixels.
            let exif = main[34665]?.integers.first.flatMap {
                reader.directory(at: $0, selecting: [36881], byteLimit: 16)
            }
            let name = reader.directory(at: first, selecting: [50827], byteLimit: 4096)?[50827]
            let exposure = reader.directory(at: first, selecting: [50730], byteLimit: 8)?[50730]
            let previews = candidates.compactMap { reader.directory(at: $0, selecting: [254, 256, 257], byteLimit: 64) }
                .filter { $0[254]?.integers.first == 1 }
            // Always validate storage against the real EOF before extending the
            // decoder's view. Never let the extra bytes satisfy a missing tile.
            let rendered = linear && main[50879]?.integers.first == 1
            var paddedData: Data?
            if rendered && reader.data.count < minimumRenderedBytes {
                var copy = reader.data
                copy.count = minimumRenderedBytes
                paddedData = copy
            }
            return DNGInput(
                paddedData: paddedData, linear: linear, rendered: rendered,
                offsetTimeOriginal: exif?[36881]?.text.flatMap { ExifDate.zone(fromOffset: $0) == nil ? nil : $0 },
                originalRawFileName: originalName(name), baselineExposure: exposure?.rationals.first,
                embedsFullSize: (previews.map(longEdge).max() ?? 0) * 10 > longEdge(image) * 9)
        }
        throw Failure.damaged(url)
    }

    private static func longEdge(_ image: TIFFDirectory) -> Int {
        max(image[256]?.integers.first ?? 0, image[257]?.integers.first ?? 0)
    }

    /// Check only the primary LinearRaw encoding. A working thumbnail says
    /// nothing about whether Core Image can develop the full image.
    private static func checkLinearEncoding(_ image: TIFFDirectory, url: URL) throws {
        let format = image[339]?.integers.first ?? 1
        let bits = image[258]?.integers.first
        let compression = image[259]?.integers.first ?? 1
        // Unsigned uncompressed 8-bit data can render white. Lossy JPEG is unaffected.
        if format == 1, bits == 8, compression == 1 {
            throw Failure.unsupported(url)
        }
        guard format == 3, let bits else { return }
        // ImageIO can read metadata but omit both dimensions at these depths.
        if bits == 24 || bits == 32 {
            throw Failure.unsupportedFloatDepth(url, bits)
        }
        // Deflate without prediction (the TIFF default) can silently render
        // black or corrupt pixels. Float16 with Predictor 3 works.
        if bits == 16, compression == 8, (image[317]?.integers.first ?? 1) == 1 {
            throw Failure.unsupportedFloatDeflate(url)
        }
    }

    /// Tag 50827 names the non-DNG original. Never copy a path or a previous
    /// export's DNG filename. Adobe permits ASCII and BYTE for UTF-8 filenames.
    private static func originalName(_ field: TIFFField?) -> String? {
        guard let field, field.type == 1 || field.type == 2,
            let name = String(bytes: field.bytes.prefix { $0 != 0 }, encoding: .utf8),
            !name.contains(where: { "/\\:".contains($0) })
        else { return nil }
        let ext = (name as NSString).pathExtension.lowercased()
        guard !ext.isEmpty, ext != "dng", !SupportedFormats.raster.contains(ext) else { return nil }
        return name
    }

    /// Check the table lengths before expanding them. A tile at the right or
    /// bottom is padded to the full tile size, the final strip may be shorter.
    private static func validStorage(of image: TIFFDirectory, in reader: TIFFReader, at offset: Int) -> Bool {
        guard let width = image[256]?.integers.first, width > 0,
            let height = image[257]?.integers.first, height > 0,
            let tables = reader.directory(at: offset, selecting: [273, 279, 324, 325], byteLimit: 8 << 20)
        else { return false }

        let tiled = image[322] != nil || image[323] != nil
        let columns = tiled ? image[322]?.integers.first : width
        let rows = tiled ? image[323]?.integers.first : (image[278]?.integers.first ?? height)
        let samples = image[277]?.integers.first ?? 1
        let planes = image[284]?.integers.first == 2 ? samples : 1
        guard let columns, columns > 0, let rows, rows > 0, (1...65535).contains(samples),
            let offsets = tables[tiled ? 324 : 273], let counts = tables[tiled ? 325 : 279],
            [3, 4].contains(offsets.type), [3, 4].contains(counts.type), counts.count == offsets.count
        else { return false }
        let across = (width - 1) / columns + 1
        let down = (height - 1) / rows + 1
        // All dimensions come from the file. Bound each multiplication by the
        // actual number of entries, even for an impossible 2^32 by 2^32 image.
        guard across <= offsets.count / down, across * down <= offsets.count / planes,
            offsets.count == across * down * planes
        else { return false }

        let uncompressed = (image[259]?.integers.first ?? 1) == 1
        let bits = image[258]?.integers.first ?? 1
        guard (1...32).contains(bits) else { return false }
        let rowBytes = (columns * bits * (samples / planes) + 7) / 8
        let sizes = counts.integers
        for (index, start) in offsets.integers.enumerated() {
            let size = sizes[index]
            guard start >= 8, size > 0, start <= reader.data.count - size else { return false }
            if uncompressed {
                let lines = tiled ? rows : min(rows, height - (index % down) * rows)
                guard size / rowBytes >= lines else { return false }
            }
        }
        return true
    }
}
