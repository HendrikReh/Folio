import CoreGraphics
import FolioCore
import Foundation
import GRDB
import ImageIO
import Synchronization
import Testing
import UniformTypeIdentifiers

@testable import FolioCatalog
@testable import FolioImport

/// Opening developed photos in an image editor and following what it saves. No app is
/// started: the tests play the editor and write over the TIFF themselves.
extension ImporterTests {
    /// The files the sender would have opened, one list per launch.
    private final class Opened: Sendable {
        private let stored = Mutex<[[URL]]>([])
        func add(_ files: [URL]) { stored.withLock { $0.append(files) } }
        var all: [[URL]] { stored.withLock { $0 } }
        var names: [[String]] { all.map { $0.map(\.lastPathComponent) } }
    }

    private func editor(_ kind: ExternalDeveloper.OutputKind = .besideOriginal, path: String = "") async throws -> Int64 {
        try await insert(
            ExternalDeveloper(
                name: "Affinity", appPath: "/nowhere/Affinity.app", input: .developed, outputKind: kind, outputPath: path))
    }

    private func insert(_ developer: ExternalDeveloper) async throws -> Int64 {
        try await catalog.dbPool.write { db in
            var developer = developer
            try developer.insert(db)
            return try #require(developer.id)
        }
    }

    private func sender(_ opened: Opened, isInstalled: Bool = true, connected: Bool = true) -> ExternalSender {
        ExternalSender(
            catalog: catalog, launch: { _, files in opened.add(files) }, isInstalled: { _ in isInstalled },
            volumeRoot: { connected ? VolumeLocator.rootURL(forVolumeUUID: $0) : nil })
    }

    private func tracker(at time: Date = .now.addingTimeInterval(3_600)) -> EditedCopyTracker {
        EditedCopyTracker(catalog: catalog, now: { time })
    }

    private func grid(collapsed: Bool = false) async throws -> [GridPhoto] {
        try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db, collapsingStacks: collapsed) }
    }

    private func detail(_ assetId: Int64) async throws -> PhotoDetail {
        try #require(try await catalog.dbPool.read { db in try PhotoDetail.fetch(db, assetId: assetId) })
    }

    /// Saves another picture into the file, as Affinity does: with keywords and rating as
    /// Folio had written them, and the file name for a title. Unlike Affinity it drops what
    /// the camera had noted.
    private func saveInEditor(_ url: URL, gray: Double, keywords: [String] = [], at time: Date = .now) throws {
        let (width, height) = (640, 426)
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: gray, green: gray, blue: gray, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.tiff.identifier as CFString, 1, nil))
        let properties: [CFString: Any] = [
            kCGImagePropertyIPTCDictionary: [
                kCGImagePropertyIPTCObjectName: url.deletingPathExtension().lastPathComponent,
                kCGImagePropertyIPTCKeywords: keywords, kCGImagePropertyIPTCStarRating: 4,
            ],
        ]
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), properties as CFDictionary)
        try #require(CGImageDestinationFinalize(destination))
        try FileManager.default.setAttributes([.modificationDate: time], ofItemAtPath: url.path)
    }

    // MARK: Opening

    @Test func aDevelopedPhotoOpensAsATiffStackedOnIt() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let source = try await assetId(named: "a.jpg")
        let original = try Data(contentsOf: photos.appending(path: "a.jpg"))
        try await catalog.dbPool.write { db in
            var settings = DevelopSettings()
            settings.tone.exposure = 1
            try Edit.save(db, assetId: source, settings: settings)
            try Asset.setRating(db, assetIds: [source], rating: 4)
            try Asset.setTitle(db, assetIds: [source], title: "Küste")
            try Keyword.assign(db, names: ["Island"], to: [source])
            try db.execute(sql: "UPDATE asset SET colorLabel = 3 WHERE id = ?", arguments: [source])
        }
        let editorId = try await editor()
        let opened = Opened()
        // The app hears of the copy while it is not stacked yet: right after that the grid
        // with closed stacks loses the photo it was made from.
        let catalog = catalog
        let stackedWhenReported = Mutex<[Bool]>([])

        let result = try await sender(opened).send(assetIds: [source], developerId: editorId) { progress in
            guard let copy = progress.copies[source] else { return }
            let isStacked = try? await catalog.dbPool.read { db in
                try Bool.fetchOne(db, sql: "SELECT stackId IS NOT NULL FROM asset WHERE id = ?", arguments: [copy])
            }
            stackedWhenReported.withLock { $0.append(isStacked ?? true) }
        }

        #expect(opened.names == [["a-Edit.tif"]])
        #expect(result.sent == 1 && result.done == 1 && result.failures.isEmpty)
        #expect(result.summary == L10n.text("1 Foto in Affinity geöffnet", en: "1 photo opened in Affinity"))
        #expect(stackedWhenReported.withLock { $0 } == [false, true])
        #expect(try Data(contentsOf: photos.appending(path: "a.jpg")) == original)
        let file = try #require(opened.all.first?.first)
        let found = try properties(of: file)
        #expect(found[kCGImagePropertyDepth] as? Int == 16)
        #expect(found[kCGImagePropertyProfileName] as? String == "Display P3")
        #expect(try brightness(of: file) > brightness(of: photos.appending(path: "a.jpg")) + 20)

        let shown = try await grid(collapsed: true)
        #expect(shown.map(\.fileName) == ["a-Edit.tif"])
        let copy = try #require(shown.first)
        #expect(copy.id == result.copies[source])
        #expect(copy.stackCount == 2 && copy.rating == 4 && copy.colorLabel.rawValue == 3)
        // The exposure is in the picture. A second time would be one too many.
        #expect(!copy.isEdited)
        let about = try await detail(copy.id)
        #expect(about.originalName == "a.jpg" && about.title == "Küste" && about.keywords == ["Island"])
        // Nothing is awaited: the copy is followed instead.
        #expect(try await catalog.dbPool.read(HandoffSummary.fetch) == HandoffSummary())
    }

    @Test func anEditedCopyOpensItselfAgain() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let source = try await assetId(named: "a.jpg")
        let editorId = try await editor(.subfolder, path: "Affinity")
        let opened = Opened()
        let first = try await sender(opened).send(assetIds: [source], developerId: editorId)
        let copy = try #require(first.copies[source])

        let plan = try await sender(opened).plan(assetIds: [copy, source, copy], developerId: editorId)
        #expect(plan.items.map(\.action) == [.reopenTIFF, .createTIFF])
        #expect(plan.newCopies == 1 && plan.available == 2)
        #expect(opened.names == [["a-Edit.tif"]])

        // The file with the editor's layers opens, not a new picture of it.
        let again = try await sender(opened).send(assetIds: [copy], developerId: editorId)
        #expect(again.copies.isEmpty && again.sent == 1)
        // The photo itself makes another copy and leaves the first one alone.
        _ = try await sender(opened).send(assetIds: [source], developerId: editorId)

        #expect(opened.names == [["a-Edit.tif"], ["a-Edit.tif"], ["a-Edit-2.tif"]])
        #expect(opened.all.allSatisfy { $0[0].deletingLastPathComponent().lastPathComponent == "Affinity" })
        #expect(try await grid(collapsed: true).map(\.fileName) == ["a-Edit-2.tif"])

        // A RAW developer gets the photo everything started from.
        let developerId = try await insert(ExternalDeveloper(name: "PureRAW", appPath: "/nowhere/PureRAW.app"))
        let originals = try await sender(opened).plan(assetIds: [copy, source], developerId: developerId)
        #expect(originals.items.map(\.assetId) == [source])
        _ = try await sender(opened).send(assetIds: [copy], developerId: developerId)
        #expect(opened.names.last == ["a.jpg"])
    }

    @Test func aNameTheCatalogStillHasIsNotUsedAgain() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let source = try await assetId(named: "a.jpg")
        let editorId = try await editor()
        let opened = Opened()
        _ = try await sender(opened).send(assetIds: [source], developerId: editorId)
        // Deleted in the Finder: the photo is still in the catalog, perhaps with settings.
        try FileManager.default.removeItem(at: photos.appending(path: "a-Edit.tif"))

        _ = try await sender(opened).send(assetIds: [source], developerId: editorId)

        #expect(opened.names.last == ["a-Edit-2.tif"])
        #expect(try await grid().count == 3)
    }

    @Test func nothingIsLeftBehindIfNoCopyCanBeMade() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let source = try await assetId(named: "a.jpg")
        let opened = Opened()
        let missing = root.appending(path: "Nicht da").path
        let nowhere = try await editor(.fixedFolder, path: missing)

        let result = try await sender(opened).send(assetIds: [source], developerId: nowhere)
        #expect(result.sent == 0 && result.failed == 1)
        #expect(result.failures.first?.contains(missing) == true, "\(result.failures)")
        #expect(!FileManager.default.fileExists(atPath: missing))

        let beside = try await editor()
        await #expect(throws: ExternalError.self) {
            try await sender(opened, isInstalled: false).send(assetIds: [source], developerId: beside)
        }
        let offline = try await sender(opened, connected: false).send(assetIds: [source], developerId: beside)
        #expect(offline.unreachable == ["a.jpg"] && offline.sent == 0)

        #expect(opened.all.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: photos.path) == ["a.jpg"])
        #expect(try await grid().count == 1)
    }

    // MARK: Following

    @Test func everySaveShowsHoweverMuchLater() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let editorId = try await editor()
        let opened = Opened()
        let sent = try await sender(opened).send(assetIds: [try await assetId(named: "a.jpg")], developerId: editorId)
        let copy = try #require(sent.copies.values.first)
        let file = try #require(opened.all.first?.first)
        let before = try await detail(copy)
        let thumbnail = catalog.previews.thumbnailURL(for: before.uuid)
        #expect(try await tracker().refresh() == EditedCopyResult())
        #expect(try await tracker().folders().map(\.lastPathComponent) == ["2016-08 Island"])

        for gray in [0.9, 0.1] {
            let standard = catalog.previews.url(for: before.uuid, level: .standard)
            try FileManager.default.createDirectory(at: standard.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("old".utf8).write(to: standard)
            let time = Date(timeIntervalSince1970: 1_900_000_000 + gray * 1_000)
            try saveInEditor(file, gray: gray, at: time)
            // Perhaps still being written, then complete three months later.
            #expect(try await tracker(at: time.addingTimeInterval(1)).refresh().young == 1)
            let result = try await tracker(at: time.addingTimeInterval(90 * 86_400)).refresh()

            #expect(result.assetIds == [copy] && result.young == 0 && result.failed == 0)
            #expect(result.summary.contains("a-Edit.tif"))
            #expect(abs(try brightness(of: thumbnail) - gray * 255) < 12)
            #expect(!FileManager.default.fileExists(atPath: standard.path))
        }

        let after = try await detail(copy)
        #expect(after.fileStamp != before.fileStamp)
        #expect(after.originalName == "a.jpg" && after.stackCount == 2)
        #expect(try await tracker().refresh() == EditedCopyResult())
    }

    @Test func aSaveBringsInThePictureOnly() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00", keywords: ["Island"])
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let source = try await assetId(named: "a.jpg")
        try await catalog.dbPool.write { db in try Asset.setRating(db, assetIds: [source], rating: 4) }
        let editorId = try await editor()
        let sent = try await sender(Opened()).send(assetIds: [source], developerId: editorId)
        let copy = try #require(sent.copies[source])
        // Taken back in Folio while the file still says otherwise.
        try await catalog.dbPool.write { db in
            try Asset.setRating(db, assetIds: [copy], rating: 0)
            try db.execute(sql: "DELETE FROM assetKeyword WHERE assetId = ?", arguments: [copy])
        }

        let file = photos.appending(path: "a-Edit.tif")
        try saveInEditor(file, gray: 0.8, keywords: ["Island"], at: .now.addingTimeInterval(-600))
        #expect(try await tracker().refresh().updated == 1)
        try saveInEditor(file, gray: 0.55, keywords: ["Island"], at: .now.addingTimeInterval(-300))
        // Reading the whole folder again comes to the same, except for the keywords the user
        // types for that import.
        var importer = Importer(catalog: catalog)
        importer.keywords = [["Reise"]]
        #expect(try await importer.addFolder(photos).updated == 1)

        let about = try await detail(copy)
        #expect(about.title == nil && about.keywords == ["Reise"])
        #expect(about.width == 640 && about.height == 426)
        // The editor may drop what the camera wrote; the date and the camera stay all the same.
        #expect(about.captureTime == (try await detail(source)).captureTime)
        #expect(about.cameraModel == "Canon EOS-1D X Mark II")
        #expect(try await photo("a-Edit.tif").rating == 0)
    }

    @Test func filesThatCannotBeReadWaitAndMissingOnesAreLeftAlone() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let editorId = try await editor()
        _ = try await sender(Opened()).send(assetIds: [try await assetId(named: "a.jpg")], developerId: editorId)
        let file = photos.appending(path: "a-Edit.tif")

        // Half a file for a moment, or for good.
        try Data("II*".utf8).write(to: file)
        let soon = try await tracker(at: .now.addingTimeInterval(10)).refresh()
        #expect(soon.young == 1 && soon.failed == 0)
        let late = try await tracker(at: .now.addingTimeInterval(600)).refresh()
        #expect(late.young == 0 && late.failed == 1)
        #expect(late.failures.first?.contains("a-Edit.tif") == true, "\(late.failures)")

        let away = EditedCopyTracker(catalog: catalog, volumeRoot: { _ in nil })
        #expect(try await away.refresh() == EditedCopyResult())
        #expect(try await away.folders().isEmpty)
        try FileManager.default.removeItem(at: file)
        #expect(try await tracker().refresh() == EditedCopyResult())
        #expect(try await grid().count == 2)
    }

    /// PureRAW writes beside the originals too, and a RAW is out at it.
    @Test func aSavedCopyIsNoResultOfARawDeveloper() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let source = try await assetId(named: "a.jpg")
        let beside = try await insert(
            ExternalDeveloper(name: "PureRAW", appPath: "/nowhere/PureRAW.app", outputKind: .besideOriginal, outputPath: ""))
        let editorId = try await editor(.subfolder, path: "DxO")
        _ = try await insert(ExternalDeveloper(name: "Other", appPath: "/nowhere/Other.app", outputPath: "DxO"))
        let besideEditor = try await editor()
        _ = try await sender(Opened()).send(assetIds: [source], developerId: beside)
        for id in [editorId, besideEditor] {
            _ = try await sender(Opened()).send(assetIds: [source], developerId: id)
        }
        for path in ["DxO/a-Edit.tif", "a-Edit.tif"] { try saveInEditor(photos.appending(path: path), gray: 0.8) }

        let collector = ExternalCollector(catalog: catalog, now: { Date.now.addingTimeInterval(3_600) })
        #expect(try await collector.collect().collected == 0)
        let all = try await collector.collectAll()
        #expect(all.collected == 0 && all.unmatched == 0)
    }

    // MARK: Known apps

    @Test func affinityIsEnteredOnceAndGetsDevelopedPhotos() async throws {
        let apps = root.appending(path: "Programme", directoryHint: .isDirectory)
        func install(_ name: String, _ identifier: String) throws {
            let contents = apps.appending(path: "\(name).app/Contents", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            let info = try PropertyListSerialization.data(
                fromPropertyList: ["CFBundleIdentifier": identifier], format: .xml, options: 0)
            try info.write(to: contents.appending(path: "Info.plist"))
        }
        #expect(ImageEditor.detectAffinity(applicationFolders: [apps]) == nil)
        try install("Affinity Photo 2", "com.seriflabs.affinityphoto2")
        #expect(ImageEditor.detectAffinity(applicationFolders: [apps])?.name == "Affinity Photo 2")
        try install("Affinity", "com.canva.affinity")
        let found = try #require(ImageEditor.detectAffinity(applicationFolders: [apps]))
        #expect(found.name == "Affinity" && found.input == .developed && found.outputKind == .besideOriginal)
        // Any other app gets originals, as before.
        try install("RawTherapee", "com.rawtherapee.RawTherapee")
        #expect(ImageEditor.developer(forAppAt: apps.appending(path: "RawTherapee.app")).input == .original)

        // Beside PureRAW, but not if the user has set it up already, and only once.
        _ = try await insert(ExternalDeveloper(name: "PureRAW", appPath: "/nowhere/PureRAW.app"))
        #expect(try await ImageEditor.registerIfNeeded(in: catalog) { found }?.id != nil)
        try await catalog.dbPool.write { db in _ = try ExternalDeveloper.find(db, named: "Affinity")?.delete(db) }
        #expect(try await ImageEditor.registerIfNeeded(in: catalog) { found } == nil)

        let other = try Catalog(url: root.appending(path: "Other.folio", directoryHint: .isDirectory))
        try await other.dbPool.write { db in
            var own = ExternalDeveloper(name: "Mein Affinity", appPath: found.appPath)
            try own.insert(db)
        }
        #expect(try await ImageEditor.registerIfNeeded(in: other) { found } == nil)
        #expect(try await other.dbPool.read(ExternalDeveloper.fetchAll).map(\.name) == ["Mein Affinity"])
    }
}
