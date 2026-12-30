import AppKit
import FolioCatalog
import FolioCore
import FolioImport
import GRDB
import Synchronization
import Testing
import UniformTypeIdentifiers

@testable import Folio

/// An image editor beside the window: the photo handed to it, and what it saves. No app is
/// started: the tests write over the TIFF themselves.
@Suite(.serialized) @MainActor struct EditorTests {
    let root: URL
    let photos: URL
    let catalog: Catalog
    let editor: ExternalDeveloper
    private let opened = Opened()

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "folio-editor-\(UUID().uuidString)")
        photos = root.appending(path: "Photos", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
        catalog = try Catalog(url: root.appending(path: "Test.folio"))
        editor = try catalog.dbPool.write { db in
            var editor = ExternalDeveloper(
                name: "Affinity", appPath: "/nowhere/Affinity.app", input: .developed, outputKind: .besideOriginal,
                outputPath: "")
            try editor.insert(db)
            return editor
        }
    }

    private func sender() -> ExternalSender {
        ExternalSender(
            catalog: catalog, launch: { [opened] _, files in opened.add(files) }, isInstalled: { _ in true })
    }

    private func openModel() -> AppModel {
        let model = AppModel(catalog: catalog)
        let sender = sender()
        model.makeSender = { _ in sender }
        model.observeCatalog()
        return model
    }

    private func write(_ name: String, gray: CGFloat, at time: Date = .now) throws {
        let url = photos.appending(path: name)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(
            CGContext(
                data: nil, width: 400, height: 300, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: gray, green: gray, blue: gray, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
        let type: UTType = url.pathExtension == "tif" ? .tiff : .jpeg
        let target = try #require(CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(target, try #require(context.makeImage()), nil)
        try #require(CGImageDestinationFinalize(target))
        try FileManager.default.setAttributes([.modificationDate: time], ofItemAtPath: url.path)
    }

    /// The mean red of a picture in sRGB, 0 to 1, whatever profile it has.
    private func level(_ image: CGImage?) -> CGFloat {
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let image, let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return -1 }
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return CGFloat(pixel[0]) / 255
    }

    /// The window goes on with the copy, and every save shows by itself wherever it is open.
    @Test func theCopyTakesThePlaceOfItsPhotoAndEverySaveShows() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        for name in ["a.jpg", "b.jpg"] { try write(name, gray: 0.4, at: .now.addingTimeInterval(-900)) }
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let model = openModel()
        try await waitUntil { model.library.isCurrent && model.items.count == 2 && model.developers.count == 1 }
        let source = try #require(model.items.first { $0.fileName == "a.jpg" })
        model.select([source.id], clicked: source.id)
        model.setViewMode(.develop)
        let develop = model.develop
        try await waitUntil { develop.assetId == source.id && develop.picture != nil }

        // A change made a moment ago is on the copy, though it is still being saved.
        model.enqueueWrite { try await Task.sleep(for: .milliseconds(500)) }
        develop.apply("Exposure") { $0.tone.exposure = 1 }
        model.sendTargets(to: editor)
        #expect(!model.canSend(to: editor))
        try await waitUntil(state: model.editing.note?.text ?? "") { !model.editing.running }
        try await waitUntil { model.items.map(\.fileName) == ["a-Edit.tif", "b.jpg"] }
        #expect(opened.names == ["a-Edit.tif"])
        let copy = try #require(model.items.first)
        #expect(model.focusedID == copy.id && model.selectedIDs == [copy.id] && model.viewMode == .develop)
        #expect(model.canSend(to: editor))
        try await waitUntil { develop.assetId == copy.id && develop.picture != nil }
        #expect(develop.settings == DevelopSettings())
        model.setViewMode(.loupe)

        let view = LoupeNSView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        let layer = try #require(view.subviews.compactMap { $0 as? NSScrollView }.first?.documentView?.layer)
        func shown() -> CGFloat {
            view.show(photo: copy, detail: model.focusedDetail, previews: catalog.previews)
            guard let contents = layer.contents else { return -1 }
            return level((contents as! CGImage))
        }
        try await waitUntil(state: "\(shown())") { shown() > 0.5 && shown() < 0.7 }

        try write("a-Edit.tif", gray: 0.9)
        try await waitUntil(state: "\(shown())") { shown() > 0.8 }
        try await waitUntil { model.editing.note?.text.contains("a-Edit.tif") == true }

        model.setViewMode(.develop)
        try await waitUntil { develop.assetId == copy.id && self.level(develop.picture) > 0.8 }
        develop.apply("Exposure") { $0.tone.exposure = -0.5 }
        let settings = develop.settings
        try write("a-Edit.tif", gray: 0.2)
        try await waitUntil(state: "\(level(develop.picture))") { self.level(develop.picture) < 0.25 }
        #expect(develop.assetId == copy.id && develop.settings == settings)
        #expect(model.errorMessage == nil)
    }

    @Test func whatWasSavedWhileFolioWasClosedShowsAtTheNextStart() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write("a.jpg", gray: 0.4)
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let source = try #require(try await catalog.dbPool.read { db in try GridPhoto.fetchIds(db) }.first)
        _ = try await sender().send(assetIds: [source], developerId: try #require(editor.id))
        try write("a-Edit.tif", gray: 0.9, at: .now.addingTimeInterval(-40 * 86_400))

        let model = openModel()

        try await waitUntil { model.editing.note?.text.contains("a-Edit.tif") == true }
        let copy = try #require(model.items.first { $0.fileName == "a-Edit.tif" })
        let image = await ThumbnailLoader.shared.image(for: catalog.previews.thumbnailURL(for: copy.uuid), stamp: nil)
        #expect(level(image?.cgImage(forProposedRect: nil, context: nil, hints: nil)) > 0.8)
    }

    /// Twelve windows with a hundred megabytes each are no accident to make by a slip.
    @Test func manyPhotosAskBeforeTheyOpenInAnEditor() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        for index in 10..<21 { try write("\(index).jpg", gray: 0.4) }
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let model = openModel()
        try await waitUntil { model.library.isCurrent && model.items.count == 11 }
        model.select(Set(model.items.map(\.id)), clicked: nil)

        model.sendTargets(to: editor)

        try await waitUntil { model.handoffPendingConfirmation != nil }
        #expect(model.handoffPendingConfirmation?.newCopies == 11)
        #expect(model.handoffPendingConfirmation?.assetIds.count == 11)
        #expect(!model.editing.running && model.editing.note == nil)
        #expect(opened.names.isEmpty)
    }

    @Test func aBusyFolderDoesNotPutTheLookOff() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let follower = EditedCopyFollower()
        var looks = 0
        follower.look = {
            looks += 1
            // Something changes while the first look is under way.
            if looks == 1 { follower.schedule() }
            return 0
        }
        let start = ContinuousClock.now
        while looks == 0, ContinuousClock.now < start + .seconds(60) {
            follower.schedule(after: .milliseconds(100))
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(looks == 1)
        try await waitUntil { looks == 2 }
    }
}

/// The files the sender would have opened.
private final class Opened: Sendable {
    private let stored = Mutex<[URL]>([])
    func add(_ files: [URL]) { stored.withLock { $0 += files } }
    var names: [String] { stored.withLock { $0.map(\.lastPathComponent) } }
}
