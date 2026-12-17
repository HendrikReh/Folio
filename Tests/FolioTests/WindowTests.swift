import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import GRDB
import Testing
import FolioCatalog
import FolioCore
import FolioImport
import FolioRender
@testable import Folio

@Suite(.serialized) @MainActor struct WindowTests {
    let root: URL
    let catalog: Catalog
    let model: AppModel
    let ids: [Int64]

    init() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        self.root = root
        let catalog = try Catalog(url: root.appending(path: "Test.folio"))
        self.catalog = catalog
        ids = try catalog.dbPool.write { db in
            let volume = try Volume.findOrCreate(db, uuid: "TEST", name: "Test")
            let folder = try Folder.findOrCreate(db, volumeId: volume, path: "Photos")
            return try ["a.jpg", "b.jpg"].map { name in
                var file = FileRecord(folderId: folder, name: name, size: 12, mtime: .now, partialHash: name)
                try file.insert(db)
                var asset = Asset(uuid: UUID().uuidString.lowercased(), fileId: try #require(file.id),
                                  captureTime: nil, width: nil, height: nil, flag: PhotoFlag.rejected.rawValue)
                try asset.insert(db)
                let id = try #require(asset.id)
                try ExifRecord(assetId: id).insert(db)
                return id
            }
        }
        model = AppModel(catalog: catalog)
    }

    private func until(sourceLocation: SourceLocation = #_sourceLocation, _ ready: () -> Bool) async throws {
        let limit = ContinuousClock.now + .seconds(5)
        while !ready() && ContinuousClock.now < limit { try await Task.sleep(for: .milliseconds(10)) }
        try #require(ready(), sourceLocation: sourceLocation)
    }

    @Test func trashRequiresCurrentScopeAndSettledSearch() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.library.isCurrent }
        model.selection = .rejected
        model.askToTrashRejected()
        #expect(model.photosPendingTrash == nil)
        try await until { model.canTrashRejected }
        model.searchText = "absent"
        model.askToTrashRejected()
        #expect(model.photosPendingTrash == nil)
        try await until { model.library.isCurrent && model.items.isEmpty }
        model.resetFilter()
        #expect(!model.canTrashRejected)
        try await until { model.canTrashRejected }
        model.filter.text = "a.jpg"
        model.searchText = "a.jpg"
        try await until { model.canTrashRejected }
        model.askToTrashRejected()
        model.selection = .all
        #expect(model.photosPendingTrash == [ids[0]])
    }

    @Test func staleGenerationAndChangedOrder() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.library.isCurrent }
        let window = LibraryWindow()
        let old = window.beginQuery()
        let current = window.beginQuery()
        let grid = model.library.grid
        #expect(!window.accept(grid, generation: old))
        #expect(window.accept(grid, generation: current))
        #expect(GridSnapshot(grid.rows, previous: grid).order === grid.order)
        #expect(GridSnapshot(grid.rows.reversed(), previous: grid).order !== grid.order)
    }

    @Test func loupeObservesCaptionSavesAndFollowsFocus() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.library.isCurrent }
        model.select([ids[0]], clicked: ids[0])
        model.showLoupe()
        try await until { model.focusedDetail?.id == ids[0] }
        model.captionEditorTargets = [ids[0]]
        model.saveCaptions(title: "Island", caption: "Sea")
        try await until { model.focusedDetail?.title == "Island" }
        model.saveCaptions(title: "", caption: "")
        try await until { model.focusedDetail?.title == nil }
        model.saveCaptions(title: "Old", caption: nil)
        model.select([ids[1]], clicked: ids[1])
        try await until { model.focusedDetail?.id == ids[1] }
        #expect(model.focusedDetail?.title == nil)
    }

    @Test func undoUsesOriginalSelectionAndPreservesIndividualSettings() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.library.isCurrent }
        let manager = UndoManager()
        manager.groupsByEvent = false
        model.undoManager = manager
        let ids = ids
        model.select(Set(ids), clicked: ids[0])
        manager.beginUndoGrouping()
        model.perform(.rate(4))
        model.perform(.flag(.picked))
        manager.endUndoGrouping()
        model.select([ids[1]], clicked: ids[1])
        manager.undo()
        await model.pendingWrite?.value
        try await until { model.items.allSatisfy { $0.rating == 0 && $0.flag == .rejected } }
        manager.redo()
        await model.pendingWrite?.value
        try await until { model.items.allSatisfy { $0.rating == 4 && $0.flag == .picked } }
        var original = DevelopSettings()
        original.tone.exposure = 1
        let before = original
        try await catalog.dbPool.write { db in try Edit.save(db, assetId: ids[0], settings: before) }
        model.select(Set(ids), clicked: ids[0])
        original.tone.exposure = 2
        model.copiedSettings = original
        manager.beginUndoGrouping()
        model.pasteSettings()
        manager.endUndoGrouping()
        manager.beginUndoGrouping()
        model.resetSettings()
        manager.endUndoGrouping()
        model.filter.minimumRating = 5
        try await until { model.items.isEmpty }
        manager.undo()
        await model.pendingWrite?.value
        let pasted = try await catalog.dbPool.read { db in try Edit.settings(db, assetId: ids[1]) }
        #expect(pasted?.tone.exposure == 2)
        manager.undo()
        await model.pendingWrite?.value
        let restored = try await catalog.dbPool.read { db in try Edit.settings(db, assetId: ids[0]) }
        #expect(restored == before)
        await model.editRenderTask?.value
    }

    @Test func sidecarProgressDoesNotRestartTheWriterOrReplaceExport() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        actor Counter {
            var runs = 0
            func count() { runs += 1 }
        }
        let count = Counter()
        model.outputNote = OutputNote(text: "Export", isRunning: true)
        let job = model.sidecars
        job.run = {
            await count.count()
            var result = SidecarWriteResult()
            result.offline = 1
            return result
        }
        job.update(enabled: true, pending: 201, revision: 1)
        job.schedule(after: .zero)
        try await until { job.note?.isProblem == true }
        job.update(enabled: true, pending: 101, revision: 1)
        job.update(enabled: false, pending: 1, revision: 2)
        job.schedule(after: .zero)
        #expect(await count.runs == 1)
        #expect(job.note == nil)
        #expect(model.outputNote?.isRunning == true)
    }

    @Test func overviewKeepsSelectionWhenPanelsFoldAndGridReflows() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appending(path: "Filmstrip")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for i in 0..<32 { try writeImage(folder.appending(path: "\(i).jpg"), gray: 0.4) }
        let task = try #require(model.startImport([folder]))
        await task.value
        await model.importCompletion?.value
        await model.previewTask?.value
        try await until { model.items.count == 34 }
        let last = try #require(model.items.last)
        model.select([last.id], clicked: last.id)

        _ = NSApplication.shared
        let suite = UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        let content = NSHostingView(rootView: ContentView().environment(model).defaultAppStorage(prefs))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1320, height: 806),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.contentView = content
        defer { window.contentView = nil }
        func grids(_ view: NSView) -> [GridCollectionView] {
            if let grid = view as? GridCollectionView { return [grid] }
            return view.subviews.flatMap { grids($0) }
        }
        let path = IndexPath(item: model.items.count - 1, section: 0)
        func bothShowLast() -> Bool {
            content.layoutSubtreeIfNeeded()
            let views = grids(content)
            return views.count == 2 && views.allSatisfy {
                guard let frame = $0.layoutAttributesForItem(at: path)?.frame else { return false }
                return $0.selectionIndexPaths == [path] && $0.visibleRect.contains(frame)
            }
        }
        try await until { bothShowLast() }
        window.setContentSize(NSSize(width: 900, height: 600))
        try await until { bothShowLast() }
        let strip = try #require(grids(content).first { $0.filmstrip })
        #expect(strip.visibleItems().count > 1)
        #expect(Set(strip.visibleItems().map { $0.view.frame.minY }).count == 1)
        model.showLoupe()
        try await until { strip.inLoupe }
        model.perform(.previous)
        try await until { strip.selectionIndexPaths == [IndexPath(item: path.item - 1, section: 0)] }
        model.setViewMode(.grid)
        prefs.set(false, forKey: "showsCatalogList")
        prefs.set(false, forKey: "showsFilmstrip")
        prefs.set(false, forKey: "showsInspector")
        try await until {
            content.layoutSubtreeIfNeeded()
            return grids(content).count == 1
        }
        #expect(model.selection == .all)
        #expect(model.focusedID == model.items[path.item - 1].id)
        prefs.set(true, forKey: "showsFilmstrip")
        try await until {
            content.layoutSubtreeIfNeeded()
            return grids(content).first { $0.filmstrip }?.selectionIndexPaths == [IndexPath(item: path.item - 1, section: 0)]
        }
    }

    @Test func overviewHistogramConvertsBGRAIntoRGBOrder() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let bitmap = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        let space = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let context = try #require(CGContext(data: nil, width: 12, height: 8, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: space, bitmapInfo: bitmap))
        context.setFillColor(try #require(CGColor(colorSpace: space, components: [0.9, 0.5, 0.1, 1])))
        context.fill(CGRect(x: 0, y: 0, width: 12, height: 8))
        let image = try #require(context.makeImage())
        let measured = await PreviewHistogram.measure(RenderedImage(image))
        let bins = try #require(measured)
        #expect(bins.red[220...240].reduce(0, +) == 96)
        #expect(bins.green[120...135].reduce(0, +) == 96)
        #expect(bins.blue[16...36].reduce(0, +) == 96)
    }

    @Test func populatedFilterBarFitsMinimumWidth() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let language = L10n.language
        defer { L10n.language = language }
        model.analysisEnabled = true
        model.filter.cameraModel = "Canon EOS-1D X Mark II"
        model.filter.lens = "EF 100–400mm f/4.5-5.6L IS II USM + 1.4x III"
        model.filter.minimumRating = 5
        model.filter.flag = .picked
        model.filter.hasFaces = true
        model.filter.captureRange = Date(timeIntervalSince1970: 0)..<Date.now
        for language in [AppLanguage.english, .german] {
            L10n.language = language
            let view = NSHostingView(rootView: ProposedWidth { FilterBar().environment(model) })
            #expect(view.fittingSize.width <= 700)
            #expect(view.fittingSize.height > 0)
            let footer = NSHostingView(rootView: ProposedWidth(width: 900) {
                LibraryFooter(showsFilmstrip: .constant(true), gridSize: .constant(140)).environment(model)
            })
            #expect(footer.fittingSize.width <= 900)
        }
    }

    private func writeImage(_ url: URL, gray: CGFloat, width: Int = 80) throws {
        let height = width * 3 / 4
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: gray, green: gray, blue: gray, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let type: UTType = url.pathExtension.lowercased() == "png" ? .png : .jpeg
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        try #require(CGImageDestinationFinalize(destination))
    }

    private func displayedLevel(_ row: GridPhoto) async throws -> CGFloat {
        let url = catalog.previews.thumbnailURL(for: row.uuid)
        let image = await ThumbnailLoader.shared.image(for: url, stamp: row.renderStamp)
        let data = try #require(image?.tiffRepresentation)
        let color = try #require(NSBitmapImageRep(data: data)?.colorAt(x: 10, y: 10)?.usingColorSpace(.deviceRGB))
        return color.redComponent
    }

    @Test func importPanelAcceptsPhotosAndFolders() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let panel = AppModel.makeImportPanel()
        #expect(panel.canChooseFiles && panel.canChooseDirectories)
        #expect(panel.allowsMultipleSelection)
        #expect(panel.allowedContentTypes.contains(.folder))
        for ext in SupportedFormats.all {
            let type = try #require(UTType(filenameExtension: ext))
            #expect(panel.allowedContentTypes.contains(type), "\(ext)")
        }
        #expect(!panel.allowedContentTypes.contains(.plainText))
    }

    @Test func importOnlySelectedPhotosAndFolderContents() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let photos = root.appending(path: "Photos")
        let folder = photos.appending(path: "Selected")
        let nested = folder.appending(path: "Nested")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        let jpg = photos.appending(path: "one.jpg")
        let png = photos.appending(path: "two.PNG")
        let third = nested.appending(path: "three.jpeg")
        for file in [jpg, png, third, photos.appending(path: "unselected.jpg")] {
            try writeImage(file, gray: 0.5)
        }

        #expect(model.startImport([]) == nil)
        let selected = try #require(model.startImport([jpg, png]))
        await selected.value
        #expect(model.importProgress?.imported == 2)
        try await until { model.items.count == self.ids.count + 2 }
        #expect(Set(model.items.map(\.fileName)) == ["a.jpg", "b.jpg", "one.jpg", "two.PNG"])

        let mixed = try #require(model.startImport([png, folder, third]))
        await mixed.value
        #expect(model.importProgress?.discovered == 2)
        #expect(model.importProgress?.skipped == 1)
        #expect(model.importProgress?.imported == 1)
        #expect(model.importProgress?.failed == 0)
        try await until { model.items.count == self.ids.count + 3 }
        #expect(model.items.contains { $0.fileName == "three.jpeg" })
        await model.importCompletion?.value
        await model.previewTask?.value
    }

    @Test func reimportRefreshesPlainEditedAndSidecarThumbnails() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let photos = root.appending(path: "Originals")
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
        let plain = photos.appending(path: "plain.jpg")
        let edited = photos.appending(path: "edited.jpg")
        for file in [plain, edited] { try writeImage(file, gray: 0.1) }
        model.startImport([photos])
        try await until { !model.isImporting && model.importCompletion == nil && model.items.count == 4 }
        let before = try #require(model.items.first { $0.fileName == "plain.jpg" })
        let initial = try await displayedLevel(before)
        let row = try #require(model.items.first { $0.fileName == "edited.jpg" })
        var settings = DevelopSettings()
        settings.tone.exposure = -2
        let edits = settings
        try await catalog.dbPool.write { db in
            try Edit.save(db, assetId: row.id, settings: edits)
            try SidecarQueue.setEnabled(db, true)
        }
        _ = try await SidecarWriter(catalog: catalog).run()
        let added = photos.appending(path: "added.jpg")
        try FileManager.default.copyItem(at: edited.appendingPathExtension("xmp"), to: added.appendingPathExtension("xmp"))
        for file in [plain, edited, added] {
            try writeImage(file, gray: 0.75)
            try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(10)], ofItemAtPath: file.path)
        }
        model.startImport([photos])
        try await until { !model.isImporting && model.importCompletion == nil && model.items.count == 5 && !model.isMakingPreviews }
        let remaining = try await catalog.dbPool.read { db in try Edit.pendingCount(db) }
        #expect(remaining == 0)
        let current = try await displayedLevel(before)
        #expect(current > initial + 0.3)
        for name in ["edited.jpg", "added.jpg"] {
            let item = try #require(model.items.first { $0.fileName == name })
            #expect(item.isEdited)
            let level = try await displayedLevel(item)
            #expect(level < current - 0.1)
        }
    }

    /// Optional scale runs take a verified snapshot into this test's own package.
    /// No rating, preview or imported row is written to the source catalog.
    @Test(
        .timeLimit(.minutes(1)),
        arguments: ProcessInfo.processInfo.environment["FOLIO_GRID_FIXTURE"] == nil ? [80] : [80, 3200]
    )
    func rapidRatingsDuringImportReachTheGrid(imageWidth: Int) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let working: AppModel
        if let source = ProcessInfo.processInfo.environment["FOLIO_GRID_FIXTURE"] {
            let target = root.appending(path: "Grid.folio")
            let snapshot = try CatalogBackup.restore(of: URL(filePath: source).appending(path: "catalog.sqlite"),
                                                     catalogURL: target)
            working = AppModel(catalog: snapshot)
        } else {
            working = model
        }
        try await until { working.library.isCurrent && !working.items.isEmpty }
        let photo = try #require(working.items.first)
        let photos = root.appending(path: "Batch")
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
        let seed = photos.appending(path: "seed.jpg")
        try writeImage(seed, gray: 0.6, width: imageWidth)
        for n in 1...65 { try FileManager.default.copyItem(at: seed, to: photos.appending(path: "\(n).jpg")) }
        let grid = GridCollectionView(frame: NSRect(x: 0, y: 0, width: 420, height: 240))
        let layout = NSCollectionViewFlowLayout()
        layout.itemSize = NSSize(width: 160, height: 160)
        grid.collectionViewLayout = layout
        grid.register(ThumbnailItem.self, forItemWithIdentifier: ThumbnailItem.identifier)
        let coordinator = ThumbnailGrid.Coordinator()
        grid.dataSource = coordinator
        coordinator.collectionView = grid
        let previews = try #require(working.catalog?.previews)
        coordinator.update(snapshot: working.library.grid, previews: previews, thumbnailGeneration: 0)
        grid.layoutSubtreeIfNeeded()
        working.select([photo.id], clicked: photo.id)
        let importing = try #require(working.startImport([photos]))
        let final = photo.rating == 5 ? 4 : 5
        let start = ContinuousClock.now
        for rating in [1, 2, 3, final] { working.perform(.rate(rating)) }
        await working.pendingWrite?.value
        try await until { working.photo(withID: photo.id)?.rating == final }
        coordinator.update(snapshot: working.library.grid, previews: previews,
                           thumbnailGeneration: working.thumbnailGeneration)
        let position = try #require(working.library.grid.order.positions[photo.id])
        let index = IndexPath(item: position, section: 0)
        let cell = coordinator.collectionView(grid, itemForRepresentedObjectAt: index)
        let label = try #require(cell.view.subviews.compactMap { $0 as? NSTextField }.first)
        #expect(label.stringValue.contains(RatingText.stars(final)))
        let elapsed = ContinuousClock.now - start
        print("Grid rows \(working.items.count), JPEG width \(imageWidth), rating burst to offscreen badge \(elapsed)")

        // Each stage publishes the next task on the main actor before it returns.
        // Keep the catalog alive through the last preview, outside the badge timing.
        await importing.value
        await working.importCompletion?.value
        await working.previewTask?.value
        #expect(!working.isImporting)
        #expect(working.importCompletion == nil)
        #expect(!working.isMakingPreviews)
        #expect(working.importProgress?.imported == 66)
        if working.importPreviewLevel > .thumbnail {
            let progress = try #require(working.previewProgress)
            #expect(progress.isFinished)
            #expect(progress.created == 66)
        }
    }
}

private struct ProposedWidth: Layout {
    var width: CGFloat = 700

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(.init(width: width, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: .init(width: width, height: nil))
    }
}
