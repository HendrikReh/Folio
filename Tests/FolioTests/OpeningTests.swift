import AppKit
import FolioCatalog
import FolioImport
import Foundation
import GRDB
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import Folio

/// Photos opened with Folio, as from the Finder or DxO PureRAW.
@Suite(.serialized) @MainActor struct OpeningTests {
    let root: URL
    let photos: URL
    let domain = "folio-tests-\(UUID().uuidString)"
    let place: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "folio-opening-\(UUID().uuidString)")
        photos = root.appending(path: "Photos", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: photos.appending(path: "DxO"), withIntermediateDirectories: true)
        place = root.appending(path: "Test.folio", directoryHint: .isDirectory)
        try Catalog.create(at: place)
        try CatalogTrust(directory: root.appending(path: "Trust")).trust(place)
    }

    private func clean() {
        UserDefaults(suiteName: domain)?.removePersistentDomain(forName: domain)
        try? FileManager.default.removeItem(at: root)
    }

    private func model() throws -> AppModel {
        AppModel(history: CatalogHistory(
            environment: ["FOLIO_SHARED": root.appending(path: "Shared.sqlite").path],
            defaults: try #require(UserDefaults(suiteName: domain)), defaultURL: place,
            trust: CatalogTrust(directory: root.appending(path: "Trust"))))
    }

    @discardableResult
    private func write(_ name: String, minute: Int, by software: String? = nil) throws -> URL {
        let url = photos.appending(path: name)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(
            CGContext(
                data: nil, width: 60, height: 40, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let target = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        var properties: [CFString: Any] = [
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: String(format: "2016:08:14 10:%02d:00", minute)
            ]
        ]
        if let software {
            // Without a camera ImageIO leaves the program out.
            properties[kCGImagePropertyTIFFDictionary] = [
                kCGImagePropertyTIFFMake: "Canon", kCGImagePropertyTIFFSoftware: software,
            ]
        }
        CGImageDestinationAddImage(target, try #require(context.makeImage()), properties as CFDictionary)
        try #require(CGImageDestinationFinalize(target))
        return url
    }

    private func names(_ model: AppModel) -> [String] { model.items.map(\.fileName) }

    private func selected(_ model: AppModel) -> [String] {
        model.items.filter { model.selectedIDs.contains($0.id) }.map(\.fileName)
    }

    @Test func photosOpenedAtLaunchComeInOnceTheCatalogIsOpen() async throws {
        defer { clean() }
        let model = try model()
        let raw = try write("a.cr2", minute: 0)
        try write("b.cr2", minute: 1)
        let result = try write("DxO/a-DxO.jpg", minute: 0, by: "DxO PureRAW 4")

        model.open([result])
        #expect(!model.isImporting)
        await model.openCatalog()
        try await waitUntil { selected(model) == ["a-DxO.jpg"] }
        #expect(model.scopeTitle == "DxO")
        #expect(model.focusedPhoto?.fileName == "a-DxO.jpg")

        // Handed over one after the other: the second waits for the first.
        model.searchText = "nothing has this name"
        model.filter.minimumRating = 5
        model.setViewMode(.map)
        model.open([raw])
        #expect(model.isImporting)
        model.open([photos.appending(path: "b.cr2")])
        try await waitUntil(state: "\(names(model))") { selected(model) == ["b.cr2"] }
        #expect(model.scopeTitle == "Photos" && model.viewMode == .grid && model.filter.minimumRating == 0)
        #expect(names(model) == ["a.cr2", "b.cr2"])
        #expect(model.items.first?.stackCount == 2)
        #expect(model.errorMessage == nil)
    }

    @Test func aPhotoUnderItsResultIsStoodForByTheResult() async throws {
        defer { clean() }
        let raw = try write("a.cr2", minute: 0)
        let result = try write("a-DxO.jpg", minute: 0, by: "DxO PureRAW 4")
        let other = try write("b.jpg", minute: 1)
        let model = try model()
        await model.openCatalog()

        model.open([raw, result, other])
        try await waitUntil { !model.isImporting && selected(model).count == 2 }
        #expect(selected(model) == (model.stacksExpanded ? ["a-DxO.jpg", "a.cr2", "b.jpg"] : ["a-DxO.jpg", "b.jpg"]))

        // Known already: only shown.
        model.select([], clicked: nil)
        model.open([raw])
        try await waitUntil { selected(model) == ["a-DxO.jpg"] }
        #expect(model.importProgress?.imported == 0)
    }

    @Test func developingIsNotInterrupted() async throws {
        defer { clean() }
        let first = try write("a.jpg", minute: 0)
        let model = try model()
        await model.openCatalog()
        model.open([first])
        try await waitUntil { selected(model) == ["a.jpg"] }
        model.setViewMode(.develop)

        model.open([try write("DxO/b.jpg", minute: 1)])
        try await waitUntil { model.importProgress?.imported == 1 && !model.isImporting && model.totalCount == 2 }

        #expect(model.viewMode == .develop && model.focusedPhoto?.fileName == "a.jpg")
    }

    @Test func whatFolioCannotReadIsNamed() async throws {
        defer { clean() }
        let model = try model()
        await model.openCatalog()
        model.open([root.appending(path: "Letter.pdf")])
        #expect(model.errorMessage?.contains("Letter.pdf") == true)
        #expect(!model.isImporting && model.openedPhotos.isEmpty)
        // A catalog is still a catalog, here the open one.
        model.errorMessage = nil
        model.open([place])
        #expect(model.errorMessage == nil && model.nextCatalog == nil)
    }

    @Test func olderResultsAreFoundFromTheMenu() async throws {
        defer { clean() }
        let model = try model()
        await model.openCatalog()
        let catalog = try #require(model.catalog)
        let files = [try write("a.cr2", minute: 0), try write("DxO/a-DxO.jpg", minute: 0, by: "DxO PureRAW 4")]
        _ = try await Importer(catalog: catalog).addFiles(files)
        try await waitUntil { names(model).count == 2 }

        model.collectExternalResults(older: true)

        #expect(model.externalNote?.isRunning == true)
        try await waitUntil { model.externalNote?.isRunning == false }
        #expect(model.externalNote?.text.contains("1") == true && model.externalNote?.isProblem == false)
        try await waitUntil { model.items.first?.stackCount == 2 }
    }
}
