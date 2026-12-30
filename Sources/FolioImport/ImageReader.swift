import CryptoKit
import FolioCatalog
import FolioCore
import FolioRender
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Metadata read from an image file via ImageIO.
public struct ImageMetadata: Sendable, Equatable {
    public var width: Int?
    public var height: Int?
    /// How the pixels have to be turned to stand upright: the file's tag, or what a
    /// Canon noted elsewhere, see `CameraOrientation`.
    public var orientation = 1
    public var captureTime: Date?
    /// The program that wrote the file, or what the camera calls its firmware.
    public var software: String?
    public var cameraMake: String?
    public var cameraModel: String?
    public var lens: String?
    public var iso: Int?
    public var exposureTime: Double?
    public var fNumber: Double?
    public var focalLength: Double?
    public var gpsLatitude: Double?
    public var gpsLongitude: Double?
    /// Keywords stored in the file itself or in an XMP sidecar next to it.
    public var keywords: [String] = []
    /// Lightroom's keyword paths from the same places, "Animals|Birds|Eagle", see
    /// `Keyword.paths(names:hierarchical:)`.
    public var hierarchicalKeywords: [String] = []
    /// The stars the camera or another program gave the photo, 1 to 5.
    public var rating: Int?
    /// The flag a sidecar written by Folio carries: -1, 0 or 1.
    public var flag: Int?
    /// The develop settings a sidecar written by Folio carries.
    public var developJSON: String?
    /// `dc:title`, else IPTC's object name.
    public var title: String?
    /// `dc:description`, else IPTC's caption.
    public var caption: String?
    /// The named faces of `mwg-rs:Regions`, on the picture as shown.
    public var people: [NamedFace] = []
}

struct ImageReader {
    let source: CGImageSource
    private let url: URL
    private let dng: DNGInput?

    init(_ url: URL) throws {
        self.url = url
        dng = try DNGInput.read(url)
        guard let source = Self.imageSource(for: url, dng: dng) else {
            throw ImportError.unreadableImage(url)
        }
        self.source = source
    }

    /// Use the same validated representation for import and metadata transfer.
    static func imageSource(for url: URL, dng: DNGInput?) -> CGImageSource? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        if let data = dng?.paddedData {
            return CGImageSourceCreateWithData(data as CFData, options)
        }
        return CGImageSourceCreateWithURL(url as CFURL, options)
    }

    /// A catalog made before the small-DNG fix can hold IFD0's dimensions.
    /// Use the original even if the thumbnail was rebuilt with a crop.
    static func recoveredDNGSize(_ url: URL) -> (width: Int, height: Int)? {
        guard let dng = try? DNGInput.read(url), dng.paddedData != nil,
            let source = imageSource(for: url, dng: dng),
            let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = props[kCGImagePropertyPixelWidth] as? Int,
            let height = props[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        return (width, height)
    }

    func metadata() throws -> ImageMetadata {
        guard
            let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else {
            throw ImportError.unreadableImage(url)
        }
        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any] ?? [:]
        let exifAux = props[kCGImagePropertyExifAuxDictionary] as? [CFString: Any] ?? [:]

        var meta = ImageMetadata()
        meta.width = props[kCGImagePropertyPixelWidth] as? Int
        meta.height = props[kCGImagePropertyPixelHeight] as? Int
        meta.orientation =
            CameraOrientation.read(from: url).map { Int($0.rawValue) }
            ?? props[kCGImagePropertyOrientation] as? Int ?? 1

        if let original = exif[kCGImagePropertyExifDateTimeOriginal] as? String {
            let offset = exif[kCGImagePropertyExifOffsetTimeOriginal] as? String ?? dng?.offsetTimeOriginal
            meta.captureTime = ExifDate.parse(original, offset: offset)
        }
        meta.software = Self.software(in: props)
        meta.cameraMake = (tiff[kCGImagePropertyTIFFMake] as? String)?.trimmed
        meta.cameraModel = (tiff[kCGImagePropertyTIFFModel] as? String)?.trimmed
        meta.lens =
            (exif[kCGImagePropertyExifLensModel] as? String)?.trimmed
            ?? (exifAux[kCGImagePropertyExifAuxLensModel] as? String)?.trimmed
        meta.iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [Int])?.first
        meta.exposureTime = exif[kCGImagePropertyExifExposureTime] as? Double
        meta.fNumber = exif[kCGImagePropertyExifFNumber] as? Double
        meta.focalLength = exif[kCGImagePropertyExifFocalLength] as? Double

        // Without GPS reception a Canon writes 0°/0° and marks the position as invalid
        // (GPSStatus "V"). The status alone does not decide: shortly after losing reception
        // the camera writes the last position it knew, also with "V", and that is close
        // enough to be worth showing.
        if let lat = gps[kCGImagePropertyGPSLatitude] as? Double,
            let lon = gps[kCGImagePropertyGPSLongitude] as? Double,
            lat != 0 || lon != 0
        {
            let latRef = gps[kCGImagePropertyGPSLatitudeRef] as? String
            let lonRef = gps[kCGImagePropertyGPSLongitudeRef] as? String
            meta.gpsLatitude = latRef == "S" ? -lat : lat
            meta.gpsLongitude = lonRef == "W" ? -lon : lon
        }

        // Keywords can sit in the IPTC block, in embedded XMP, or in both.
        let iptc = props[kCGImagePropertyIPTCDictionary] as? [CFString: Any] ?? [:]
        meta.keywords = iptc[kCGImagePropertyIPTCKeywords] as? [String] ?? []
        if let embedded = CGImageSourceCopyMetadataAtIndex(source, 0, nil) {
            meta.keywords += Self.subjects(in: embedded)
            meta.hierarchicalKeywords = Self.hierarchicalSubjects(in: embedded)
            meta.rating = Self.rating(in: embedded)
            meta.title = XMPPeople.text(at: "dc:title", in: embedded)
            meta.caption = XMPPeople.text(at: "dc:description", in: embedded)
            meta.people =
                XMPPeople.regions(in: embedded)?
                .shown(orientation: meta.orientation, width: meta.width, height: meta.height) ?? []
        }
        if meta.rating == nil, let stars = iptc[kCGImagePropertyIPTCStarRating] as? Int, (1...5).contains(stars) {
            meta.rating = stars
        }
        meta.title = meta.title ?? (iptc[kCGImagePropertyIPTCObjectName] as? String)?.trimmed
        meta.caption = meta.caption ?? (iptc[kCGImagePropertyIPTCCaptionAbstract] as? String)?.trimmed
        return meta
    }

    /// Only when the photo was taken, by the clock of the camera, as text for `ExifDate.day` and
    /// `ExifDate.time`.
    static func captureText(of url: URL) -> String? {
        guard let source = imageSource(for: url, dng: try? DNGInput.read(url)),
            let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
        else { return nil }
        return exif[kCGImagePropertyExifDateTimeOriginal] as? String
    }

    /// Only the program that wrote the file, without the rest of the metadata.
    static func software(of url: URL) -> String? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return nil }
        return software(in: props)
    }

    private static func software(in props: [CFString: Any]) -> String? {
        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        return (tiff?[kCGImagePropertyTIFFSoftware] as? String)?.trimmed
    }

    /// `xmp:Rating`, if it is one to five stars. Other programs write -1 for rejected
    /// and 0 for none; neither says anything Folio would take over.
    static func rating(in metadata: CGImageMetadata) -> Int? {
        guard let text = CGImageMetadataCopyStringValueWithPath(metadata, nil, "xmp:Rating" as CFString) as String?,
            let value = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)),
            let stars = Int(exactly: value), (1...5).contains(stars)
        else { return nil }
        return stars
    }

    /// The entries of `dc:subject`, where XMP keeps keywords.
    static func subjects(in metadata: CGImageMetadata) -> [String] {
        XMPList.strings(at: "dc:subject", in: metadata)
    }

    /// The entries of `lr:hierarchicalSubject`, where Lightroom keeps keyword paths.
    static func hierarchicalSubjects(in metadata: CGImageMetadata) -> [String] {
        XMPList.strings(at: "\(Sidecar.lightroomPrefix):hierarchicalSubject", in: metadata)
    }

    /// True if `preview`, turned as the file's orientation tag asks and not yet by
    /// `CameraOrientation`, has the proportions of the image in `source`.
    /// Sony RAWs embed a 16:9 preview squeezed from the 3:2 frame, and the small EXIF
    /// thumbnail of many cameras is 4:3 with black bars: neither shows the picture as
    /// it is, so the image itself is decoded instead.
    static func hasProportions(_ preview: CGImage, of source: CGImageSource) -> Bool {
        guard
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int, width > 0,
            let height = properties[kCGImagePropertyPixelHeight] as? Int, height > 0,
            preview.height > 0
        else { return true }
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        let ratio =
            (5...8).contains(orientation)
            ? Double(height) / Double(width) : Double(width) / Double(height)
        // Rounding a 320 px thumbnail to whole pixels moves the ratio by half a percent.
        return abs(Double(preview.width) / Double(preview.height) / ratio - 1) < 0.03
    }

    /// True if the thumbnail may take more than reading a JPEG: decoding RAW data, a HEIC or a
    /// large TIFF. `longEdge` is that of the picture.
    func hasToDecode(longEdge: Int) -> Bool {
        if CGImageSourceGetType(source) as String? == UTType.jpeg.identifier { return false }
        return !(dng?.embedsFullSize ?? EmbeddedPicture.isFullSize(in: url, longEdge: longEdge))
    }

    /// True if the thumbnail of `url` has to show the RAW data, as the loupe does. Not if the
    /// file is incomplete: ImageIO shows a RAF that was cut off all black, and the embedded
    /// preview may be all that is left of the photo.
    static func showsRawData(_ url: URL) -> Bool {
        guard PreviewRenderer.isCameraRaw(url) else { return false }
        return (try? OriginalCheck.run(url, depth: .structure).finding) == nil
    }

    /// A thumbnail standing upright. A camera's RAW looks as it does in the loupe. All
    /// others, and with `quick` a RAW too, prefer the preview embedded in the file.
    ///
    /// That falls back to decoding the full image when the embedded preview is
    /// too small, e.g. the 160 px EXIF thumbnail of JPEGs and older RAW files, or does
    /// not have the image's proportions. 160 px is exactly half of what the grid wants,
    /// so half is too small as well. A small preview still serves if the image cannot be
    /// decoded, e.g. in a RAW file that was cut off: what is left of a photo may be all
    /// there is, and it must not stay out of the catalog.
    static func thumbnail(from source: CGImageSource, url: URL, quick: Bool = false) throws -> CGImage {
        let maxPixelSize = PreviewStore.thumbnailPixelSize
        if !quick, showsRawData(url),
            let picture = PreviewRenderer.picture(in: source, url: url, maxPixelSize: maxPixelSize)
        {
            return picture
        }
        var options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        var thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        if let embedded = thumbnail {
            let showsThePicture = hasProportions(embedded, of: source)
            if max(embedded.width, embedded.height) <= maxPixelSize / 2 || !showsThePicture {
                options[kCGImageSourceCreateThumbnailFromImageAlways] = true
                thumbnail =
                    CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
                    ?? (showsThePicture ? embedded : nil)
            }
        }
        guard let thumbnail = thumbnail.map({ CameraOrientation.upright($0, from: url) }) else {
            throw ImportError.thumbnailFailed(url)
        }
        return thumbnail
    }

    /// Writes the thumbnail as HEIC. The file appears under its name only when it is
    /// complete: a thumbnail that is made again replaces one the grid may be reading,
    /// and a write that fails leaves the old one.
    static func writeThumbnail(from source: CGImageSource, url: URL, to destination: URL) throws {
        let thumbnail = try thumbnail(from: source, url: url)
        try PreviewRenderer.writeHEIC(thumbnail, to: destination, quality: 0.7, failure: .thumbnailFailed(url))
    }
}

/// The XMP file next to an original, e.g. Lightroom's `IMG_0001.xmp` beside
/// `IMG_0001.CR2`. Folio reads it on import and, if the user switched that on, writes
/// its own rating, flag, keywords, develop settings, title, description and people
/// into it (`SidecarWriter`).
enum Sidecar {
    /// What a sidecar says about its photo.
    struct Content {
        var keywords: [String] = []
        var hierarchicalKeywords: [String] = []
        var rating: Int?
        var flag: Int?
        var developJSON: String?
        var title: String?
        var caption: String?
        /// As the sidecar holds them, on the picture as stored. `XMPPeople.Regions.shown`
        /// puts them on the picture as shown, which needs the photo's orientation.
        var regions: XMPPeople.Regions?
    }

    static let folioNamespace = "https://github.com/HendrikReh/Folio/ns/1.0/"
    static let folioPrefix = "folio"
    static let lightroomNamespace = "http://ns.adobe.com/lightroom/1.0/"
    static let lightroomPrefix = "lr"

    /// Where Folio writes the sidecar of `image`: the one that exists, else
    /// `name.xmp` for a RAW and `name.ext.xmp` for everything else.
    static func writeURL(for image: URL) -> URL {
        if let existing = url(for: image) { return existing }
        return (SupportedFormats.isRaw(image) || DNGInput.isDNG(image))
            ? image.deletingPathExtension().appendingPathExtension("xmp")
            : image.appendingPathExtension("xmp")
    }

    /// Everything Folio takes from the sidecar of `image`. Empty if there is none or
    /// it is unreadable: a broken sidecar must not keep the photo out of the catalog.
    static func content(for image: URL) -> Content {
        guard
            let url = url(for: image),
            let data = try? Data(contentsOf: url),
            let metadata = CGImageMetadataCreateFromXMPData(data as CFData)
        else {
            return Content()
        }
        var content = Content()
        content.keywords = ImageReader.subjects(in: metadata)
        content.hierarchicalKeywords = ImageReader.hierarchicalSubjects(in: metadata)
        content.rating = ImageReader.rating(in: metadata)
        if let flag = CGImageMetadataCopyStringValueWithPath(metadata, nil, "\(folioPrefix):flag" as CFString) as String? {
            content.flag = flag == "picked" ? 1 : flag == "rejected" ? -1 : nil
        }
        content.developJSON =
            CGImageMetadataCopyStringValueWithPath(metadata, nil, "\(folioPrefix):settings" as CFString) as String?
        content.title = XMPPeople.text(at: "dc:title", in: metadata)
        content.caption = XMPPeople.text(at: "dc:description", in: metadata)
        content.regions = XMPPeople.regions(in: metadata)
        return content
    }

    /// Writes Folio's part into the sidecar at `url` and leaves what else is in it.
    /// A sidecar that exists but cannot be read is not touched. The keywords go in as a
    /// plain list with their parents (`dc:subject`) and as Lightroom's paths. Where the
    /// faces are goes in only if developing leaves the frame as it is
    /// (`AssetFile.keepsFrame`); the names always do.
    static func write(_ content: SidecarContent, to url: URL) throws {
        let file = content.file
        let rating = file.rating
        let flag = file.flag.rawValue
        let keywords = content.keywords
        let developJSON = file.settingsJSON
        let metadata: CGMutableImageMetadata
        if FileManager.default.fileExists(atPath: url.path) {
            guard let data = try? Data(contentsOf: url),
                let existing = CGImageMetadataCreateFromXMPData(data as CFData),
                let copy = CGImageMetadataCreateMutableCopy(existing)
            else {
                throw SidecarError.unreadable(url)
            }
            metadata = copy
        } else {
            metadata = CGImageMetadataCreateMutable()
        }
        guard
            CGImageMetadataRegisterNamespaceForPrefix(
                metadata, folioNamespace as CFString, folioPrefix as CFString, nil),
            CGImageMetadataRegisterNamespaceForPrefix(
                metadata, lightroomNamespace as CFString, lightroomPrefix as CFString, nil),
            XMPPeople.register(metadata)
        else {
            throw SidecarError.cannotWrite(url)
        }

        func set(_ path: String, _ value: String?) {
            if let value {
                CGImageMetadataSetValueWithPath(metadata, nil, path as CFString, value as CFString)
            } else {
                CGImageMetadataRemoveTagWithPath(metadata, nil, path as CFString)
            }
        }
        set("xmp:Rating", rating > 0 ? String(rating) : nil)
        set("\(folioPrefix):flag", flag > 0 ? "picked" : flag < 0 ? "rejected" : nil)
        // A newer editor may have changed the sidecar since import. A rating
        // or keyword write must not erase a recipe this app cannot interpret.
        let path = "\(folioPrefix):settings"
        let existing = CGImageMetadataCopyStringValueWithPath(metadata, nil, path as CFString) as String?
        let protected = existing != developJSON && existing.flatMap {
            DevelopSettings(storedJSON: $0).compatibilityError
        } != nil
        if !protected && existing != developJSON {
            set(path, developJSON)
            let written = CGImageMetadataCopyStringValueWithPath(metadata, nil, path as CFString) as String?
            guard written == developJSON else { throw SidecarError.cannotWrite(url) }
        }
        XMPList.setKeywords(keywords, in: metadata)
        XMPPeople.setText(file.title, at: "dc:title", in: metadata)
        XMPPeople.setText(file.caption, at: "dc:description", in: metadata)
        let size = file.width.flatMap { width in file.height.map { (width: width, height: $0) } }
        XMPPeople.write(
            content.people, orientation: file.orientation, size: !protected && file.keepsFrame ? size : nil, into: metadata,
            remembering: true)
        guard let data = CGImageMetadataCreateXMPData(metadata, nil) as Data? else {
            throw SidecarError.cannotWrite(url)
        }
        try data.write(to: url, options: .atomic)
    }

    /// `IMG_0001.CR2.xmp` belongs to exactly that file. `IMG_0001.xmp` belongs to the RAW
    /// of that name: a JPEG shot alongside carries its metadata in itself.
    static func url(for image: URL) -> URL? {
        urls(for: image).first
    }

    /// Every sidecar of `image` that exists, the one read for keywords first.
    static func urls(for image: URL) -> [URL] {
        candidates(for: image).filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func candidates(for image: URL) -> [URL] {
        var candidates = [image.appendingPathExtension("xmp"), image.appendingPathExtension("XMP")]
        if SupportedFormats.isRaw(image) || DNGInput.isDNG(image) {
            let base = image.deletingPathExtension()
            candidates += [base.appendingPathExtension("xmp"), base.appendingPathExtension("XMP")]
        }
        return candidates
    }

    /// The keywords in the sidecar of `image`.
    static func keywords(for image: URL) -> [String] {
        content(for: image).keywords
    }
}

public enum SidecarError: Error, LocalizedError {
    case unreadable(URL)
    case cannotWrite(URL)

    public var errorDescription: String? {
        switch self {
        case .unreadable(let url):
            L10n.text(
                "\(url.lastPathComponent) ist nicht lesbar und bleibt unberührt.",
                en: "\(url.lastPathComponent) cannot be read and is left untouched.")
        case .cannotWrite(let url):
            L10n.cannotWrite(url)
        }
    }
}

enum PartialHash {
    static let chunkSize = 1 << 20

    /// SHA-256 over file size, first MB and last MB: fast duplicate detection for large RAWs.
    static func compute(_ url: URL, size: Int64) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        withUnsafeBytes(of: size.littleEndian) { hasher.update(bufferPointer: $0) }
        if let head = try handle.read(upToCount: chunkSize) {
            hasher.update(data: head)
        }
        if size > Int64(2 * chunkSize) {
            try handle.seek(toOffset: UInt64(size) - UInt64(chunkSize))
            if let tail = try handle.read(upToCount: chunkSize) {
                hasher.update(data: tail)
            }
        }
        return hasher.finalize().prefix(16).map { String(format: "%02x", $0) }.joined()
    }
}

extension String {
    fileprivate var trimmed: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        return value.isEmpty ? nil : value
    }
}
