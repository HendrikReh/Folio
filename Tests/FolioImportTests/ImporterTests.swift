import CoreGraphics
import Foundation
import GRDB
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FolioCatalog
@testable import FolioImport

private final class ImportDirectory: Sendable {
    let url: URL

    init() throws {
        let base = ProcessInfo.processInfo.environment["FOLIO_TEST_TMPDIR"]
            .map { URL(filePath: $0, directoryHint: .isDirectory) } ?? FileManager.default.temporaryDirectory
        url = base.appending(path: "folio-import-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}

@Suite struct ImporterTests {
    let photos: URL
    let catalog: Catalog
    private let directory: ImportDirectory
    var root: URL { directory.url }

    init() throws {
        let directory = try ImportDirectory()
        self.directory = directory
        photos = directory.url.appending(path: "Fotos/2016-08 Island", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
        catalog = try Catalog(url: directory.url.appending(path: "Test.folio", directoryHint: .isDirectory))
    }

    @Test func importsJPEGsWithMetadataAndThumbnails() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 09:00:00")
        try Data("keine Bilddatei".utf8).write(to: photos.appending(path: "notes.txt"))

        let result = try await Importer(catalog: catalog).addFolder(root.appending(path: "Fotos"))

        #expect(result.discovered == 2)
        #expect(result.imported == 2)
        #expect(result.failed == 0)

        let (grid, exif) = try await catalog.dbPool.read { db in
            (try GridPhoto.fetchGrid(db), try ExifRecord.fetchAll(db))
        }
        #expect(grid.map(\.fileName) == ["b.jpg", "a.jpg"])
        #expect(exif.allSatisfy { $0.cameraModel == "Canon EOS-1D X Mark II" && $0.iso == 400 })

        for item in grid {
            let thumbnail = catalog.previews.thumbnailURL(for: item.uuid)
            let source = try #require(CGImageSourceCreateWithURL(thumbnail as CFURL, nil))
            let props = try #require(
                CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
            )
            #expect(props[kCGImagePropertyPixelWidth] as? Int == 320)
        }
    }

    @Test func reimportSkipsUnchangedAndUpdatesChangedFiles() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        let importer = Importer(catalog: catalog)
        _ = try await importer.addFolder(photos)

        try makeJPEG(named: "b.jpg", date: "2016:08:15 11:00:00", width: 800)
        let second = try await importer.addFolder(photos)

        #expect(second.skipped == 1)
        #expect(second.updated == 1)
        #expect(second.imported == 0)
        let count = try await catalog.dbPool.read { db in try Asset.fetchCount(db) }
        #expect(count == 2)
    }

    @Test func importNamesFailuresInTheOrderOfTheFiles() async throws {
        let broken = Set((0..<12).map { "\($0).jpg" }.filter { !["2.jpg", "5.jpg"].contains($0) })
        for index in 0..<12 {
            let name = "\(index).jpg"
            if broken.contains(name) {
                // Of very different sizes, so that they do not fail one after the other.
                let bytes = Data(repeating: 7, count: (12 - index) * 200_000)
                try bytes.write(to: photos.appending(path: name))
            } else {
                try makeJPEG(named: name, date: "2016:08:14 10:00:00")
            }
        }
        let expected = try Scanner.scan(photos.standardizedFileURL).map(\.name).filter(broken.contains)

        let result = try await Importer(catalog: catalog).addFolder(photos)

        #expect(result.imported == 2)
        #expect(result.failed == 10)
        #expect(result.failures.count == 10)
        for (message, name) in zip(result.failures, expected) { #expect(message.contains(name), "\(message)") }
    }

    /// Wherever the import is when it is cancelled, the next one brings in the rest.
    @Test func aCancelledImportCanBeStartedAgain() async throws {
        for index in 0..<20 { try makeJPEG(named: "\(index).jpg", date: "2016:08:14 10:00:00") }
        var importer = Importer(catalog: catalog)
        importer.batchSize = 8
        let first = importer

        let run = Task {
            try await first.addFolder(photos) { progress in
                // The first batch is in the catalog.
                if progress.imported > 0 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        await #expect(throws: CancellationError.self) { try await run.value }
        #expect(try await catalog.dbPool.read { db in try Asset.fetchCount(db) } == 8)

        let second = try await first.addFolder(photos)
        #expect(second.skipped == 8)
        #expect(second.imported == 12)
    }

    @Test func storesFolderRelativeToVolume() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let summaries = try await catalog.dbPool.read(FolderSummary.fetchSummaries)
        #expect(summaries.count == 1)
        #expect(summaries.first?.displayName == "2016-08 Island")
        #expect(summaries.first?.path.hasPrefix("/") == false)
    }

    @Test func ignoresCatalogPackageInsideImportedFolder() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        let inside = try Catalog(url: photos.appending(path: "Innen.folio", directoryHint: .isDirectory))
        let importer = Importer(catalog: inside)
        _ = try await importer.addFolder(photos)
        let second = try await importer.addFolder(photos)

        #expect(second.discovered == 1)
        #expect(second.skipped == 1)
        let count = try await inside.dbPool.read { db in try Asset.fetchCount(db) }
        #expect(count == 1)
    }

    @Test func readsKeywordsFromTheFileAndItsSidecar() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00", keywords: ["Island", "Wasserfall"])
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        try makeJPEG(named: "c.jpg", date: "2016:08:14 12:00:00")
        try sidecar(["Nordlicht", "island"]).write(to: photos.appending(path: "b.jpg.xmp"))
        // `c.xmp` would belong to a RAW named c, not to the JPEG.
        try sidecar(["Falsch"]).write(to: photos.appending(path: "c.xmp"))
        try Data("kein XMP".utf8).write(to: photos.appending(path: "c.jpg.xmp"))

        let importer = Importer(catalog: catalog)
        let result = try await importer.addFolder(photos)
        #expect(result.imported == 3)
        #expect(result.failed == 0)

        #expect(try await keywords(of: "a.jpg") == ["Island", "Wasserfall"])
        #expect(try await keywords(of: "b.jpg") == ["Island", "Nordlicht"])
        #expect(try await keywords(of: "c.jpg") == [])
        let all = try await catalog.dbPool.read(KeywordSummary.fetchSummaries)
        #expect(all.map(\.name) == ["Island", "Nordlicht", "Wasserfall"])
        #expect(all.map(\.photoCount) == [2, 1, 1])

        // Reading a file again adds what is new and keeps what the user assigned.
        let id = try await catalog.dbPool.read { db in
            try #require(try GridPhoto.fetchGrid(db).first { $0.fileName == "a.jpg" }).id
        }
        try await catalog.dbPool.write { db in try Keyword.assign(db, names: ["Eigenes"], to: [id]) }
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00", width: 800, keywords: ["Gletscher"])
        let second = try await importer.addFolder(photos)
        #expect(second.updated == 1)
        #expect(try await keywords(of: "a.jpg") == ["Eigenes", "Gletscher", "Island", "Wasserfall"])
    }

    @Test func everyPhotoReadGetsTheKeywordsOfTheImport() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00", keywords: ["island", "Gletscher"])
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        try Data("keine Bilddatei".utf8).write(to: photos.appending(path: "c.jpg"))
        var importer = Importer(catalog: catalog)
        // One photo a batch: a later batch gets them like the first.
        importer.batchSize = 1
        importer.keywords = Keyword.splitPaths("Orte > Island, Familie")
        let result = try await importer.addFolder(photos)
        #expect(result.imported == 2 && result.failed == 1)

        // What was typed decides the spelling and the place in the tree, not the file.
        #expect(try await keywords(of: "a.jpg") == ["Familie", "Gletscher", "Island"])
        #expect(try await keywords(of: "b.jpg") == ["Familie", "Island"])
        let tree = KeywordTree(try await catalog.dbPool.read(KeywordSummary.fetchSummaries))
        let iceland = try #require(tree.summaries.first { $0.name == "Island" })
        #expect(tree.path(of: iceland.id) == ["Orte", "Island"])

        // The next import has its own. A photo that is skipped keeps what it has, one whose
        // file changed is read again and gets them.
        importer.keywords = [["Reise"]]
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00", width: 800)
        try makeJPEG(named: "d.jpg", date: "2016:08:14 12:00:00")
        let second = try await importer.addFolder(photos)
        #expect(second.imported == 1 && second.updated == 1 && second.skipped == 1)
        #expect(try await keywords(of: "a.jpg") == ["Familie", "Gletscher", "Island"])
        #expect(try await keywords(of: "b.jpg") == ["Familie", "Island", "Reise"])
        #expect(try await keywords(of: "d.jpg") == ["Reise"])
    }

    @Test func anImportThatReadsNothingMakesNoKeywords() async throws {
        try Data("keine Bilddatei".utf8).write(to: photos.appending(path: "a.jpg"))
        var importer = Importer(catalog: catalog)
        importer.keywords = [["Orte", "Island"]]
        #expect(try await importer.addFolder(photos).failed == 1)
        #expect(try await catalog.dbPool.read(KeywordSummary.fetchSummaries).isEmpty)
    }

    @Test func readsLightroomsKeywordTreeFromASidecar() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00", keywords: ["Island"])
        // As Lightroom writes it: every name in the plain list, the paths beside it.
        try Data(
            """
            <x:xmpmeta xmlns:x="adobe:ns:meta/">
             <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
              <rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/"
                xmlns:lr="http://ns.adobe.com/lightroom/1.0/">
               <dc:subject><rdf:Bag><rdf:li>Tiere</rdf:li><rdf:li>Vögel</rdf:li><rdf:li>Adler</rdf:li></rdf:Bag></dc:subject>
               <lr:hierarchicalSubject><rdf:Bag><rdf:li>Tiere|Vögel|Adler</rdf:li></rdf:Bag></lr:hierarchicalSubject>
              </rdf:Description>
             </rdf:RDF>
            </x:xmpmeta>
            """.utf8
        ).write(to: photos.appending(path: "a.jpg.xmp"))

        _ = try await Importer(catalog: catalog).addFolder(photos)
        #expect(try await keywords(of: "a.jpg") == ["Adler", "Island"])
        let tree = KeywordTree(try await catalog.dbPool.read(KeywordSummary.fetchSummaries))
        let eagle = try #require(tree.summaries.first { $0.name == "Adler" })
        #expect(tree.path(of: eagle.id) == ["Tiere", "Vögel", "Adler"])
    }

    @Test func sidecarWithoutExtensionBelongsToTheRAW() throws {
        let raw = photos.appending(path: "IMG_0001.CR2")
        let jpeg = photos.appending(path: "IMG_0001.JPG")
        #expect(Sidecar.url(for: raw) == nil)
        try sidecar(["Island"]).write(to: photos.appending(path: "IMG_0001.xmp"))

        #expect(Sidecar.url(for: raw)?.lastPathComponent.lowercased() == "img_0001.xmp")
        #expect(Sidecar.keywords(for: raw) == ["Island"])
        #expect(Sidecar.url(for: jpeg) == nil)
    }

    private func keywords(of name: String) async throws -> [String] {
        try await catalog.dbPool.read { db in
            let photo = try #require(try GridPhoto.fetchGrid(db).first { $0.fileName == name })
            return try #require(try PhotoDetail.fetch(db, assetId: photo.id)).keywords
        }
    }

    /// An XMP sidecar the way Lightroom writes it, reduced to the keywords.
    func sidecar(_ keywords: [String]) -> Data {
        let items = keywords.map { "<rdf:li>\($0)</rdf:li>" }.joined()
        return Data(
            """
            <x:xmpmeta xmlns:x="adobe:ns:meta/" x:xmptk="Adobe XMP Core 7.0">
             <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
              <rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/"
                xmlns:xmp="http://ns.adobe.com/xap/1.0/" xmp:Rating="3">
               <dc:subject><rdf:Bag>\(items)</rdf:Bag></dc:subject>
              </rdf:Description>
             </rdf:RDF>
            </x:xmpmeta>
            """.utf8
        )
    }

    func makeJPEG(
        named name: String, date: String, width: Int = 640, keywords: [String] = [], software: String? = nil
    ) throws {
        let height = width * 2 / 3
        let context = try #require(
            CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        context.setFillColor(CGColor(red: 0.2, green: 0.45, blue: 0.7, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())

        let url = photos.appending(path: name)
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        )
        var tiff = [
            kCGImagePropertyTIFFMake: "Canon",
            kCGImagePropertyTIFFModel: "Canon EOS-1D X Mark II",
        ]
        tiff[kCGImagePropertyTIFFSoftware] = software
        var properties: [CFString: Any] = [
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: date,
                kCGImagePropertyExifISOSpeedRatings: [400],
            ],
            kCGImagePropertyTIFFDictionary: tiff,
        ]
        if !keywords.isEmpty {
            properties[kCGImagePropertyIPTCDictionary] = [kCGImagePropertyIPTCKeywords: keywords]
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
    }
}
