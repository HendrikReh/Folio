import CoreImage
import CoreText
import FolioCatalog
import FolioCore
import FolioRender
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// How photos are exported.
public struct ExportOptions: Codable, Sendable, Equatable {
    public enum Format: String, Codable, CaseIterable, Sendable, Identifiable {
        case jpeg, heic, tiff, png
        /// A linear DNG of the developed picture (`LinearDNG`), for a RAW developer
        /// that goes on from there. Not a conversion of the camera's sensor data.
        case dng

        public var id: String { rawValue }

        public var fileExtension: String {
            switch self {
            case .jpeg: "jpg"
            case .heic: "heic"
            case .tiff: "tif"
            case .png: "png"
            case .dng: "dng"
            }
        }

        var type: UTType {
            switch self {
            case .jpeg: .jpeg
            case .heic: .heic
            case .tiff: .tiff
            case .png: .png
            case .dng: UTType("com.adobe.raw-image") ?? .rawImage
            }
        }

        /// JPEG and HEIC trade size for quality.
        public var hasQuality: Bool { self == .jpeg || self == .heic }

        /// A DNG keeps its colours in linear Rec. 2020 whatever profile is chosen.
        public var hasColorProfile: Bool { self != .dng }
    }

    /// How many bits per channel a PNG has.
    public enum PNGDepth: Int, Codable, CaseIterable, Sendable {
        case eight = 8
        case sixteen = 16
    }

    public enum ColorProfile: String, Codable, CaseIterable, Sendable, Identifiable {
        case sRGB, displayP3

        public var id: String { rawValue }

        var colorSpace: CGColorSpace {
            switch self {
            case .sRGB: RenderEngine.sRGB
            case .displayP3: RenderEngine.displayP3
            }
        }
    }

    public var format = Format.jpeg
    /// 0 to 1, for JPEG and HEIC.
    public var quality = 0.9
    /// Only for PNG: the other formats have one depth each, see `isDeep`.
    public var pngDepth = PNGDepth.eight
    /// The long edge in pixels, nil for the full size. A photo is never enlarged.
    public var longEdge: Int?
    public var colorProfile = ColorProfile.sRGB
    /// Sharpening for the output size, 0 to 100.
    public var sharpening = 0.0
    /// Camera, exposure, capture time, keywords, rating, title and description go into
    /// the file.
    public var includesMetadata = true
    /// The place a photo was taken at goes into the file. Only with `includesMetadata`.
    public var includesLocation = true
    /// The names of the people on the photo go into the file, and where their faces are
    /// if developing left the frame as it is. Only with `includesMetadata`.
    public var includesPeople = true
    /// The file name without extension: `{name}`, `{date}`, `{time}`, `{seq}`, `{rating}`.
    public var nameTemplate = "{name}"
    /// A line of text in the lower right corner, none if empty.
    public var watermark = ""
    /// Override identifying options for this export without editing the saved choices.
    public var sharesPrivately = false

    public var effective: ExportOptions {
        guard sharesPrivately else { return self }
        var copy = self
        copy.includesMetadata = false
        copy.includesLocation = false
        copy.includesPeople = false
        copy.nameTemplate = "{seq}"
        copy.watermark = ""
        return copy
    }

    public init() {}

    /// TIFF and DNG always keep 16 bits per channel, a PNG on request; JPEG and HEIC
    /// are written with 8.
    var isDeep: Bool {
        switch format {
        case .tiff, .dng: true
        case .png: pngDepth == .sixteen
        case .jpeg, .heic: false
        }
    }

    enum CodingKeys: String, CodingKey {
        case format, quality, pngDepth, longEdge, colorProfile, sharpening, includesMetadata, includesLocation, includesPeople
        case nameTemplate, watermark, sharesPrivately
    }

    /// Every key may be missing: options stored by an older version lack the newer ones
    /// and must still load.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let standard = ExportOptions()
        format = try c.decodeIfPresent(Format.self, forKey: .format) ?? standard.format
        quality = try c.decodeIfPresent(Double.self, forKey: .quality) ?? standard.quality
        pngDepth = try c.decodeIfPresent(PNGDepth.self, forKey: .pngDepth) ?? standard.pngDepth
        longEdge = try c.decodeIfPresent(Int.self, forKey: .longEdge)
        colorProfile = try c.decodeIfPresent(ColorProfile.self, forKey: .colorProfile) ?? standard.colorProfile
        sharpening = try c.decodeIfPresent(Double.self, forKey: .sharpening) ?? standard.sharpening
        includesMetadata = try c.decodeIfPresent(Bool.self, forKey: .includesMetadata) ?? standard.includesMetadata
        includesLocation = try c.decodeIfPresent(Bool.self, forKey: .includesLocation) ?? standard.includesLocation
        includesPeople = try c.decodeIfPresent(Bool.self, forKey: .includesPeople) ?? standard.includesPeople
        nameTemplate = try c.decodeIfPresent(String.self, forKey: .nameTemplate) ?? standard.nameTemplate
        watermark = try c.decodeIfPresent(String.self, forKey: .watermark) ?? standard.watermark
        sharesPrivately = try c.decodeIfPresent(Bool.self, forKey: .sharesPrivately) ?? standard.sharesPrivately
    }
}

public struct ExportResult: BatchResult, Sendable, Equatable {
    public var exported = 0
    /// Photos whose original is not reachable and that have no smart preview.
    public var offline = 0
    /// Photos exported from their smart preview, at most 2560 pixels.
    public var fromSmartPreview = 0
    public var errors = BatchErrors()
    public var files: [URL] = []
    public var total = 0

    public init() {}

    public var summary: String {
        var parts = [
            L10n.text(
                exported == 1 ? "1 Foto exportiert" : "\(exported) Fotos exportiert",
                en: exported == 1 ? "1 photo exported" : "\(exported) photos exported")
        ]
        if fromSmartPreview > 0 {
            parts.append(
                L10n.text("\(fromSmartPreview) aus der Smart-Vorschau", en: "\(fromSmartPreview) from the smart preview"))
        }
        if offline > 0 {
            parts.append(L10n.text("\(offline) nicht erreichbar", en: "\(offline) not reachable"))
        }
        if let errors = errors.text { parts.append(errors) }
        return parts.joined(separator: " · ")
    }
}

/// Writes photos as new files into a folder, developed as the catalog says: the same
/// pipeline as the develop view, at full resolution. Originals are only read, and an
/// existing file in the folder is never overwritten.
public struct Exporter: Sendable {
    public let catalog: Catalog
    private let volumeRoot: @Sendable (String) -> URL?

    public init(
        catalog: Catalog,
        volumeRoot: @escaping @Sendable (String) -> URL? = { VolumeLocator.rootURL(forVolumeUUID: $0) }
    ) {
        self.catalog = catalog
        self.volumeRoot = volumeRoot
    }

    public func run(
        assetIds: [Int64], options: ExportOptions, to folder: URL,
        progress report: @escaping @Sendable (ExportResult) -> Void = { _ in }
    ) async throws -> ExportResult {
        let options = options.effective
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var result = ExportResult()
        result.total = assetIds.count
        let previews = catalog.previews
        var roots = VolumeRoots(locate: volumeRoot)
        var sequence = 0

        for start in stride(from: 0, to: assetIds.count, by: 64) {
            let chunk = Array(assetIds[start..<min(start + 64, assetIds.count)])
            let items = try await catalog.dbPool.read { db in
                try AssetFile.fetch(db, assetIds: chunk).map { file in
                    // With their parents, so that other programs find the eagle under "Animals".
                    let keywords = options.includesMetadata
                        ? try Keyword.forFile(db, assetId: file.assetId) : FileKeywords()
                    let people = options.includesMetadata && options.includesPeople
                        ? try NamedFace.fetch(db, assetId: file.assetId) : []
                    return (file, keywords, people)
                }
            }
            for (file, keywords, people) in items {
                try Task.checkCancellation()
                sequence += 1
                let root = roots.root(for: file.volumeUUID)
                let original = root?.appending(path: file.relativePath, directoryHint: .notDirectory)
                let hasOriginal = original.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
                let smart = previews.smartURL(for: file.uuid)
                let source: (url: URL, isStandIn: Bool)
                if let original, hasOriginal {
                    source = (original, false)
                } else if FileManager.default.fileExists(atPath: smart.path) {
                    source = (smart, true)
                } else {
                    result.offline += 1
                    continue
                }
                let name = Self.fileName(for: file, template: options.nameTemplate, sequence: sequence)
                let destination = Self.freeURL(in: folder, name: name, fileExtension: options.format.fileExtension)
                do {
                    try await PictureWork.run {
                        try Self.export(
                            file, keywords: keywords, people: people, from: source.url, isStandIn: source.isStandIn,
                            options: options, to: destination)
                    }
                    result.exported += 1
                    if source.isStandIn { result.fromSmartPreview += 1 }
                    result.files.append(destination)
                } catch {
                    result.errors.add("\(file.fileName): \(error.localizedDescription)")
                }
                report(result)
            }
        }
        report(result)
        return result
    }

    // MARK: File names

    /// The file name without extension for one photo.
    public static func fileName(for file: AssetFile, template: String, sequence: Int) -> String {
        if template == "{seq}" { return String(format: "%04d", sequence) }
        let base = (file.fileName as NSString).deletingPathExtension
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let date = file.captureTime.map(formatter.string(from:)) ?? ""
        formatter.dateFormat = "HHmmss"
        let time = file.captureTime.map(formatter.string(from:)) ?? ""
        let values = [
            "name": base, "date": date, "time": time, "seq": String(format: "%04d", sequence),
            "rating": String(file.rating),
        ]
        let name = NameTemplate.clean(NameTemplate.fill(template.trimmingCharacters(in: .whitespaces)) { values[$0] })
        return name.isEmpty ? base : name
    }

    /// A name in the folder that no file has yet: `name.jpg`, else `name-2.jpg` and so on.
    /// `taken` are names to pass over although there is no such file.
    static func freeURL(in folder: URL, name: String, fileExtension: String, taken: Set<String> = []) -> URL {
        var url = folder.appending(path: "\(name).\(fileExtension)", directoryHint: .notDirectory)
        var counter = 2
        while taken.contains(url.lastPathComponent) || FileManager.default.fileExists(atPath: url.path) {
            url = folder.appending(path: "\(name)-\(counter).\(fileExtension)", directoryHint: .notDirectory)
            counter += 1
        }
        return url
    }

    // MARK: One photo

    /// `written` runs each time ImageIO has written the file, before a HEIC is checked and
    /// the file gets its name. It is there for the tests.
    static func export(
        _ file: AssetFile, keywords: FileKeywords, people: [NamedFace] = [], from url: URL, isStandIn: Bool,
        options: ExportOptions, to destination: URL, written: (URL) -> Void = { _ in }
    ) throws {
        let options = options.effective
        let settings = file.settings
        try settings.requireSupportedProcess()
        guard let source = try RenderSource(validating: url, isStandIn: isStandIn),
            var image = DevelopPipeline.image(
                source: source, settings: settings, options: RenderOptions(maxPixelSize: options.longEdge))
        else {
            throw ImportError.unreadableImage(url)
        }
        if options.sharpening > 0 {
            image = image.applyingFilter(
                "CISharpenLuminance",
                parameters: [kCIInputSharpnessKey: options.sharpening / 100 * 0.9, kCIInputRadiusKey: 1.2]
            ).cropped(to: image.extent)
        }
        let colorSpace = options.format == .dng ? LinearDNG.colorSpace : options.colorProfile.colorSpace
        guard let rendered = RenderEngine.shared.render(image, colorSpace: colorSpace, deep: options.isDeep)
        else {
            throw ImportError.unreadableImage(url)
        }
        var picture = rendered.image
        let mark = options.watermark.trimmingCharacters(in: .whitespacesAndNewlines)
        if !mark.isEmpty, let marked = Watermark.draw(mark, on: picture) {
            picture = marked
        }

        var properties: [CFString: Any] = [:]
        var xmp: CGImageMetadata?
        var originalName: String?
        if options.includesMetadata {
            if source.isRaw && !isStandIn {
                if let dng = source.dng {
                    originalName = dng.originalRawFileName
                } else {
                    originalName = file.fileName
                }
            }
            properties = metadata(
                of: isStandIn ? nil : url, file: file, keywords: keywords.names,
                includesLocation: options.includesLocation, dng: source.dng)
            xmp = Self.xmp(
                for: file, keywords: keywords, people: options.includesPeople ? people : [],
                size: (picture.width, picture.height))
        }
        if options.format.hasQuality {
            properties[kCGImageDestinationLossyCompressionQuality] = min(max(options.quality, 0.05), 1)
        }
        // The picture is upright already.
        properties[kCGImagePropertyOrientation] = 1

        let temporary = destination.deletingLastPathComponent()
            .appending(path: ".\(UUID().uuidString).\(options.format.fileExtension)", directoryHint: .notDirectory)
        // After the move there is nothing left under this name.
        defer { try? FileManager.default.removeItem(at: temporary) }
        if options.format == .dng {
            // ImageIO reads DNG but does not write it.
            do {
                try LinearDNG.write(
                    picture, properties: properties, xmp: xmp,
                    originalFileName: originalName, to: temporary)
            } catch LinearDNG.Failure.cannotWrite {
                throw ExportError.cannotWrite(destination)
            }
        } else {
            func encode() -> Bool {
                guard
                    let output = CGImageDestinationCreateWithURL(
                        temporary as CFURL, options.format.type.identifier as CFString, 1, nil)
                else { return false }
                if let xmp {
                    CGImageDestinationAddImageAndMetadata(output, picture, xmp, properties as CFDictionary)
                } else {
                    CGImageDestinationAddImage(output, picture, properties as CFDictionary)
                }
                guard CGImageDestinationFinalize(output) else { return false }
                written(temporary)
                return true
            }
            guard options.format == .heic ? HEICFile.write(to: temporary, encode: encode) : encode() else {
                throw ExportError.cannotWrite(destination)
            }
        }
        // Not replacing: a file that appeared meanwhile stays.
        try FileManager.default.moveItem(at: temporary, to: destination)
    }

    /// What the exported file says about itself: the original's camera data, and the
    /// keywords and the rating from the catalog.
    static func metadata(
        of original: URL?, file: AssetFile, keywords: [String], includesLocation: Bool, dng: DNGInput?
    ) -> [CFString: Any] {
        var properties: [CFString: Any] = [:]
        if let original, let source = ImageReader.imageSource(for: original, dng: dng),
            let found = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        {
            var copied = [kCGImagePropertyExifDictionary, kCGImagePropertyTIFFDictionary, kCGImagePropertyExifAuxDictionary,
                kCGImagePropertyIPTCDictionary]
            if includesLocation { copied.append(kCGImagePropertyGPSDictionary) }
            for key in copied {
                if let value = found[key] { properties[key] = value }
            }
        }
        // The size and the orientation describe the original, not this file.
        if var exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            if exif[kCGImagePropertyExifDateTimeOriginal] != nil, exif[kCGImagePropertyExifOffsetTimeOriginal] == nil {
                exif[kCGImagePropertyExifOffsetTimeOriginal] = dng?.offsetTimeOriginal
            }
            exif[kCGImagePropertyExifPixelXDimension] = nil
            exif[kCGImagePropertyExifPixelYDimension] = nil
            properties[kCGImagePropertyExifDictionary] = exif
        }
        var tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        tiff[kCGImagePropertyTIFFOrientation] = 1
        tiff[kCGImagePropertyTIFFSoftware] = "Folio"
        properties[kCGImagePropertyTIFFDictionary] = tiff

        var iptc = properties[kCGImagePropertyIPTCDictionary] as? [CFString: Any] ?? [:]
        iptc[kCGImagePropertyIPTCKeywords] = keywords.isEmpty ? nil : keywords
        iptc[kCGImagePropertyIPTCStarRating] = file.rating > 0 ? file.rating : nil
        iptc[kCGImagePropertyIPTCImageOrientation] = nil
        // What the catalog says, not what the original said.
        iptc[kCGImagePropertyIPTCObjectName] = file.title
        iptc[kCGImagePropertyIPTCCaptionAbstract] = file.caption
        if !includesLocation {
            for key in [
                kCGImagePropertyIPTCCity, kCGImagePropertyIPTCSubLocation, kCGImagePropertyIPTCProvinceState,
                kCGImagePropertyIPTCCountryPrimaryLocationName, kCGImagePropertyIPTCCountryPrimaryLocationCode,
            ] {
                iptc[key] = nil
            }
        }
        properties[kCGImagePropertyIPTCDictionary] = iptc.isEmpty ? nil : iptc
        return properties
    }

    /// The XMP of the exported file: title, description, keywords with Lightroom's
    /// paths, rating and people. HEIC keeps no IPTC block, so for it this is where the
    /// keywords are. The exported picture is upright and has `size`, so the faces need
    /// no turning; they go in only if developing left the frame as it is.
    static func xmp(
        for file: AssetFile, keywords: FileKeywords, people: [NamedFace], size: (width: Int, height: Int)
    ) -> CGImageMetadata? {
        let metadata = CGImageMetadataCreateMutable()
        guard
            CGImageMetadataRegisterNamespaceForPrefix(
                metadata, Sidecar.lightroomNamespace as CFString, Sidecar.lightroomPrefix as CFString, nil),
            XMPPeople.register(metadata)
        else { return nil }
        XMPPeople.setText(file.title, at: "dc:title", in: metadata)
        XMPPeople.setText(file.caption, at: "dc:description", in: metadata)
        XMPList.setKeywords(keywords, in: metadata)
        if file.rating > 0 {
            CGImageMetadataSetValueWithPath(metadata, nil, "xmp:Rating" as CFString, String(file.rating) as CFString)
        }
        XMPPeople.write(
            people, orientation: 1, size: file.keepsFrame ? size : nil, into: metadata, remembering: false)
        return metadata
    }
}

public enum ExportError: Error, LocalizedError {
    case cannotWrite(URL)

    public var errorDescription: String? {
        switch self {
        case .cannotWrite(let url):
            L10n.cannotWrite(url)
        }
    }
}

/// A line of text in the lower right corner of an exported picture.
enum Watermark {
    static func draw(_ text: String, on image: CGImage) -> CGImage? {
        let width = image.width
        let height = image.height
        let deep = image.bitsPerComponent > 8
        guard let space = image.colorSpace,
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: deep ? 16 : 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                    | (deep ? CGBitmapInfo.byteOrder16Little.rawValue : 0))
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        let size = max(Double(max(width, height)) * 0.018, 10)
        let font = CTFontCreateWithName("HelveticaNeue-Medium" as CFString, size, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 0.78),
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        let bounds = CTLineGetBoundsWithOptions(line, [])
        let margin = size * 1.2
        context.setShadow(offset: .zero, blur: size * 0.25, color: CGColor(gray: 0, alpha: 0.6))
        context.textPosition = CGPoint(
            x: max(Double(width) - bounds.width - margin, margin), y: margin - bounds.minY)
        CTLineDraw(line, context)
        return context.makeImage()
    }
}
