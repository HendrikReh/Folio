import CoreGraphics
import Foundation
import GRDB
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FolioCatalog
@testable import FolioCore
@testable import FolioImport

/// Title, description and people in sidecars, on import and in exports.
extension ImporterTests {
    /// A JPEG of `width` × `height` stored pixels with an orientation tag, and XMP or
    /// IPTC in the file if given.
    private func makePhoto(
        named name: String, width: Int = 600, height: Int = 400, orientation: Int = 1, xmp: CGImageMetadata? = nil,
        iptc: [CFString: Any]? = nil
    ) throws {
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(red: 0.6, green: 0.5, blue: 0.4, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let destination = try #require(
            CGImageDestinationCreateWithURL(
                photos.appending(path: name) as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        var properties: [CFString: Any] = [
            kCGImagePropertyOrientation: orientation,
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2019:07:01 12:00:00"],
        ]
        if let iptc { properties[kCGImagePropertyIPTCDictionary] = iptc }
        if let xmp {
            CGImageDestinationAddImageAndMetadata(destination, image, xmp, properties as CFDictionary)
        } else {
            CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        }
        #expect(CGImageDestinationFinalize(destination))
    }

    private func photoId(_ name: String, in catalog: Catalog? = nil) async throws -> Int64 {
        let catalog = catalog ?? self.catalog
        return try await catalog.dbPool.read { db in try Asset.resolve(db, nameOrUUID: name) }
    }

    private func xmp(at url: URL) throws -> CGImageMetadata {
        try #require(CGImageMetadataCreateFromXMPData(try Data(contentsOf: url) as CFData))
    }

    private func strings(_ path: String, in metadata: CGImageMetadata) -> [String] {
        guard let tag = CGImageMetadataCopyTagWithPath(metadata, nil, path as CFString),
            let items = CGImageMetadataTagCopyValue(tag) as? [CGImageMetadataTag]
        else { return [] }
        return items.compactMap { CGImageMetadataTagCopyValue($0) as? String }
    }

    private func value(_ path: String, in metadata: CGImageMetadata) -> String? {
        CGImageMetadataCopyStringValueWithPath(metadata, nil, path as CFString) as String?
    }

    private func close(_ a: CGRect, _ b: CGRect, within tolerance: Double = 1e-5) -> Bool {
        abs(a.minX - b.minX) < tolerance && abs(a.minY - b.minY) < tolerance && abs(a.width - b.width) < tolerance
            && abs(a.height - b.height) < tolerance
    }

    /// XMP with face regions as another program writes them.
    private func foreignRegions(
        _ regions: [(name: String?, type: String?, rect: CGRect)], appliedTo: (Int, Int), people: [String] = []
    ) throws -> CGMutableImageMetadata {
        let metadata = CGImageMetadataCreateMutable()
        #expect(XMPPeople.register(metadata))
        // Build the regions with Folio's writer, then give them the names and types asked for.
        var list: [CGImageMetadataTag] = []
        for region in regions {
            let one = CGImageMetadataCreateMutable()
            #expect(XMPPeople.register(one))
            XMPPeople.write(
                [NamedFace(name: region.name ?? "x", rect: region.rect)], orientation: 1,
                size: (appliedTo.0, appliedTo.1), into: one, remembering: false)
            var item = try #require(XMPPeople.regions(in: one)?.list.first?.tag)
            var fields = try #require(CGImageMetadataTagCopyValue(item) as? [String: CGImageMetadataTag])
            fields["Name"] = region.name.flatMap {
                CGImageMetadataTagCreate(
                    XMPPeople.regionsNamespace as CFString, "mwg-rs" as CFString, "Name" as CFString, .string,
                    $0 as CFString)
            }
            fields["Type"] = region.type.flatMap {
                CGImageMetadataTagCreate(
                    XMPPeople.regionsNamespace as CFString, "mwg-rs" as CFString, "Type" as CFString, .string,
                    $0 as CFString)
            }
            item = try #require(
                CGImageMetadataTagCreate(
                    XMPPeople.regionsNamespace as CFString, "mwg-rs" as CFString, "Region" as CFString, .structure,
                    fields as CFDictionary))
            list.append(item)
        }
        let dimensions: [String: CGImageMetadataTag] = [
            "w": try #require(
                CGImageMetadataTagCreate(
                    XMPPeople.dimensionsNamespace as CFString, "stDim" as CFString, "w" as CFString, .string,
                    String(appliedTo.0) as CFString)),
            "h": try #require(
                CGImageMetadataTagCreate(
                    XMPPeople.dimensionsNamespace as CFString, "stDim" as CFString, "h" as CFString, .string,
                    String(appliedTo.1) as CFString)),
        ]
        let info: [String: CGImageMetadataTag] = [
            "AppliedToDimensions": try #require(
                CGImageMetadataTagCreate(
                    XMPPeople.regionsNamespace as CFString, "mwg-rs" as CFString, "AppliedToDimensions" as CFString,
                    .structure, dimensions as CFDictionary)),
            "RegionList": try #require(
                CGImageMetadataTagCreate(
                    XMPPeople.regionsNamespace as CFString, "mwg-rs" as CFString, "RegionList" as CFString,
                    .arrayUnordered, list as CFArray)),
        ]
        #expect(
            CGImageMetadataSetTagWithPath(
                metadata, nil, "mwg-rs:Regions" as CFString,
                try #require(
                    CGImageMetadataTagCreate(
                        XMPPeople.regionsNamespace as CFString, "mwg-rs" as CFString, "Regions" as CFString,
                        .structure, info as CFDictionary))))
        if !people.isEmpty {
            #expect(
                CGImageMetadataSetTagWithPath(
                    metadata, nil, "Iptc4xmpExt:PersonInImage" as CFString,
                    try #require(
                        CGImageMetadataTagCreate(
                            XMPPeople.iptcNamespace as CFString, "Iptc4xmpExt" as CFString,
                            "PersonInImage" as CFString, .arrayUnordered, people as CFArray))))
        }
        return metadata
    }

    // MARK: Sidecars

    @Test func aSidecarCarriesTitleDescriptionAndPeopleOnThePictureAsStored() async throws {
        // Stored 600 × 400, shown turned a quarter clockwise: 400 × 600.
        try makePhoto(named: "hoch.jpg", orientation: 6)
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let id = try await photoId("hoch.jpg")
        let anna = CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.15)
        try await catalog.dbPool.write { db in
            try Asset.setTitle(db, assetIds: [id], title: "Am Strand")
            try Asset.setCaption(db, assetIds: [id], caption: "Zwei Kinder\nund ein Hund")
            try People.adopt(db, assetId: id, faces: [NamedFace(name: "Anna", rect: anna)])
            try SidecarQueue.setEnabled(db, true)
        }

        let result = try await SidecarWriter(catalog: catalog).run()

        #expect(result.written == 1)
        try checkPortraitSidecar(anna)
        // Another catalog takes it all back, on the picture as shown.
        let other = try Catalog(url: root.appending(path: "Zweiter.folio", directoryHint: .isDirectory))
        _ = try await Importer(catalog: other).addFolder(photos)
        let otherId = try await photoId("hoch.jpg", in: other)
        let (detail, faces) = try await other.dbPool.read { db in
            (try PhotoDetail.fetch(db, assetId: otherId), try NamedFace.fetch(db, assetId: otherId))
        }
        #expect(detail?.title == "Am Strand")
        #expect(detail?.caption == "Zwei Kinder\nund ein Hund")
        #expect(faces.map(\.name) == ["Anna"])
        #expect(close(try #require(faces.first).rect, anna))
        #expect(try await other.dbPool.read { db in try GridPhoto.fetchGrid(db, filter: PhotoFilter(text: "anna")) }.count == 1)
    }

    private func checkPortraitSidecar(_ anna: CGRect) throws {
        let sidecar = try xmp(at: photos.appending(path: "hoch.jpg.xmp"))
        let title = try #require(CGImageMetadataCopyTagWithPath(sidecar, nil, "dc:title" as CFString))
        #expect(CGImageMetadataTagGetType(title) == .alternateText)
        #expect(value("dc:title", in: sidecar) == "Am Strand")
        #expect(value("dc:description", in: sidecar) == "Zwei Kinder\nund ein Hund")
        #expect(strings("Iptc4xmpExt:PersonInImage", in: sidecar) == ["Anna"])
        #expect(strings("folio:people", in: sidecar) == ["Anna"])
        #expect(value("mwg-rs:Regions.mwg-rs:AppliedToDimensions.stDim:w", in: sidecar) == "600")
        #expect(value("mwg-rs:Regions.mwg-rs:AppliedToDimensions.stDim:h", in: sidecar) == "400")
        let regions = try #require(XMPPeople.regions(in: sidecar))
        #expect(regions.list.count == 1)
        let region = try #require(regions.list.first)
        #expect(region.name == "Anna")
        #expect(region.type == "Face")
        // On the stored picture: the shown picture's top left is the stored bottom left.
        #expect(close(region.rect, ExifOrientation.stored(anna, orientation: 6)))
        #expect(close(region.rect, CGRect(x: 0.2, y: 0.6, width: 0.15, height: 0.3)))
    }

    @Test func peopleAnotherProgramWroteStayInTheSidecar() async throws {
        try makePhoto(named: "gruppe.jpg")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let id = try await photoId("gruppe.jpg")
        // Written after the import, so Folio never read it.
        let foreign = try foreignRegions(
            [
                (name: "Carla", type: "Face", rect: CGRect(x: 0.6, y: 0.1, width: 0.1, height: 0.15)),
                (name: nil, type: "Face", rect: CGRect(x: 0.8, y: 0.1, width: 0.1, height: 0.15)),
                (name: nil, type: "Focus", rect: CGRect(x: 0.5, y: 0.5, width: 0.01, height: 0.01)),
            ], appliedTo: (600, 400), people: ["Carla"])
        let url = photos.appending(path: "gruppe.jpg.xmp")
        try (try #require(CGImageMetadataCreateXMPData(foreign, nil) as Data?)).write(to: url)
        try await catalog.dbPool.write { db in
            try People.adopt(
                db, assetId: id, faces: [NamedFace(name: "Anna", rect: CGRect(x: 0.1, y: 0.1, width: 0.1, height: 0.15))])
            try SidecarQueue.setEnabled(db, true)
        }

        _ = try await SidecarWriter(catalog: catalog).run()

        var sidecar = try xmp(at: url)
        #expect(strings("Iptc4xmpExt:PersonInImage", in: sidecar) == ["Carla", "Anna"])
        var list = try #require(XMPPeople.regions(in: sidecar)).list
        #expect(list.count == 4)
        #expect(Set(list.compactMap(\.name)) == ["Carla", "Anna"])
        #expect(list.contains { $0.type == "Focus" })

        // Folio takes away only the name it wrote.
        let face = try #require(try await catalog.dbPool.read { db in try FaceInfo.fetch(db, assetId: id) }.first)
        try await catalog.dbPool.write { db in try People.unname(db, faceId: face.id) }
        _ = try await SidecarWriter(catalog: catalog).run()

        sidecar = try xmp(at: url)
        #expect(strings("Iptc4xmpExt:PersonInImage", in: sidecar) == ["Carla"])
        #expect(strings("folio:people", in: sidecar).isEmpty)
        list = try #require(XMPPeople.regions(in: sidecar)).list
        #expect(list.count == 3)
        #expect(list.compactMap(\.name) == ["Carla"])
    }

    @Test func regionsMadeForAPictureOfOtherProportionsAreNeitherReadNorChanged() async throws {
        try makePhoto(named: "quer.jpg")
        // A program turned the picture and left the regions as they were.
        let foreign = try foreignRegions(
            [(name: "Dora", type: "Face", rect: CGRect(x: 0.2, y: 0.2, width: 0.1, height: 0.1))], appliedTo: (400, 600))
        let url = photos.appending(path: "quer.jpg.xmp")
        try (try #require(CGImageMetadataCreateXMPData(foreign, nil) as Data?)).write(to: url)

        _ = try await Importer(catalog: catalog).addFolder(photos)

        let id = try await photoId("quer.jpg")
        #expect(try await catalog.dbPool.read { db in try FaceInfo.fetch(db, assetId: id) }.isEmpty)
        try await catalog.dbPool.write { db in
            try People.adopt(
                db, assetId: id, faces: [NamedFace(name: "Anna", rect: CGRect(x: 0.5, y: 0.1, width: 0.1, height: 0.15))])
            try SidecarQueue.setEnabled(db, true)
        }
        _ = try await SidecarWriter(catalog: catalog).run()

        let sidecar = try xmp(at: url)
        #expect(strings("Iptc4xmpExt:PersonInImage", in: sidecar) == ["Anna"])
        let regions = try #require(XMPPeople.regions(in: sidecar))
        #expect(regions.list.compactMap(\.name) == ["Dora"])
        #expect(regions.appliedTo == CGSize(width: 400, height: 600))
    }

    @Test func regionsFolioHasNoPartInStayAsTheyWereWritten() async throws {
        try makePhoto(named: "fremd.jpg")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let id = try await photoId("fremd.jpg")
        // Written after the import for the full-size original, which has the same proportions.
        let foreign = try foreignRegions(
            [(name: "Carla", type: "Face", rect: CGRect(x: 0.6, y: 0.1, width: 0.1, height: 0.15))],
            appliedTo: (6000, 4000), people: ["Carla"])
        let url = photos.appending(path: "fremd.jpg.xmp")
        try (try #require(CGImageMetadataCreateXMPData(foreign, nil) as Data?)).write(to: url)
        try await catalog.dbPool.write { db in
            try Asset.setRating(db, assetIds: [id], rating: 3)
            try SidecarQueue.setEnabled(db, true)
        }

        _ = try await SidecarWriter(catalog: catalog).run()

        let sidecar = try xmp(at: url)
        #expect(value("xmp:Rating", in: sidecar) == "3")
        #expect(strings("Iptc4xmpExt:PersonInImage", in: sidecar) == ["Carla"])
        #expect(value("mwg-rs:Regions.mwg-rs:AppliedToDimensions.stDim:w", in: sidecar) == "6000")
        #expect(try #require(XMPPeople.regions(in: sidecar)).list.compactMap(\.name) == ["Carla"])
    }

    @Test func aCroppedPhotoGetsTheNamesButNoRegions() async throws {
        try makePhoto(named: "ausschnitt.jpg")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let id = try await photoId("ausschnitt.jpg")
        var settings = DevelopSettings()
        settings.crop = DevelopSettings.Crop(x: 0.2, y: 0, w: 0.8, h: 1)
        let cropped = settings
        try await catalog.dbPool.write { db in
            try Edit.save(db, assetId: id, settings: cropped)
            try People.adopt(
                db, assetId: id, faces: [NamedFace(name: "Anna", rect: CGRect(x: 0.5, y: 0.1, width: 0.1, height: 0.15))])
            try SidecarQueue.setEnabled(db, true)
        }

        _ = try await SidecarWriter(catalog: catalog).run()

        try checkCroppedSidecar()
    }

    private func checkCroppedSidecar() throws {
        let sidecar = try xmp(at: photos.appending(path: "ausschnitt.jpg.xmp"))
        #expect(strings("Iptc4xmpExt:PersonInImage", in: sidecar) == ["Anna"])
        #expect(XMPPeople.regions(in: sidecar) == nil)
    }

    // MARK: Import

    @Test func importReadsTitleDescriptionAndPeopleFromTheFileItself() async throws {
        let embedded = try foreignRegions(
            [(name: "Emil", type: "Face", rect: CGRect(x: 0.1, y: 0.2, width: 0.2, height: 0.3))], appliedTo: (600, 400))
        XMPPeople.setText("Geburtstag", at: "dc:title", in: embedded)
        XMPPeople.setText("Mit Kuchen", at: "dc:description", in: embedded)
        // Stored 600 × 400, shown turned a quarter counter-clockwise.
        try makePhoto(named: "xmp.jpg", orientation: 8, xmp: embedded)
        try makePhoto(
            named: "iptc.jpg",
            iptc: [kCGImagePropertyIPTCObjectName: "Hafen", kCGImagePropertyIPTCCaptionAbstract: "Boote am Abend"])

        _ = try await Importer(catalog: catalog).addFolder(photos)

        let (xmpId, iptcId) = (try await photoId("xmp.jpg"), try await photoId("iptc.jpg"))
        let (first, second, faces) = try await catalog.dbPool.read { db in
            (
                try PhotoDetail.fetch(db, assetId: xmpId), try PhotoDetail.fetch(db, assetId: iptcId),
                try NamedFace.fetch(db, assetId: xmpId)
            )
        }
        #expect(first?.title == "Geburtstag")
        #expect(first?.caption == "Mit Kuchen")
        #expect(second?.title == "Hafen")
        #expect(second?.caption == "Boote am Abend")
        #expect(faces.map(\.name) == ["Emil"])
        let emil = try #require(faces.first).rect
        #expect(close(emil, ExifOrientation.shown(CGRect(x: 0.1, y: 0.2, width: 0.2, height: 0.3), orientation: 8)))
    }

    // MARK: Export

    @Test func anExportCarriesTitleDescriptionKeywordsAndPeople() async throws {
        try makePhoto(named: "export.jpg")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let id = try await photoId("export.jpg")
        let anna = CGRect(x: 0.25, y: 0.2, width: 0.1, height: 0.15)
        try await catalog.dbPool.write { db in
            try Asset.setTitle(db, assetIds: [id], title: "Hafen")
            try Asset.setCaption(db, assetIds: [id], caption: "Boote am Abend")
            try Keyword.assign(db, paths: [["Orte", "Hamburg"]], to: [id])
            try People.adopt(db, assetId: id, faces: [NamedFace(name: "Anna", rect: anna)])
        }
        let folder = root.appending(path: "Export", directoryHint: .isDirectory)
        var options = ExportOptions()
        options.longEdge = 300

        for format in [ExportOptions.Format.jpeg, .heic, .tiff, .png, .dng] {
            options.format = format
            let result = try await Exporter(catalog: catalog).run(assetIds: [id], options: options, to: folder)
            let url = try #require(result.files.first)
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let metadata = try #require(CGImageSourceCopyMetadataAtIndex(source, 0, nil), "\(format)")
            #expect(value("dc:title", in: metadata) == "Hafen", "\(format)")
            #expect(value("dc:description", in: metadata) == "Boote am Abend", "\(format)")
            #expect(Set(strings("dc:subject", in: metadata)) == ["Orte", "Hamburg"], "\(format)")
            #expect(strings("lr:hierarchicalSubject", in: metadata) == ["Orte|Hamburg"], "\(format)")
            #expect(strings("Iptc4xmpExt:PersonInImage", in: metadata) == ["Anna"], "\(format)")
            // The exported picture is upright and 300 × 200.
            #expect(value("mwg-rs:Regions.mwg-rs:AppliedToDimensions.stDim:w", in: metadata) == "300", "\(format)")
            #expect(value("mwg-rs:Regions.mwg-rs:AppliedToDimensions.stDim:h", in: metadata) == "200", "\(format)")
            let region = try #require(XMPPeople.regions(in: metadata)?.list.first, "\(format)")
            #expect(close(region.rect, anna), "\(format)")
            if format == .jpeg || format == .tiff {
                let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
                let iptc = try #require(properties[kCGImagePropertyIPTCDictionary] as? [CFString: Any])
                #expect(iptc[kCGImagePropertyIPTCObjectName] as? String == "Hafen")
                #expect(iptc[kCGImagePropertyIPTCCaptionAbstract] as? String == "Boote am Abend")
            }
        }

        // Without people the names and regions stay home, the title goes along.
        options.format = .jpeg
        options.includesPeople = false
        let result = try await Exporter(catalog: catalog).run(assetIds: [id], options: options, to: folder)
        let file = try #require(result.files.first)
        let source = try #require(CGImageSourceCreateWithURL(file as CFURL, nil))
        let metadata = try #require(CGImageSourceCopyMetadataAtIndex(source, 0, nil))
        #expect(value("dc:title", in: metadata) == "Hafen")
        #expect(strings("Iptc4xmpExt:PersonInImage", in: metadata).isEmpty)
        #expect(XMPPeople.regions(in: metadata) == nil)
    }

    @Test func exportOptionsStoredByAnOlderVersionStillLoad() throws {
        let older = Data(
            """
            {"format":"heic","quality":0.7,"colorProfile":"displayP3","sharpening":30,"includesMetadata":true,
             "includesLocation":false,"nameTemplate":"{date}_{name}","watermark":"© H"}
            """.utf8)
        let options = try JSONDecoder().decode(ExportOptions.self, from: older)
        #expect(options.format == .heic)
        #expect(options.quality == 0.7)
        #expect(options.colorProfile == .displayP3)
        #expect(!options.includesLocation)
        #expect(options.includesPeople)
        #expect(options.pngDepth == .eight)
        #expect(options.nameTemplate == "{date}_{name}")
        #expect(options.watermark == "© H")
        #expect(!options.sharesPrivately)
        var draft = options
        draft.sharesPrivately = true
        let effective = draft.effective
        #expect(effective.format == .heic && effective.quality == 0.7)
        #expect(effective.colorProfile == .displayP3 && effective.sharpening == 30)
        #expect(!effective.includesMetadata && !effective.includesLocation && !effective.includesPeople)
        #expect(effective.nameTemplate == "{seq}" && effective.watermark.isEmpty)
        #expect(effective.effective == effective)
        var saved = try JSONDecoder().decode(ExportOptions.self, from: JSONEncoder().encode(draft))
        #expect(saved == draft)
        saved.sharesPrivately = false
        #expect(saved.effective == options)
        #expect(try JSONDecoder().decode(ExportOptions.self, from: JSONEncoder().encode(options)) == options)
    }
}
