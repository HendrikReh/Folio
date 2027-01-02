import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import GRDB
import Synchronization
import Testing
import FolioCatalog
import FolioCore
import FolioImport
import FolioRender
@testable import Folio

/// Preview generation enforces a free-space reserve on the catalog volume.
/// Keep each fixture isolated even when the caller supplies the parent.
func temporaryCatalogRoot() -> URL {
    let base = ProcessInfo.processInfo.environment["FOLIO_TEST_TMPDIR"]
        .map { URL(filePath: $0, directoryHint: .isDirectory) } ?? FileManager.default.temporaryDirectory
    return base.appending(path: UUID().uuidString, directoryHint: .isDirectory)
}

@Suite(.serialized) @MainActor struct WindowTests {
    let root: URL
    let catalog: Catalog
    let model: AppModel
    let ids: [Int64]

    init() throws {
        let root = temporaryCatalogRoot()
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
        try await waitUntil(
            state: """
                isImporting \(model.isImporting), importCompletion \(model.importCompletion == nil ? "nil" : "set"), \
                isMakingPreviews \(model.isMakingPreviews), library.isCurrent \(model.library.isCurrent), \
                items \(model.items.map(\.fileName)), errorMessage \(model.errorMessage ?? "nil")
                """,
            sourceLocation: sourceLocation, ready)
    }

    @Test func excludingRequiresCurrentScopeAndSettledSearch() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.library.isCurrent }
        model.selection = .rejected
        model.askToExcludeRejected()
        #expect(model.photosPendingExclusion == nil)
        try await until { model.canExcludeRejected }
        model.searchText = "absent"
        model.askToExcludeRejected()
        #expect(model.photosPendingExclusion == nil)
        try await until { model.library.isCurrent && model.items.isEmpty }
        model.resetFilter()
        #expect(!model.canExcludeRejected)
        try await until { model.canExcludeRejected }
        model.filter.text = "a.jpg"
        model.searchText = "a.jpg"
        try await until { model.canExcludeRejected }
        model.askToExcludeRejected()
        model.selection = .all
        #expect(model.photosPendingExclusion == [ids[0]])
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

        let first = grid.rows[0].id
        let last = grid.rows[1].id
        window.select([first, last], clicked: last)
        #expect(window.commandTargets(in: .loupe) == [last])
        let reduced = GridSnapshot([grid.rows[0]])
        #expect(!window.accept(reduced, generation: old, mode: .loupe))
        #expect(window.focusedID == last && window.selectedIDs.count == 2)
        #expect(window.accept(reduced, generation: current, mode: .loupe))
        #expect(window.focusedID == first && window.selectedIDs == [first])
        window.replaceInSelection([first: last])
        let next = window.beginQuery()
        #expect(window.accept(grid, generation: next))
        #expect(window.focusedID == first)
        window.replaceInSelection([first: last])
        #expect(window.focusedID == last && window.selectedIDs == [last])
    }

    /// Once the command is saved nothing waits for the grid any more, also when undone.
    @Test func savedBadgesNeedNoNewRead() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.library.isCurrent }
        let manager = UndoManager()
        manager.groupsByEvent = false
        model.undoManager = manager
        let id = ids[0]
        model.select([id], clicked: id)
        // Without observations only the command itself can change what the window shows.
        await model.session?.observations.finish()
        manager.beginUndoGrouping()
        model.perform(.rate(4))
        manager.endUndoGrouping()
        await model.pendingWrite?.value
        #expect(model.items.map(\.rating) == [4, 0] && model.focusedPhoto?.rating == 4)
        manager.undo()
        await model.pendingWrite?.value
        #expect(model.items.map(\.rating) == [0, 0])
        #expect(try await catalog.dbPool.read { try Asset.fetchOne($0, key: id)?.rating } == 0)
    }

    @Test func aCommandShowsBeforeTheGridIsReadAgain() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.library.isCurrent }
        let window = LibraryWindow()
        let start = ContinuousClock.now
        let old = GridSnapshot(model.library.grid.rows, readAt: start)
        #expect(window.accept(old, generation: window.beginQuery()))
        let (first, second) = (ids[0], ids[1])
        func ratings() -> [Int?] { [first, second].map { window.photo(withID: $0)?.rating } }

        window.show(.rating([first: 5]), committed: start + .seconds(1))
        window.show(.flag([first: .picked, -1: .picked]), committed: start + .seconds(1))
        window.show(.colorLabel([first: .red]), committed: start + .seconds(1))
        #expect(ratings() == [5, 0])
        #expect(window.photo(withID: first)?.flag == .picked && window.photo(withID: first)?.colorLabel == .red)
        // The same photos in the same order: the grid keeps its selection and position.
        #expect(window.grid.order === old.order)

        // This read began between the two commits, so it lacks the second one.
        window.show(.rating([second: 3]), committed: start + .seconds(3))
        let between = GridSnapshot(old.showing(.rating([first: 5])).rows, previous: old, readAt: start + .seconds(2))
        #expect(window.accept(between, generation: window.generation))
        #expect(ratings() == [5, 3])

        // The catalog has the last word, here after a change by another program.
        let latest = GridSnapshot(old.showing(.rating([first: 1, second: 2])).rows, previous: old,
                                  readAt: start + .seconds(4))
        #expect(window.accept(latest, generation: window.generation))
        #expect(ratings() == [1, 2])
        window.show(.collectionPlace(1, group: nil))
        #expect(window.grid === latest)
    }

    /// The window shows the new stars at once. Whether the photo still matches the filter,
    /// and which one then stands for its stack, is up to the read that follows.
    @Test func theNextReadDecidesAboutFiltersAndStacks() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let ids = ids
        try await catalog.dbPool.write { db in
            try db.execute(sql: "UPDATE asset SET rating = 5")
            _ = try PhotoStack.group(db, assetIds: ids)
        }
        model.stacksExpanded = false
        model.filter.minimumRating = 4
        try await until { model.library.isCurrent && model.items.map(\.id) == [ids[0]] }
        let manager = UndoManager()
        manager.groupsByEvent = false
        model.undoManager = manager
        model.select([ids[0]], clicked: ids[0])

        manager.beginUndoGrouping()
        model.perform(.rate(2))
        manager.endUndoGrouping()
        await model.pendingWrite?.value
        try await until { model.items.map(\.id) == [ids[1]] }
        #expect(model.items.map(\.rating) == [5])
        // In the grid a photo that leaves the filter leaves the selection too.
        #expect(model.library.focusedID == nil && model.selectedIDs.isEmpty)

        manager.undo()
        await model.pendingWrite?.value
        try await until { model.items.map(\.id) == [ids[0]] }
        #expect(model.items.map(\.rating) == [5])
    }

    @Test func loupeObservesCaptionSavesAndFollowsFocus() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.library.isCurrent }
        model.select([ids[0]], clicked: ids[0])
        model.setViewMode(.loupe)
        try await until { model.focusedDetail?.id == ids[0] }
        model.captionEditorTargets = [ids[0]]
        model.saveCaptions(title: "Island", caption: "Sea")
        try await until { model.focusedDetail?.title == "Island" }
        model.saveCaptions(title: "", caption: "")
        try await until { model.focusedDetail?.title == nil }
        model.saveCaptions(title: "Old", caption: nil)
        let trace = InteractionTrace()
        let start = ContinuousClock.now
        trace.measure { model.select([ids[1]], clicked: ids[1]) }
        try await until { model.focusedDetail?.id == ids[1] }
        let end = ContinuousClock.now
        let times = try trace.durations(from: start, to: end, through: InteractionTrace.detail)
        #expect(times.reduce(.zero, +) == end - start)
        #expect(model.focusedDetail?.title == nil)
    }

    /// The guesses compare each face with every named one, so moving through the grid
    /// must not ask for them.
    @Test func facesAndGuessesAreReadOnlyInTheLoupe() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let faces = try await catalog.dbPool.write { [ids] db in
            try [(ids[0], 0.1), (ids[0], 0.6), (ids[1], 0.3)].map { asset, x in
                try db.execute(
                    sql: "INSERT INTO face (assetId, x, y, w, h, featurePrint) VALUES (?, ?, 0.2, 0.1, 0.1, ?)",
                    arguments: [asset, x, Data([100, 20, 5])])
                return db.lastInsertedRowID
            }
        }
        _ = try await catalog.dbPool.write { db in try People.name(db, faceId: faces[2], as: "Mia") }
        try await until { model.library.isCurrent }

        for id in ids {
            model.select([id], clicked: id)
            try await until { model.focusedDetail?.id == id }
            await model.facesTask?.value
            #expect(model.focusedFaces.isEmpty && model.faceGuesses.isEmpty)
        }

        // The focus stays where it was, so opening the loupe has to read them.
        model.setViewMode(.loupe)
        try await until { model.focusedFaces.map(\.personName) == ["Mia"] }
        model.select([ids[0]], clicked: ids[0])
        try await until { model.focusedFaces.map(\.id) == [faces[0], faces[1]] }
        try await until { model.faceGuesses.mapValues(\.personName) == [faces[0]: "Mia", faces[1]: "Mia"] }

        // Nobody is twice on one photo.
        model.nameFace(faces[0], as: "Mia")
        try await until { model.focusedFaces.map(\.personName) == ["Mia", nil] && model.faceGuesses.isEmpty }

        model.setViewMode(.grid)
        #expect(model.focusedFaces.isEmpty)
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
        // The inverse of paste must include a Develop save still in the queue.
        model.develop.save?(ids[0], before)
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

    @Test func aFailedWriteDoesNotBreakOrderingOrLoseAFollowUpSave() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let writes = try #require(model.session?.writes)
        var order: [Int] = []
        model.enqueueWrite {
            order.append(1)
            throw CocoaError(.fileWriteUnknown)
        }
        model.enqueueWrite { [model] in
            order.append(2)
            model.enqueueWrite { order.append(4) }
        }
        model.enqueueWrite { order.append(3) }
        await writes.drain()
        #expect(order == [1, 2, 3, 4])
        #expect(model.errorMessage != nil)
        #expect(model.pendingWrite == nil)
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

    @Test(arguments: ["export", "smart previews", "thumbnails"])
    func outputJobsShowHowTheyRunAndEnd(job: String) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appending(path: "Export")
        let start: () -> Void
        let running, finished: String
        let cancelled: OutputNote
        // The volume of both photos is not connected.
        switch job {
        case "export":
            start = { model.export(ids, to: folder) }
            running = L10n.text("Exportiere 2 Fotos …", en: "Exporting 2 photos …")
            var result = ExportResult()
            result.offline = 2
            finished = result.summary
            cancelled = OutputNote(text: L10n.text("Export abgebrochen", en: "Export cancelled"), folder: folder)
        case "smart previews":
            start = { model.makeSmartPreviews(ids) }
            running = L10n.text("Erstelle Smart-Vorschauen …", en: "Making smart previews …")
            var result = SmartPreviewResult()
            result.offline = 2
            finished = result.summary
            cancelled = OutputNote(text: L10n.text("Smart-Vorschauen abgebrochen", en: "Smart previews cancelled"))
        default:
            start = { model.rebuildThumbnails(ids) }
            running = L10n.text("Erstelle Miniaturen neu …", en: "Making thumbnails again …")
            var result = ThumbnailRebuildResult()
            result.offline = 2
            result.isFinished = true
            finished = result.summary
            cancelled = OutputNote(
                text: L10n.text(
                    "Miniaturen abgebrochen. Was fertig ist, bleibt.", en: "Thumbnails cancelled. What is done stays."))
        }

        start()
        #expect(model.isWorkingOnOutput)
        #expect(model.outputNote == OutputNote(text: running, isRunning: true))
        // One job at a time.
        model.makeSmartPreviews([ids[0]])
        model.export([ids[0]], to: folder)
        #expect(model.outputNote == OutputNote(text: running, isRunning: true))
        try await until { !model.isWorkingOnOutput }
        #expect(model.outputNote == OutputNote(text: finished, isProblem: true))

        start()
        model.cancelOutputWork()
        try await until { !model.isWorkingOnOutput }
        #expect(model.outputNote == cancelled)
    }

    @Test func anExportThatCannotStartSaysWhy() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appending(path: "File")
        try Data().write(to: file)
        model.export(ids, to: file.appending(path: "Export"))
        try await until { !model.isWorkingOnOutput }
        #expect(model.outputNote?.isProblem == true)
        #expect(model.outputNote?.folder == nil)
        #expect(model.outputNote?.text.isEmpty == false)
    }

    @Test func onlyAConfirmedExportRemembersPrivateSharingAndItsUnderlyingChoices() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let history = CatalogHistory(defaults: defaults)
        let first = AppModel(catalog: catalog, history: history)
        try await until { first.items.count == 2 }
        first.beginExport()
        // The originals are offline. Exercise the same policy with smart previews.
        for photo in first.items {
            let smart = catalog.previews.smartURL(for: photo.uuid)
            try FileManager.default.createDirectory(at: smart.deletingLastPathComponent(), withIntermediateDirectories: true)
            try writeImage(smart, gray: 0.5)
        }
        #expect(!first.exportOptions.sharesPrivately)
        first.exportOptions.nameTemplate = "{date}_{name}"
        first.exportOptions.watermark = "My name"
        first.exportOptions.sharesPrivately = true
        let draft = first.exportOptions
        first.finishExportSelection(nil)
        #expect(first.showsExportSheet && first.exportOptions == draft)
        #expect(defaults.data(forKey: AppModel.exportOptionsKey) == nil)
        #expect(defaults.string(forKey: AppModel.exportFolderKey) == nil)

        let folder = root.appending(path: "Output")
        first.finishExportSelection(folder)
        try await until { !first.isWorkingOnOutput }
        #expect(!first.showsExportSheet)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() == ["0001.jpg", "0002.jpg"])
        #expect(defaults.string(forKey: AppModel.exportFolderKey) == folder.path)
        let reopened = AppModel(catalog: catalog, history: history)
        try await until { reopened.items.count == 2 }
        reopened.beginExport()
        #expect(reopened.exportOptions == draft)
        #expect(reopened.exportOptions.effective.watermark.isEmpty)
        reopened.exportOptions.sharesPrivately = false
        #expect(reopened.exportOptions.effective.watermark == "My name")
        reopened.exportOptions = ExportOptions()
        reopened.showsExportSheet = false
        reopened.beginExport()
        #expect(reopened.exportOptions == draft)
        reopened.exportOptions = ExportOptions()
        reopened.finishExportSelection(folder)
        try await until { !reopened.isWorkingOnOutput }
        reopened.beginExport()
        #expect(reopened.exportOptions == ExportOptions())
    }

    @Test func commandsWithoutASelectionAskAboutEveryPhotoShown() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.items.count == 2 }
        let shown = model.items.map(\.id)
        model.beginExport()
        #expect(model.exportTargets == shown)
        model.requestSmartPreviews()
        #expect(model.smartPreviewsPendingConfirmation == shown)
        for level in [PreviewLevel.standard, .full, .thumbnail] {
            model.requestPreviews(level)
            #expect(model.previewsPendingConfirmation == PreviewOrder(level: level, assetIds: shown, isWholeView: true))
        }
        #expect(!model.isWorkingOnOutput)

        model.previewsPendingConfirmation = nil
        model.smartPreviewsPendingConfirmation = nil
        model.select([ids[1]], clicked: ids[1])
        model.beginExport()
        #expect(model.exportTargets == [ids[1]])
        // A few selected photos are not asked about.
        model.requestPreviews(.thumbnail)
        #expect(model.previewsPendingConfirmation == nil)
        #expect(model.isWorkingOnOutput)
        try await until { !model.isWorkingOnOutput }
        model.requestSmartPreviews()
        #expect(model.smartPreviewsPendingConfirmation == nil)
        #expect(model.isWorkingOnOutput)
        try await until { !model.isWorkingOnOutput }
    }

    @Test(arguments: [ViewMode.loupe, .develop])
    func openingAPhotoWithoutASelectionTakesTheFirst(mode: ViewMode) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.items.count == 2 }
        model.filter.text = "absent"
        try await until { model.items.isEmpty }
        model.setViewMode(mode)
        #expect(model.viewMode == .grid)
        model.resetFilter()
        try await until { model.items.count == 2 }
        model.setViewMode(mode)
        #expect(model.viewMode == mode)
        #expect(model.focusedID == model.items[0].id)
        #expect(model.selectedIDs == [model.items[0].id])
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
        prefs.set(true, forKey: PanelKey.gridFilmstrip)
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
        model.setViewMode(.loupe)
        try await until { strip.inLoupe }
        model.perform(.previous)
        try await until { strip.selectionIndexPaths == [IndexPath(item: path.item - 1, section: 0)] }
        model.setViewMode(.grid)
        prefs.set(false, forKey: "showsCatalogList")
        prefs.set(false, forKey: PanelKey.gridFilmstrip)
        prefs.set(false, forKey: PanelKey.inspector)
        try await until {
            content.layoutSubtreeIfNeeded()
            return grids(content).count == 1
        }
        #expect(model.selection == .all)
        #expect(model.focusedID == model.items[path.item - 1].id)
        prefs.set(true, forKey: PanelKey.gridFilmstrip)
        try await until {
            content.layoutSubtreeIfNeeded()
            return grids(content).first { $0.filmstrip }?.selectionIndexPaths == [IndexPath(item: path.item - 1, section: 0)]
        }
    }

    @Test func theLargestTilesShowFourSharpPhotosInAnyWindow() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appending(path: "Large")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for i in 0..<10 { try writeImage(folder.appending(path: "large-\(i).jpg"), gray: 0.4, width: 1600) }
        // Nobody has made the larger previews yet, as after an import with thumbnails only.
        let level = model.importPreviewLevel
        defer { model.importPreviewLevel = level }
        model.importPreviewLevel = .thumbnail
        await model.startImport([folder])?.value
        await model.importCompletion?.value
        model.filter.text = "large"
        try await until { model.items.count == 10 }
        let previews = catalog.previews
        #expect(model.items.allSatisfy { !previews.has(.standard, for: $0.uuid) })

        _ = NSApplication.shared
        let suite = UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        prefs.set(140.0, forKey: "gridSize")
        let content = NSHostingView(rootView: ContentView().environment(model).defaultAppStorage(prefs))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.contentView = content
        defer { window.contentView = nil }
        func grid(_ view: NSView) -> GridCollectionView? {
            (view as? GridCollectionView) ?? view.subviews.lazy.compactMap { grid($0) }.first
        }
        /// The long edges of the pictures in the tiles that can be seen.
        func shown() -> [CGFloat] {
            content.layoutSubtreeIfNeeded()
            guard let grid = grid(content) else { return [] }
            return grid.visibleItems().filter { grid.visibleRect.intersects($0.view.frame) }.map { item in
                item.view.subviews.lazy.compactMap { ($0 as? NSImageView)?.image }.first?.size.width ?? 0
            }
        }
        try await until { shown().count == 10 && shown().allSatisfy { $0 == 320 } }
        #expect(model.items.allSatisfy { !previews.has(.standard, for: $0.uuid) })

        prefs.set(Double(GridTiles.largest), forKey: "gridSize")
        try await until { shown().count == 4 && shown().allSatisfy { $0 > 320 } }
        for size in [NSSize(width: 1900, height: 900), NSSize(width: 900, height: 600), NSSize(width: 900, height: 1300)] {
            window.setContentSize(size)
            try await until { shown().count == 4 && shown().allSatisfy { $0 > 320 } }
        }
        #expect(model.errorMessage == nil)
    }

    @Test func filmstripStartsHiddenInGridAndFollowsLoupeAndDevelop() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.items.count == 2 }
        let first = try #require(model.items.first)
        model.select([first.id], clicked: first.id)
        _ = NSApplication.shared
        let suite = UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        let content = NSHostingView(rootView: ContentView().environment(model).defaultAppStorage(prefs))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.contentView = content
        defer { window.contentView = nil }
        func strips(_ view: NSView) -> [GridCollectionView] {
            if let grid = view as? GridCollectionView { return grid.filmstrip ? [grid] : [] }
            return view.subviews.flatMap { strips($0) }
        }
        func shows(_ mode: ViewMode, strip: Bool) async throws {
            model.setViewMode(mode)
            #expect(model.viewMode == mode)
            try await until {
                content.layoutSubtreeIfNeeded()
                return strips(content).isEmpty != strip
            }
        }
        try await shows(.grid, strip: false)
        try await shows(.loupe, strip: true)
        try await shows(.develop, strip: true)
        // Hiding the strip there leaves the grid's own switch alone, and the other way round.
        prefs.set(false, forKey: PanelKey.filmstrip)
        prefs.set(true, forKey: PanelKey.gridFilmstrip)
        try await shows(.loupe, strip: false)
        try await shows(.grid, strip: true)
        try await shows(.map, strip: false)
    }

    @Test func windowTitleNamesTheScopeAndCountsWhatTheFiltersLeave() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let language = L10n.language
        defer { L10n.language = language }
        L10n.language = .english
        try await until { model.items.count == 2 }
        #expect(model.scopeTitle == "All Photos")
        #expect(model.scopeSubtitle == "2 photos · Test")
        model.selection = .rejected
        #expect(model.scopeTitle == "Rejected")
        // A collection that is gone before the sidebar noticed.
        model.selection = .collection(999)
        #expect(model.scopeTitle == AppInfo.name)
        model.selection = .all
        model.filter.minimumRating = 5
        try await until { model.items.isEmpty }
        #expect(model.scopeSubtitle.hasPrefix("0 of "))
    }

    @Test func everySidebarRowLeadsToItsOwnPhotos() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        // The catalog numbers every table from 1, so all of these share the ids 1 and 2.
        try await catalog.dbPool.write { [ids] db in
            _ = try Folder.findOrCreate(db, volumeId: try #require(try Int64.fetchOne(db, sql: "SELECT id FROM volume")), path: "Later")
            let group = try CollectionGroup.create(db, name: "Trips")
            _ = try CollectionGroup.create(db, name: "Iceland", parentId: group)
            // One in a group, one outside.
            for (name, place) in [("Best", group), ("Rest", nil)] {
                _ = try PhotoCollection.create(db, name: name, groupId: place)
            }
            try Keyword.assign(db, paths: [["Places", "Iceland"]], to: ids)
            for name in ["Ada", "Ben"] {
                try db.execute(sql: "INSERT INTO person (name, foldedName) VALUES (?, ?)", arguments: [name, Keyword.fold(name)])
            }
        }
        _ = NSApplication.shared
        let suite = UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        let content = NSHostingView(rootView: LibrarySidebar().environment(model).defaultAppStorage(prefs))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 250, height: 900),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = content
        defer { window.contentView = nil }
        func table(_ view: NSView) -> NSTableView? {
            (view as? NSTableView) ?? view.subviews.lazy.compactMap { table($0) }.first
        }
        func scopes() -> [SidebarSelection] {
            content.layoutSubtreeIfNeeded()
            guard let list = table(content) else { return [] }
            return (0..<list.numberOfRows).compactMap { row in
                // Headings cannot be selected and leave the scope alone.
                model.selection = .collection(-1)
                list.selectRowIndexes([row], byExtendingSelection: false)
                return model.selection == .collection(-1) ? nil : model.selection
            }
        }
        let folders: [SidebarSelection] = [.folder(1), .folder(2)]
        model.observeCatalog()
        try await until { model.folders.count == 2 && model.collections.count == 2 && model.people.count == 2 }
        try await until { Set(scopes()).isSuperset(of: folders) }

        // The entry for damaged files is only there while there are any.
        #expect(!scopes().contains(.damaged))

        // One more while the list is on screen: it must not take the place of a folder.
        try await catalog.dbPool.write { db in
            _ = try Folder.findOrCreate(db, volumeId: try #require(try Int64.fetchOne(db, sql: "SELECT id FROM volume")), path: "Third")
            _ = try PhotoCollection.create(db, name: "Third")
            try Asset.setDamage(db, assetId: try #require(try Int64.fetchOne(db, sql: "SELECT id FROM asset")), damage: .truncated)
        }
        try await until { model.folders.count == 3 && model.collections.count == 3 }
        let expected: Set<SidebarSelection> = [
            .all, .rejected, .duplicates, .damaged, .folder(1), .folder(2), .folder(3),
            .collection(1), .collection(2), .collection(3), .collectionGroup(1), .collectionGroup(2),
            .person(1), .person(2),
        ]
        try await until { Set(scopes()).isSuperset(of: expected) }
        let shown = scopes()
        #expect(Set(shown).count == shown.count)
        // The groups come first, each with what is in it.
        #expect(shown.filter { if case .collection = $0 { true } else if case .collectionGroup = $0 { true } else { false } }
            == [.collectionGroup(1), .collectionGroup(2), .collection(1), .collection(2), .collection(3)])

        // A group that was folded away in this catalog hides what is in it.
        let folded = try JSONEncoder().encode([catalog.url.path: [Int64(1)], "/another": [2]])
        prefs.set(folded, forKey: "collapsedCollectionGroups")
        try await until { !scopes().contains(.collection(1)) }
        #expect(Set(shown).subtracting(scopes()) == [.collection(1), .collectionGroup(2)])
    }

    @Test func assistiveAccessFindsTheGridOnlyWhileItShows() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.items.count == 2 }
        let first = try #require(model.items.first)
        model.select([first.id], clicked: first.id)
        // SwiftUI builds its accessibility tree only once VoiceOver or the like asks for it.
        func assistive(_ on: Bool) {
            _ = NSApplication.shared.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"),
                                             with: NSNumber(value: on), with: "AXEnhancedUserInterface")
        }
        assistive(true)
        defer { assistive(false) }
        let suite = UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        let content = NSHostingView(rootView: ContentView().environment(model).defaultAppStorage(prefs))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.contentView = content
        defer { window.contentView = nil }
        func findsGrid(_ element: Any, depth: Int = 0) -> Bool {
            if let grid = element as? GridCollectionView { return !grid.filmstrip }
            guard depth < 40, let element = element as? any NSAccessibilityProtocol else { return false }
            return (element.accessibilityChildren() ?? []).contains { findsGrid($0, depth: depth + 1) }
        }
        for mode in [ViewMode.grid, .loupe, .develop, .map, .grid] {
            model.setViewMode(mode)
            try await until {
                content.layoutSubtreeIfNeeded()
                return findsGrid(content) == (mode == .grid)
            }
        }
    }

    @Test func countsAreGroupedAsInFoliosLanguage() {
        defer { try? FileManager.default.removeItem(at: root) }
        let language = L10n.language
        defer { L10n.language = language }
        L10n.language = .english
        #expect(Texts.photoCount(2081) == "2,081 photos")
        #expect(Texts.photoCount(1200, of: 2081) == "1,200 of 2,081 photos")
        L10n.language = .german
        #expect(Texts.photoCount(2081) == "2.081 Fotos")
        #expect(Texts.position(3, of: 2081) == "3 von 2.081")
    }

    /// The groups go by size, first and last megabyte. Nobody has compared the whole files yet.
    @Test func duplicatesArePossibleOnesUntilComparedInFull() {
        defer { try? FileManager.default.removeItem(at: root) }
        let language = L10n.language
        defer { L10n.language = language }
        L10n.language = .english
        #expect(Texts.duplicateGroups(files: 2400, groups: 1200) == "2,400 possible duplicates in 1,200 groups")
        #expect(Texts.duplicateGroups(files: 2, groups: 1) == "2 possible duplicates")
        L10n.language = .german
        #expect(Texts.duplicateGroups(files: 2400, groups: 1200) == "2.400 mögliche Duplikate in 1.200 Gruppen")
        #expect(Texts.duplicateGroups(files: 2, groups: 1) == "2 mögliche Duplikate")
    }

    @Test(arguments: DevelopSection.allCases)
    func resettingADevelopSectionLeavesTheOthersAlone(section: DevelopSection) {
        var edited = DevelopSettings()
        edited.whiteBalance = .init(temperature: 7250, tint: 12)
        edited.tone.exposure = 1
        edited.tone.vibrance = 35
        edited.monochrome.mode = .monochrome
        edited.curve[.luma] = [.init(x: 0, y: 0.1), .init(x: 1, y: 1)]
        edited.hsl[.red].hue = 20
        edited.detail.sharpenAmount = 75
        edited.masks = [.init(kind: .radial), .init(kind: .brush)]
        edited.crop = .init()
        edited.crop?.angle = 3
        var reset = edited
        section.reset(&reset)
        #expect(section.isEdited(edited))
        #expect(!section.isEdited(reset))
        for other in DevelopSection.allCases where other != section { #expect(other.isEdited(reset)) }
        #expect(reset.crop == edited.crop)
        #expect(!section.isEdited(DevelopSettings()))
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

    private func openDevelopStripes() async throws -> DevelopModel {
        let url = root.appending(path: "patches.png")
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: nil, width: 256, height: 128, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        // Fine, low-contrast red stripes exercise both a hue range and the detail filters.
        for x in 0..<256 {
            context.setFillColor(red: x % 4 < 2 ? 0.6 : 0.74, green: 0.24, blue: 0.24, alpha: 1)
            context.fill(CGRect(x: x, y: 0, width: 1, height: 128))
        }
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
        try #require(CGImageDestinationFinalize(destination))
        let task = try #require(model.startImport([url]))
        await task.value
        await model.importCompletion?.value
        await model.previewTask?.value
        try await until { model.items.contains { $0.fileName == "patches.png" } }
        let photo = try #require(model.items.first { $0.fileName == "patches.png" })
        model.select([photo.id], clicked: photo.id)
        model.setViewMode(.develop)
        let develop = model.develop
        try await until { develop.picture != nil }
        return develop
    }

    @Test func recordingTheProcessIsExplicitAndUndoable() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let develop = try await openDevelopStripes()
        await model.pendingWrite?.value
        var saved: [DevelopSettings] = []
        develop.save = { _, settings in saved.append(settings) }
        let legacy = DevelopSettings(storedJSON: #"{"tone":{"exposure":1}}"#)
        develop.apply("Legacy") { $0 = legacy }
        saved.removeAll()
        let undo = UndoManager()
        undo.groupsByEvent = false
        develop.undoManager = undo
        develop.reviewVersion()
        #expect(develop.reviewingVersion)
        develop.finishVersionReview(confirm: false)
        #expect(saved.isEmpty && !undo.canUndo)
        #expect(develop.settings == legacy)
        develop.reviewVersion()
        undo.beginUndoGrouping()
        develop.finishVersionReview(confirm: true)
        undo.endUndoGrouping()
        let explicit = develop.settings
        #expect(!explicit.canRecordVersion && explicit.process == legacy.process)
        #expect(explicit.json.contains(#""process_version":1"#))
        undo.undo()
        #expect(develop.settings == legacy)
        undo.redo()
        #expect(saved == [explicit, legacy, explicit])
    }

    @Test func doubleClickResetsOnlyTheDevelopSlider() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let develop = try await openDevelopStripes()
        await model.pendingWrite?.value
        var saved: [DevelopSettings] = []
        develop.save = { _, settings in saved.append(settings) }
        develop.apply("Details") {
            $0.detail.sharpenAmount = 75
            $0.detail.sharpenRadius = 1.8
            $0.tone.vibrance = 35
            $0.whiteBalance = .init(temperature: 7250, tint: 12)
        }
        let original = develop.settings
        saved.removeAll()
        let undo = UndoManager()
        undo.groupsByEvent = false
        develop.undoManager = undo

        _ = NSApplication.shared
        let suite = UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        prefs.set(false, forKey: "develop.open.tone")
        prefs.set(true, forKey: "develop.open.detail")
        let content = NSHostingView(rootView: DevelopPanel().environment(model).defaultAppStorage(prefs))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 800),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = content
        window.setFrameOrigin(NSPoint(x: -3000, y: -3000))
        window.orderBack(nil)
        defer { window.orderOut(nil); window.contentView = nil }
        window.display()

        func tracks(_ view: NSView) -> [NSSlider] {
            if let slider = view as? NSSlider { return [slider] }
            return view.subviews.flatMap { tracks($0) }
        }
        func track(_ name: String) throws -> NSSlider {
            try #require(tracks(content).first { $0.accessibilityLabel() == name })
        }
        func mouse(_ type: NSEvent.EventType, on slider: NSSlider, at x: CGFloat = 0.5, count: Int = 1) throws {
            let point = slider.convert(NSPoint(x: x * slider.bounds.width, y: slider.bounds.midY), to: nil)
            let event = try #require(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: count, clickCount: count, pressure: 1))
            window.sendEvent(event)
        }
        func click(_ slider: NSSlider, count: Int = 2) throws {
            for n in 1...count {
                try mouse(.leftMouseDown, on: slider, count: n)
                try mouse(.leftMouseUp, on: slider, count: n)
            }
        }
        try await until { tracks(content).contains { $0.accessibilityLabel() == "Radius" } }
        let sharpening = try track(L10n.text("Schärfen", en: "Sharpening"))
        let radius = try track("Radius")
        undo.beginUndoGrouping()
        try click(sharpening)
        undo.endUndoGrouping()
        var expected = original
        expected.detail.sharpenAmount = 0
        #expect(develop.settings == expected)
        #expect(saved == [expected])
        try await until { !radius.isEnabled && sharpening.doubleValue == 0 }
        // A second reset at the default must leave the undo stack alone.
        try click(sharpening)
        #expect(saved.count == 1)
        undo.undo()
        #expect(develop.settings == original)
        #expect(!undo.canUndo)
        undo.redo()
        #expect(develop.settings == expected)
        undo.undo()
        develop.undoManager = nil
        try await until { radius.isEnabled }
        try click(radius)
        #expect(develop.settings.detail.sharpenRadius == 1)
        #expect(develop.settings.detail.sharpenAmount == 75)
        try click(track(L10n.text("Dynamik", en: "Vibrance")))
        #expect(develop.settings.tone.vibrance == 0)
        try click(track(L10n.text("Temperatur", en: "Temperature")))
        #expect(develop.whiteBalance.temperature == develop.source?.startingWhiteBalance.temperature)
        #expect(develop.whiteBalance.tint == 12)
        try click(track(L10n.text("Tönung", en: "Tint")))
        #expect(develop.settings.whiteBalance == nil)
        // A single track click still sets a value and saves it.
        try click(sharpening, count: 1)
        try await until {
            (45...55).contains(develop.settings.detail.sharpenAmount) && saved.last == develop.settings
        }

        // Dragging updates the preview continuously, with one save on release.
        let prior = saved.count
        try mouse(.leftMouseDown, on: sharpening)
        try mouse(.leftMouseDragged, on: sharpening, at: 0.75)
        // AppKit can release the pending click and drag on the next run loop.
        // Require a live change before sending mouse-up.
        try await until { develop.settings.detail.sharpenAmount > 65 }
        let dragged = develop.settings.detail.sharpenAmount
        #expect(saved.count == prior)
        try mouse(.leftMouseUp, on: sharpening, at: 0.75)
        #expect(saved.count == prior + 1)
        let right = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [.numericPad, .function],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: "\u{F703}", charactersIgnoringModifiers: "\u{F703}", isARepeat: false, keyCode: 124))
        sharpening.keyDown(with: right)
        #expect(develop.settings.detail.sharpenAmount == dragged + 1)
        #expect(saved.last == develop.settings)
    }

    @Test func drawingAndPaintingChangeOnlyTheirOwnMask() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let develop = try await openDevelopStripes()
        develop.apply("Add") {
            $0.masks = [.init(kind: .linear), .init(kind: .radial), .init(kind: .brush), .init(kind: .brush)]
        }
        let masks = develop.settings.masks
        develop.drawingGradientID = masks[0].id
        develop.drawGradient(from: CGPoint(x: 0.25, y: 0.125), to: CGPoint(x: 0.75, y: 0.5))
        develop.drawingGradientID = masks[1].id
        develop.drawGradient(from: CGPoint(x: 0.5, y: 0.5), to: CGPoint(x: 0.25, y: 0.75))
        develop.paintingMaskID = masks[3].id
        develop.brushSize = 0.1
        develop.beginStroke(at: CGPoint(x: 0.25, y: 0.5), erases: false)
        develop.continueStroke(to: CGPoint(x: 0.75, y: 0.5))
        // Too close to the last point to change anything.
        develop.continueStroke(to: CGPoint(x: 0.751, y: 0.5))
        develop.endStroke()

        var expected = masks
        (expected[0].x1, expected[0].y1, expected[0].x2, expected[0].y2) = (0.25, 0.125, 0.75, 0.5)
        (expected[1].x1, expected[1].y1, expected[1].x2, expected[1].y2) = (0.5, 0.5, 0.25, 0.25)
        #expect(develop.settings.masks[0] == expected[0])
        #expect(develop.settings.masks[1] == expected[1])
        #expect(develop.settings.masks[2] == expected[2])
        let strokes = develop.settings.masks[3].strokes
        #expect(strokes.count == 1)
        #expect(strokes.first?.points.map(\.x) == [0.25, 0.75])

        // Resetting the section takes every mask away, the one being painted too.
        develop.drawingGradientID = masks[0].id
        develop.apply("Reset") { DevelopSection.masks.reset(&$0) }
        #expect(develop.settings.masks.isEmpty)
        #expect(develop.paintingMaskID == nil)
        #expect(develop.drawingGradientID == nil)

        // Without a crop the frame is the whole picture.
        #expect(develop.settings.crop == nil)
        #expect(develop.frameSize == develop.source?.size)
        await model.pendingWrite?.value
    }

    @Test(arguments: DevelopSettings.LocalAdjustment.Kind.allCases)
    func maskSlidersShowSetAndResetTheirOwnValue(kind: DevelopSettings.LocalAdjustment.Kind) async throws {
        typealias Mask = DevelopSettings.LocalAdjustment
        struct Editor: View {
            @Environment(AppModel.self) var model
            var body: some View {
                VStack { if let mask = model.develop.settings.masks.last { MaskEditor(mask: mask) } }
            }
        }
        struct Expected {
            var name: String, key: WritableKeyPath<Mask, Double>, range: ClosedRange<Double>, neutral: Double
            var scale = 1.0, keepsPreview = true
        }
        defer { try? FileManager.default.removeItem(at: root) }
        let develop = try await openDevelopStripes()
        develop.apply("Add") { $0.masks = [.init(kind: kind), .init(kind: kind)] }
        let untouched = develop.settings.masks[0]
        let id = develop.settings.masks[1].id

        _ = NSApplication.shared
        let content = NSHostingView(rootView: Editor().environment(model))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 1400),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = content
        window.setFrameOrigin(NSPoint(x: -3000, y: -3000))
        window.orderBack(nil)
        defer { window.orderOut(nil); window.contentView = nil }
        window.display()
        func tracks(_ view: NSView) -> [NSSlider] {
            if let slider = view as? NSSlider { return [slider] }
            return view.subviews.flatMap { tracks($0) }
        }
        func track(_ name: String) -> NSSlider? { tracks(content).first { $0.accessibilityLabel() == name } }

        var sliders = [
            Expected(name: L10n.text("Belichtung", en: "Exposure"), key: \.exposure, range: -4...4, neutral: 0, keepsPreview: false),
            Expected(name: L10n.text("Kontrast", en: "Contrast"), key: \.contrast, range: -100...100, neutral: 0, keepsPreview: false),
            Expected(name: L10n.text("Sättigung", en: "Saturation"), key: \.saturation, range: -100...100, neutral: 0, keepsPreview: false),
            Expected(name: L10n.text("Wärme", en: "Warmth"), key: \.warmth, range: -100...100, neutral: 0, keepsPreview: false),
            Expected(name: L10n.text("Deckkraft", en: "Opacity"), key: \.effect.opacity, range: 0...100, neutral: 100, keepsPreview: false),
        ]
        switch kind {
        case .linear:
            sliders += [
                Expected(name: L10n.text("Anfang X", en: "Start X"), key: \.x1, range: 0...100, neutral: 50, scale: 100),
                Expected(name: L10n.text("Anfang Y", en: "Start Y"), key: \.y1, range: 0...100, neutral: 0, scale: 100),
                Expected(name: L10n.text("Ende X", en: "End X"), key: \.x2, range: 0...100, neutral: 50, scale: 100),
                Expected(name: L10n.text("Ende Y", en: "End Y"), key: \.y2, range: 0...100, neutral: 50, scale: 100),
            ]
        case .radial:
            sliders += [
                Expected(name: L10n.text("Mitte X", en: "Center X"), key: \.x1, range: 0...100, neutral: 50, scale: 100),
                Expected(name: L10n.text("Mitte Y", en: "Center Y"), key: \.y1, range: 0...100, neutral: 50, scale: 100),
                Expected(name: L10n.text("Breite", en: "Width"), key: \.x2, range: 2...100, neutral: 30, scale: 100),
                Expected(name: L10n.text("Höhe", en: "Height"), key: \.y2, range: 2...100, neutral: 30, scale: 100),
            ]
        default: break
        }
        if [.radial, .sky, .brush].contains(kind) {
            sliders.append(Expected(name: L10n.text("Weiche Kante", en: "Feather"), key: \.feather, range: 0...100, neutral: 50))
        }

        for slider in sliders {
            try await until { track(slider.name) != nil }
            let shown = try #require(track(slider.name))
            #expect(shown.minValue == slider.range.lowerBound && shown.maxValue == slider.range.upperBound, "\(slider.name)")
            for reset in [false, true] {
                develop.maskPreviewID = id
                let before = develop.settings.masks[1]
                let value = reset ? slider.neutral : (slider.range.upperBound * 0.75).rounded()
                if reset {
                    shown.perform(try #require(shown.gestureRecognizers.first?.action))
                } else {
                    shown.doubleValue = value
                    shown.sendAction(shown.action, to: shown.target)
                    // Only the panel can move it back, once it shows the new settings.
                    shown.doubleValue = slider.range.lowerBound
                }
                var expected = before
                expected[keyPath: slider.key] = value / slider.scale
                #expect(develop.settings.masks == [untouched, expected], "\(slider.name), reset: \(reset)")
                #expect((develop.maskPreviewID == id) == slider.keepsPreview, "\(slider.name)")
                try await until { shown.doubleValue == value }
            }
        }
        await model.pendingWrite?.value
    }

    @Test func sliderResetWithOfflineRawUsesRecordedCameraValues() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try await openDevelopStripes()
        var detail = try #require(model.focusedDetail)
        let smart = catalog.previews.smartURL(for: detail.uuid)
        try FileManager.default.createDirectory(at: smart.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: catalog.previews.thumbnailURL(for: detail.uuid), to: smart)
        detail.volumeUUID = UUID().uuidString
        var edits = DevelopSettings()
        edits.whiteBalance = .init(temperature: 7000, tint: 22, asShotTemperature: 4775.5, asShotTint: -4.25)
        detail.editJSON = edits.json
        let offline = DevelopModel()
        offline.open(detail, previews: catalog.previews)
        defer { offline.close() }
        try await until { offline.status == .ready }
        #expect(offline.usesSmartPreview)
        let start = offline.startingWhiteBalance
        #expect(start.temperature == 4775.5)
        #expect(start.tint == -4.25)
        offline.setWhiteBalance(temperature: start.temperature)
        #expect(offline.whiteBalance.temperature == 4775.5)
        #expect(offline.whiteBalance.tint == 22)
        offline.setWhiteBalance(tint: start.tint)
        #expect(offline.settings.isNeutral)
        #expect(offline.whiteBalance == start)
        offline.setWhiteBalance(tint: 8)
        #expect(offline.whiteBalance.asShotTemperature == 4775.5)
        #expect(offline.whiteBalance.asShotTint == -4.25)
    }

    @Test func skySelectionLeavesPhotosWithoutSkyUnedited() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let develop = try await openDevelopStripes()
        let original = develop.settings
        let result = await develop.selectSky()
        #expect(result == nil)
        #expect(develop.skySelection == .empty)
        #expect(develop.settings == original)
        #expect(develop.maskPreviewID == nil)
        develop.apply("Add") { $0.masks.append(.init(kind: .brush)) }
        #expect(develop.skySelection == .idle)
        develop.close()
        #expect(develop.skySelection == .idle)
        await model.pendingWrite?.value
    }

    @Test func luminosityPreviewIsTemporaryAndEndsOnAdjustment() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let develop = try await openDevelopStripes()
        let mask = DevelopSettings.LocalAdjustment(kind: .luminosity)
        develop.apply("Add") { $0.masks = [mask] }
        let saved = develop.settings
        develop.showsOriginal = true
        develop.maskPreviewID = mask.id
        try await until { develop.displayingMask }
        #expect(!develop.showsOriginal)
        #expect(develop.settings == saved)
        develop.apply("Level", keepingMaskPreview: true) { $0.masks[0].level = 3 }
        #expect(develop.maskPreviewID == mask.id)
        develop.change { $0.masks[0].exposure = -1 }
        develop.commit()
        try await until { !develop.displayingMask }
        #expect(develop.maskPreviewID == nil)
        develop.maskPreviewID = mask.id
        develop.apply("Remove") { $0.masks.removeAll() }
        #expect(develop.maskPreviewID == nil)
        await model.pendingWrite?.value
    }

    @Test func tonalSamplingAndBlendAuditionStayInDevelop() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let d = try await openDevelopStripes()
        var mask = DevelopSettings.LocalAdjustment(kind: .luminosity)
        mask.selection.source = .hue
        d.apply("Add") { $0.monochrome.mode = .monochrome; $0.masks = [mask] }
        d.preview(mask.id, as: .sample)
        try await until { d.sampleReady }
        d.sampleMask(at: .init(x: 0.5, y: 0.5))
        let hue = d.settings.masks[0].selection.hue
        #expect(hue < 6 || hue > 354)
        #expect(d.maskDisplay == .overlay)
        d.apply("Luminance") { $0.masks[0].selection.source = .luminance }
        d.preview(mask.id, as: .sample)
        try await until { d.sampleReady }
        d.sampleMask(at: .init(x: 0.25, y: 0.75))
        #expect(d.settings.masks[0].selection.shape == .zone)
        #expect((25...56).contains(d.settings.masks[0].selection.center))
        let saved = d.settings
        d.audition = (mask.id, .multiply, 65)
        try await until { !d.displayingMask }
        #expect(d.settings == saved)
        d.audition = nil
        try await until { d.displayingMask }
        #expect(d.settings == saved)
        await model.pendingWrite?.value
    }

    @Test func developUpdatesPictureForCurveColorAndSharpening() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let develop = try await openDevelopStripes()
        let initial = try #require(develop.picture)
        let pixels = try #require(initial.dataProvider?.data as Data?)
        func edit(_ name: String, _ apply: (inout DevelopSettings) -> Void) async throws {
            develop.showsOriginal = true
            try await until { develop.picture?.dataProvider?.data as Data? == pixels }
            let previous = develop.picture
            develop.apply(name) { settings in
                settings = DevelopSettings()
                apply(&settings)
            }
            #expect(!develop.showsOriginal)
            try await until { develop.picture !== previous && develop.picture?.dataProvider?.data as Data? != pixels }
            let changed = try #require(develop.picture?.dataProvider?.data as Data?)
            #expect(changed != pixels, "\(name)")
        }
        try await edit("Curve") {
            $0.curve[.luma] = [.init(x: 0, y: 0), .init(x: 0.5, y: 0.22), .init(x: 1, y: 1)]
        }
        try await edit("HSL") { $0.hsl[.red].saturation = -100 }
        try await edit("Detail") { $0.detail.sharpenAmount = 100 }
        await model.pendingWrite?.value
    }

    @Test func panelEdgesResizeIndependentlyAndRestoreInANewWindow() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        _ = NSApplication.shared
        let suite = UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        prefs.set(true, forKey: PanelKey.gridFilmstrip)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1320, height: 806),
                              styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        defer { window.contentView = nil }
        func reopen() {
            window.contentView = NSHostingView(rootView: ContentView().environment(model).defaultAppStorage(prefs))
        }
        func grips(_ view: NSView) -> [PanelGrip] {
            if let grip = view as? PanelGrip { return [grip] }
            return view.subviews.flatMap { grips($0) }
        }
        func grip(_ edge: PanelEdge) -> PanelGrip? {
            guard let view = window.contentView else { return nil }
            view.layoutSubtreeIfNeeded()
            return grips(view).first { $0.edge == edge }
        }
        func drag(_ edge: PanelEdge, dx: CGFloat, dy: CGFloat) throws {
            let divider = try #require(grip(edge))
            func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) throws -> NSEvent {
                try #require(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: y), modifierFlags: [],
                                                timestamp: 0, windowNumber: window.windowNumber,
                                                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            }
            divider.mouseDown(with: try mouse(.leftMouseDown, 400, 200))
            divider.mouseDragged(with: try mouse(.leftMouseDragged, 400 + dx, 200 + dy))
            divider.mouseUp(with: try mouse(.leftMouseUp, 400 + dx, 200 + dy))
        }
        reopen()
        try await until { grip(.bottom)?.size == 94 }
        let left = try #require(grip(.left)?.size)
        let right = try #require(grip(.right)?.size)
        try drag(.left, dx: 52, dy: 8)
        try drag(.right, dx: -37, dy: 8)
        try drag(.bottom, dx: 5, dy: 60)
        func restored() -> Bool {
            grip(.left)?.size == left + 52 && grip(.right)?.size == right + 37 && grip(.bottom)?.size == 154
        }
        try await until { restored() }
        window.setContentSize(NSSize(width: 900, height: 600))
        try await until { (grip(.left)?.size ?? 0) < left + 52 }
        window.setContentSize(NSSize(width: 1320, height: 806))
        reopen()
        try await until { restored() }
        try drag(.bottom, dx: 0, dy: -1000)
        try await until { grip(.bottom)?.size == 76 }
    }

    @Test func rapidLoupeChangesDuringImportKeepTheLastPhoto() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let targets = root.appending(path: "Targets")
        let batch = root.appending(path: "Batch")
        try await PictureWork.run {
            for folder in [targets, batch] {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            }
            try writeImage(targets.appending(path: "first.jpg"), gray: 0.2, width: 800)
            try writeImage(targets.appending(path: "last.jpg"), gray: 0.8, width: 1200)
            let seed = batch.appending(path: "0.jpg")
            try writeImage(seed, gray: 0.6, width: 1600)
            for i in 1...65 { try FileManager.default.copyItem(at: seed, to: batch.appending(path: "\(i).jpg")) }
        }
        _ = try await Importer(catalog: catalog).addFolder(targets)
        try await until { model.items.count == 4 }
        let photos = try ["first.jpg", "last.jpg"].map { name in
            try #require(model.items.first { $0.fileName == name })
        }
        let details = try await catalog.dbPool.read { db in
            try photos.map { try PhotoDetail.fetch(db, assetId: $0.id) }
        }
        let view = LoupeNSView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        let layer = try #require(view.subviews.compactMap { $0 as? NSScrollView }.first?.documentView?.layer)
        let task = try #require(model.startImport([batch]))
        for i in 0..<32 {
            view.show(photo: photos[i % 2], detail: details[i % 2], previews: catalog.previews)
            await Task.yield()
        }
        await task.value
        await model.importCompletion?.value
        await model.previewTask?.value
        #expect(model.importProgress?.imported == 66)
        try await until {
            guard let image = layer.contents else { return false }
            return (image as! CGImage).width == 1200
        }
        view.cancelLoads()
    }

    /// Reading the preview needs only the photo, so it does not wait for the catalog. What
    /// was read counts only if no other preview has taken its place by then.
    @Test(arguments: ["kept", "replaced", "removed"])
    func loupeReadsThePreviewBeforeTheDetailsArrive(_ change: String) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appending(path: "photo.jpg")
        try writeImage(url, gray: 0.4, width: 1200)
        await model.startImport([url])?.value
        await model.importCompletion?.value
        await model.previewTask?.value
        try await until { model.items.contains { $0.fileName == "photo.jpg" } }
        let photo = try #require(model.items.first { $0.fileName == "photo.jpg" })
        let detail = try #require(try await catalog.dbPool.read { try PhotoDetail.fetch($0, assetId: photo.id) })
        let previews = catalog.previews
        let file = previews.url(for: photo.uuid, level: .standard)
        func storePreview(width: Int) async throws {
            let picture = root.appending(path: "\(width).png")
            try writeImage(picture, gray: 0.6, width: width)
            try await PictureWork.run {
                let source = try #require(CGImageSourceCreateWithURL(picture as CFURL, nil))
                let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
                try PreviewRenderer.store(DecodedImage(image), as: .standard, for: photo.uuid, in: previews)
            }
        }
        func lastUse() -> Date? {
            (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
        }
        try await storePreview(width: 640)
        try FileManager.default.setAttributes([.modificationDate: Date.distantPast], ofItemAtPath: file.path)
        let before = try #require(lastUse())

        let view = LoupeNSView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        defer { view.cancelLoads() }
        let layer = try #require(view.subviews.compactMap { $0 as? NSScrollView }.first?.documentView?.layer)
        func shownWidth() -> Int? { layer.contents.map { ($0 as! CGImage).width } }
        view.show(photo: photo, detail: nil, previews: previews)
        try await until { lastUse().map { $0 > before } ?? false }
        // Whether the preview is up to date is for the details to say.
        #expect(shownWidth() != 640)

        switch change {
        case "replaced": try await storePreview(width: 480)
        case "removed": previews.remove([.standard], for: photo.uuid)
        default: break
        }
        view.show(photo: photo, detail: detail, previews: previews)
        let expected = ["kept": 640, "replaced": 480, "removed": 1200][change]
        try await until { shownWidth() == expected }
    }

    @Test func loupeZoomFitAndBackgroundStayIndependent() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appending(path: "large.jpg")
        try writeImage(url, gray: 0.4, width: 2400)
        let task = try #require(model.startImport([url]))
        await task.value
        await model.importCompletion?.value
        await model.previewTask?.value
        try await until { model.items.contains { $0.fileName == "large.jpg" } }
        let photo = try #require(model.items.first { $0.fileName == "large.jpg" })
        model.select([photo.id], clicked: photo.id)
        model.perform(.zoom(.zoomIn))
        #expect(model.viewMode == .loupe)
        try await until { model.focusedDetail?.id == photo.id }
        let view = LoupeNSView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        let scroll = try #require(view.subviews.compactMap { $0 as? NSScrollView }.first)
        view.show(photo: photo, detail: model.focusedDetail, previews: catalog.previews)
        let fit = scroll.magnification
        view.requestZoom(model.loupeZoom)
        let zoomed = scroll.magnification
        #expect(zoomed > fit)
        view.requestZoom(model.loupeZoom)
        view.setBackground(white: true)
        #expect(scroll.backgroundColor == .white)
        #expect(scroll.magnification == zoomed)
        view.requestZoom(LoupeZoomRequest(action: .out))
        #expect(scroll.magnification < zoomed)
        view.requestZoom(LoupeZoomRequest(action: .fit))
        view.setBackground(white: false)
        #expect(scroll.backgroundColor == .black)
        #expect(abs(scroll.magnification - fit) < 0.001)
        view.setFrameSize(CGSize(width: 300, height: 225))
        view.layoutSubtreeIfNeeded()
        #expect(scroll.magnification < fit)
    }

    @Test func clippingWarningsMarkOnlyEnabledChannelsAndKeepSourcePixels() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let bitmap = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        let context = try #require(CGContext(data: nil, width: 3, height: 1, bitsPerComponent: 8,
                                             bytesPerRow: 12, space: RenderEngine.displayP3, bitmapInfo: bitmap))
        let pixels: [UInt8] = [0, 10, 20, 255, 40, 100, 160, 255, 10, 255, 120, 255]
        let pointer = try #require(context.data)
        pixels.withUnsafeBytes { pointer.copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
        let source = RenderedImage(try #require(context.makeImage()))
        for shadows in [false, true] {
            for highlights in [false, true] {
                let result = await ClippingWarnings(shadows: shadows, highlights: highlights).marked(source)
                let bytes = try #require(result.image.dataProvider?.data as Data?)
                #expect(Array(bytes[0..<4]) == (shadows ? [0, 0, 255, 255] : Array(pixels[0..<4])))
                #expect(Array(bytes[4..<8]) == Array(pixels[4..<8]))
                #expect(Array(bytes[8..<12]) == (highlights ? [255, 0, 0, 255] : Array(pixels[8..<12])))
            }
        }
        #expect(source.image.dataProvider?.data as Data? == Data(pixels))
    }

    @Test func rotationKeepsEachCropAndLoupeTurnsOnlyTheFocusedPhoto() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.library.isCurrent }
        let ids = ids
        var settings = DevelopSettings()
        settings.crop = .init(x: 0.125, y: 0.25, w: 0.5, h: 0.25, angle: 5)
        settings.tone.exposure = 1
        let before = settings
        try await catalog.dbPool.write { db in try Edit.save(db, assetId: ids[0], settings: before) }
        func read(_ index: Int) async throws -> DevelopSettings {
            try await catalog.dbPool.read { db in try Edit.settings(db, assetId: ids[index]) ?? DevelopSettings() }
        }
        let manager = UndoManager()
        manager.groupsByEvent = false
        model.undoManager = manager
        model.select(Set(ids), clicked: ids[1])
        manager.beginUndoGrouping()
        model.perform(.rotate(.right))
        manager.endUndoGrouping()
        await model.pendingWrite?.value
        settings.crop = .init(x: 0.5, y: 0.125, w: 0.25, h: 0.5, angle: 5, turns: 1)
        #expect(try await read(0) == settings)
        #expect(try await read(1).crop?.turns == 1)
        model.setViewMode(.loupe)
        manager.beginUndoGrouping()
        model.perform(.rotate(.left))
        manager.endUndoGrouping()
        await model.pendingWrite?.value
        #expect(try await read(0) == settings)
        #expect(try await read(1).isNeutral)
        manager.undo()
        manager.undo()
        await model.pendingWrite?.value
        #expect(try await read(0) == before)
        #expect(try await read(1).isNeutral)
        await model.editRenderTask?.value
    }

    @Test func colorLabelsFilterRoundTripAndUndoIndependently() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.library.isCurrent }
        let ids = ids
        model.select([ids[0]], clicked: ids[0])
        for color in PhotoColor.allCases {
            model.perform(.colorLabel(color))
            await model.pendingWrite?.value
            let filter = PhotoFilter(colorLabel: color)
            let rule = try JSONDecoder().decode(PhotoFilter.self, from: JSONEncoder().encode(filter))
            #expect(rule == filter)
            #expect(rule.narrowsWithinScope)
            let photos = try await catalog.dbPool.read { db in
                try GridPhoto.fetchGrid(db, filter: rule, collapsingStacks: true)
            }
            #expect(photos.count == (color == .unlabeled ? 2 : 1))
            #expect(photos.allSatisfy { $0.flag == .rejected && $0.rating == 0 && $0.colorLabel == color })
        }
        let manager = UndoManager()
        manager.groupsByEvent = false
        model.undoManager = manager
        model.select(Set(ids), clicked: ids[0])
        manager.beginUndoGrouping()
        model.perform(.colorLabel(.unlabeled))
        manager.endUndoGrouping()
        await model.pendingWrite?.value
        try await until { model.items.allSatisfy { $0.colorLabel == .unlabeled } }
        model.select([ids[1]], clicked: ids[1])
        manager.undo()
        await model.pendingWrite?.value
        try await until { model.photo(withID: ids[0])?.colorLabel == .cyan }
        #expect(model.photo(withID: ids[1])?.colorLabel == .unlabeled)
        #expect(try JSONDecoder().decode(PhotoFilter.self, from: Data("{}".utf8)).colorLabel == nil)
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
                LibraryFooter(gridSize: .constant(140), gridWidth: 700).environment(model)
            })
            #expect(footer.fittingSize.width <= 900)
        }
    }

    private func displayedLevel(_ row: GridPhoto) async throws -> CGFloat {
        let url = catalog.previews.thumbnailURL(for: row.uuid)
        let image = await ThumbnailLoader.shared.image(for: url, stamp: row.renderStamp)
        let data = try #require(image?.tiffRepresentation)
        let color = try #require(NSBitmapImageRep(data: data)?.colorAt(x: 10, y: 10)?.usingColorSpace(.deviceRGB))
        return color.redComponent
    }

    @Test func theSidebarFollowsTheCatalog() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        model.observeCatalog()
        try await until { model.folders.map(\.assetCount) == [2] && model.cleanup.rejectedCount == 2 }
        #expect(model.presets.isEmpty)

        try await catalog.dbPool.write { [ids] db in
            _ = try Folder.findOrCreate(db, volumeId: try #require(try Int64.fetchOne(db, sql: "SELECT id FROM volume")), path: "Later")
            try Keyword.assign(db, paths: [["Places", "Iceland"]], to: ids)
            try DevelopPreset.save(db, name: "Soft", settings: DevelopSettings())
        }
        try await until { model.folders.count == 2 && model.presets.map(\.name) == ["Soft"] }
        try await until { model.keywords.contains { $0.name == "Iceland" } }
        #expect(model.errorMessage == nil)
    }

    @Test func unsupportedEditsAreReadOnlyInDevelopAndBulkCommands() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let protected = ids[1]
        let normal = ids[0]
        let text = #"{"process_version":29,"future":{"tone":42}}"#
        let recipe = try #require(DevelopSettings(json: text))
        let detail = try await catalog.dbPool.write { db in
            try Edit.adopt(db, assetId: protected, settings: recipe)
            var previous = DevelopSettings()
            previous.tone.exposure = 1
            try Edit.adopt(db, assetId: protected, settings: previous)
            try Edit.save(db, assetId: normal, settings: previous)
            return try PhotoDetail.fetch(db, assetId: protected)
        }
        let develop = model.develop
        develop.open(try #require(detail), previews: catalog.previews)
        #expect(develop.status == .unsupported(.unsupportedVersion(29)))
        #expect(develop.source == nil)
        develop.apply("Reset") { $0 = DevelopSettings() }
        #expect(develop.settings.json == text)
        develop.close()
        #expect(model.pendingWrite == nil)

        let targets = [normal, protected]
        let changes: [LibraryChange] = [.paste(targets, .init()), .rotate(targets, .right), .settings(targets, [:])]
        for change in changes {
            await #expect(throws: DevelopSettings.CompatibilityError.self) {
                try await catalog.dbPool.write { db in _ = try change.apply(db) }
            }
            let (kept, unchanged) = try await catalog.dbPool.read { db in
                (try Edit.settings(db, assetId: protected), try Edit.settings(db, assetId: normal))
            }
            #expect(kept?.json == text)
            #expect(unchanged?.tone.exposure == 1)
        }
        await #expect(throws: DevelopSettings.CompatibilityError.self) {
            try await catalog.dbPool.write { db in try Edit.save(db, assetId: protected, settings: .init()) }
        }
    }

    @Test func presetsThatCannotBeReadAreReported() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await catalog.dbPool.write { db in try db.drop(table: "developPreset") }
        model.observeCatalog()
        try await until { model.errorMessage?.contains("developPreset") == true }
    }

    @Test func presetsAreKeptInTheSharedListAndCopiedToTheCatalog() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let shared = try SharedSettings(url: root.appending(path: "Shared.sqlite"))
        let model = AppModel(catalog: catalog, shared: shared)
        model.observeCatalog()
        try await until { model.library.isCurrent && model.items.count == 2 }
        var settings = DevelopSettings()
        settings.tone.contrast = 25
        try await catalog.dbPool.write { [ids, settings] db in
            try Edit.save(db, assetId: ids[0], settings: settings)
        }

        model.select([ids[0]], clicked: ids[0])
        model.savePreset(named: "Soft")
        try await until { model.presets.map(\.name) == ["Soft"] }
        #expect(model.presets.first?.settings.tone.contrast == 25)
        await model.pendingWrite?.value
        #expect(try await catalog.dbPool.read(DevelopPreset.fetchAll).map(\.name) == ["Soft"])

        // Another catalog finds it, and what is deleted there is gone here.
        let other = try Catalog(url: root.appending(path: "Other.folio"))
        try shared.join(other)
        let second = AppModel(catalog: other, shared: shared)
        second.observeCatalog()
        try await until { second.presets.map(\.name) == ["Soft"] }
        second.deletePreset(try #require(second.presets.first))
        await second.pendingWrite?.value
        try await until { model.presets.isEmpty }
        #expect(try await other.dbPool.read(DevelopPreset.fetchAll).isEmpty)
        #expect(model.errorMessage == nil && second.errorMessage == nil)
    }

    @Test func developersChangedInTheSettingsReachTheOtherCatalog() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let shared = try SharedSettings(url: root.appending(path: "Shared.sqlite"))
        let other = try Catalog(url: root.appending(path: "Other.folio"))
        try await catalog.dbPool.write { db in
            for name in ["First", "Second"] {
                var developer = ExternalDeveloper(name: name, appPath: "/Applications/\(name).app")
                try developer.insert(db)
            }
        }
        try shared.join(catalog)
        try shared.join(other)
        let model = AppModel(catalog: catalog, shared: shared)
        model.observeCatalog()
        try await until { model.developers.map(\.name) == ["First", "Second"] }

        var changed = model.developers[0]
        changed.outputPath = "Developed"
        model.save(changed)
        model.removeDeveloper(model.developers[1])
        await model.pendingWrite?.value
        try await until { model.developers == [changed] }

        try shared.join(other)
        let there = try await other.dbPool.read(ExternalDeveloper.fetchAll)
        #expect(there.map(\.name) == ["First"] && there.first?.outputPath == "Developed")
        #expect(model.errorMessage == nil)
    }

    @Test func aTrialCatalogLeavesTheSharedPresetsAlone() {
        #expect(CatalogSession.sharedSettingsURL([:]) == SharedSettings.defaultURL)
        #expect(CatalogSession.sharedSettingsURL(["FOLIO_CATALOG": ""]) == SharedSettings.defaultURL)
        #expect(CatalogSession.sharedSettingsURL(["FOLIO_CATALOG": "/tmp/Demo.folio"]) == nil)
        #expect(CatalogSession.sharedSettingsURL(["FOLIO_CATALOG": "/tmp/Demo.folio", "FOLIO_SHARED": "/tmp/Shared.sqlite"])?.path
            == "/tmp/Shared.sqlite")
    }

    @Test func importChangesWaitBeforeSQLAndReplacementBypassesTheWait() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let observations = CatalogObservations()
        let id = ids[0]
        let reads = Mutex(0)
        let waiting = Mutex(false)
        let fetch: @Sendable (Database) throws -> Int = { db in
            reads.withLock { $0 += 1 }
            return try Int.fetchOne(db, sql: "SELECT rating FROM asset WHERE id = ?", arguments: [id]) ?? -1
        }
        var seen: [Int] = []
        observations.observeImportChanges(in: catalog.dbPool, fetch: fetch, wait: { _ in
            waiting.withLock { $0 = true }
            try await Task.sleep(for: .seconds(120))
        }, onError: { Issue.record($0) }) { seen.append($0) }
        try await until { seen == [0] }
        for rating in 1...4 {
            try await catalog.dbPool.write { db in try Asset.setRating(db, assetIds: [id], rating: rating) }
        }
        try await until { waiting.withLock { $0 } }
        #expect(reads.withLock { $0 } == 1)
        observations.observeImportChanges(in: catalog.dbPool, fetch: fetch, onError: { Issue.record($0) }) {
            seen.append($0)
        }
        try await until { seen == [0, 4] }
        await observations.finish()
        #expect(reads.withLock { $0 } == 2)
    }

    @Test(arguments: ["success", "cancel", "failure"])
    func everyImportExitRestoresGridObservation(_ exit: String) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.library.isCurrent && model.items.count == 2 }
        let id = ids[0]
        model.select([id], clicked: id)
        let generation = model.library.generation
        let (stream, release) = AsyncStream<Void>.makeStream()
        defer { release.finish() }
        var states: [Bool] = []
        let changed = model.jobs.importActivityChanged
        model.jobs.importActivityChanged = { [weak model] in
            states.append(model?.isImporting == true)
            changed?()
        }
        let task = try #require(model.jobs.startImport(catalog: catalog, previewLevel: .thumbnail) { _, report in
            var progress = ImportProgress()
            progress.imported = 64
            report(progress)
            for await _ in stream {}
            try Task.checkCancellation()
            if exit == "failure" { throw CocoaError(.fileReadUnknown) }
            return progress
        } finished: { error in
            #expect((error != nil) == (exit == "failure"))
        })
        try await until { model.importProgress?.imported == 64 }
        let rating = InteractionTrace()
        let start = ContinuousClock.now
        rating.measure { model.perform(.rate(5)) }
        try await until { rating.published && model.photo(withID: id)?.rating == 5 }
        let rated = ContinuousClock.now
        let write = try rating.durations(from: start, to: rated, through: InteractionTrace.rating)
        #expect(write.reduce(.zero, +) == rated - start)
        #expect(model.library.generation == generation)
        let filter = InteractionTrace()
        filter.measure { model.filter.minimumRating = 5 }
        try await until { filter.published && model.library.isCurrent && model.items.map(\.id) == [id] }
        let filtered = ContinuousClock.now
        let read = try filter.durations(from: rated, to: filtered, through: InteractionTrace.grid)
        #expect(read.reduce(.zero, +) == filtered - rated)
        #expect(InteractionStage.record == nil)
        #expect(model.focusedID == id)
        let other = ids[1]
        try await catalog.dbPool.write { db in try Asset.setRating(db, assetIds: [other], rating: 5) }
        if exit == "cancel" { model.cancelImport() }
        release.finish()
        await task.value
        #expect(states == [true, false])
        try await until { model.items.map(\.id) == ids }
        #expect(model.focusedID == id)
        try await catalog.dbPool.write { db in try Asset.setRating(db, assetIds: [other], rating: 0) }
        try await until { model.items.map(\.id) == [id] }
    }

    @Test func observingTheGridReusesItsIndexUntilMembershipChanges() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.library.isCurrent && model.items.count == 2 }
        let observations = CatalogObservations()
        let initial = model.library.grid
        var latest: GridSnapshot?
        observations.observeGrid(
            in: catalog.dbPool, filter: model.filter, collapsing: model.collapsesStacks, initial: initial,
            onError: { Issue.record($0) }
        ) { latest = $0 }
        try await until { latest != nil }
        #expect(latest?.order === initial.order)
        let first = initial.rows[0].id
        try await catalog.dbPool.write { db in try Asset.setRating(db, assetIds: [first], rating: 4) }
        try await until { latest?.rows.first?.rating == 4 }
        #expect(latest?.order === initial.order)
        var filter = model.filter
        filter.minimumRating = 4
        observations.observeGrid(
            in: catalog.dbPool, filter: filter, collapsing: model.collapsesStacks, initial: initial,
            onError: { Issue.record($0) }
        ) { latest = $0 }
        try await until { latest?.rows.count == 1 }
        #expect(latest?.order !== initial.order)
        #expect(latest?.rows.first?.id == first)
        await observations.finish()
    }

    @Test func equalResultsAreReportedOnce() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let fetches = Mutex(0)
        var seen: [Int] = []
        model.observe(.people, { db in
            fetches.withLock { $0 += 1 }
            return try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM asset WHERE rating > 0") ?? 0
        }) { seen.append($1) }
        try await until { seen == [0] }

        // Written, but the number stays the same.
        let before = fetches.withLock { $0 }
        try await catalog.dbPool.write { db in try db.execute(sql: "UPDATE asset SET rating = rating") }
        try await until { fetches.withLock { $0 } > before }
        try await catalog.dbPool.write { db in try db.execute(sql: "UPDATE asset SET rating = 3") }
        try await until { seen.last == 2 }
        #expect(seen == [0, 2])
    }

    /// GRDB can read an observed query again on the writer, inside the commit that
    /// changed it. A rating then waited for the timeline and the menus of an import.
    @Test func observedQueriesLeaveTheWriterFree() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let onReader = Mutex<[Bool]>([])
        for tracking in CatalogObservations.Tracking.allCases {
            onReader.withLock { $0 = [] }
            var seen: [Int] = []
            model.observe(.people, tracking: tracking, { db in
                onReader.withLock { $0.append(db.configuration.readonly) }
                return try Int.fetchOne(db, sql: "SELECT SUM(rating) FROM asset") ?? 0
            }) { seen.append($1) }
            try await until { seen == [0] }
            try await catalog.dbPool.write { db in try db.execute(sql: "UPDATE asset SET rating = 2") }
            try await until { seen.last == 4 }
            #expect(onReader.withLock { $0.count >= 2 && $0.allSatisfy { $0 } })
            try await catalog.dbPool.write { db in try db.execute(sql: "UPDATE asset SET rating = 0") }
            try await until { seen.last == 0 }
        }
    }

    /// The rule of a smart collection decides which tables its count reads.
    @Test func aCollectionFollowsTablesItsNewRuleReads() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let id = ids[0]
        let smart = try await catalog.dbPool.write { db in
            try PhotoCollection.create(db, name: "Smart", rule: PhotoFilter(minimumRating: 1))
        }
        model.observeCatalog()
        try await until { model.collections.map(\.photoCount) == [0] }
        let keyword = try await catalog.dbPool.write { db in
            let keyword = try #require(try Keyword.findOrCreate(db, name: "Harbour"))
            try PhotoCollection.update(db, id: smart, name: "Smart", rule: PhotoFilter(keywordId: keyword))
            return keyword
        }
        try await until { model.collections.first?.rule?.keywordId == keyword }
        try await catalog.dbPool.write { db in try Keyword.assign(db, keywordId: keyword, to: [id]) }
        try await until { model.collections.map(\.photoCount) == [1] }
    }

    @Test func aNewObservationEndsTheOneBefore() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let count: @Sendable (Database) throws -> Int = { try Int.fetchOne($0, sql: "SELECT SUM(rating) FROM asset") ?? 0 }
        var old: [Int] = [], new: [Int] = []
        model.observe(.people, count) { old.append($1) }
        try await until { old == [0] }
        model.observe(.people, count) { new.append($1) }
        try await until { new == [0] }

        try await catalog.dbPool.write { db in try db.execute(sql: "UPDATE asset SET rating = 3") }
        try await until { new == [0, 6] }
        #expect(old == [0])
        #expect(model.errorMessage == nil)
        model.observe(.people, { _ -> Int in throw CocoaError(.fileReadCorruptFile) }) { _, _ in
            Issue.record("A failed observation delivered a result")
        }
        try await until { model.errorMessage != nil }
        model.errorMessage = nil
        await model.endCatalogSession()
        model.observe(.people, count) { new.append($1) }
        try await catalog.dbPool.write { db in try db.execute(sql: "UPDATE asset SET rating = 1") }
        #expect(new == [0, 6] && model.errorMessage == nil)
    }

    /// An observation keeps a database reader, so none may outlive the model.
    @Test func aModelIsFreedWhileItFollowsTheCatalog() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var other: AppModel? = AppModel(catalog: catalog)
        other?.observeCatalog()
        try await until { other?.folders.isEmpty == false && other?.library.isCurrent == true }
        weak let released = other
        other = nil
        try await until { released == nil }
    }

    @Test func aThumbnailNobodyWaitsForIsNotDecoded() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appending(path: "thumbnail.jpg")
        try writeImage(url, gray: 0.5)
        let loader = ThumbnailLoader()

        // What a grid cell does when it scrolls away.
        let passed = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await loader.image(for: url)
        }
        #expect(await passed.value == nil)

        let shown = try #require(await loader.image(for: url))
        #expect(shown.size.width == 80)
        #expect(await loader.image(for: url) === shown)
    }

    /// Straight from ImageIO, Core Animation would decode every thumbnail once more on the
    /// main thread while the grid scrolls (`PreviewRenderer.thumbnail`).
    @Test func aThumbnailReachesTheGridReadyForItsLayer() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let picture = root.appending(path: "picture.jpg")
        try writeImage(picture, gray: 0.5, width: 320)
        let uuid = "0a1b2c3d-0000-4000-8000-000000000001"
        let previews = catalog.previews
        let url = try await PictureWork.run {
            let image = try #require(PreviewRenderer.render(picture, level: .thumbnail))
            return try PreviewRenderer.store(image, as: .thumbnail, for: uuid, in: previews)
        }
        let shown = try #require(await ThumbnailLoader().image(for: url))
        let image = try #require(shown.cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(image.byteOrderInfo == .order32Little && image.alphaInfo == .premultipliedFirst)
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

    @Test func aFolderShowsItsPhotosBeforeTheImport() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let photos = root.appending(path: "Photos")
        let cache = photos.appending(path: "Cache/Small")
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        for name in ["one.jpg", "two.jpg", "three.jpg", "Cache/x.jpg", "Cache/Small/y.jpg"] {
            try writeImage(photos.appending(path: name), gray: 0.5)
        }

        // Photos chosen one by one are added at once.
        model.chooseAmong([photos.appending(path: "one.jpg")])
        #expect(model.importPreview == nil && model.isImporting)
        try await until { !self.model.isImporting && self.model.importCompletion == nil }
        #expect(model.importProgress?.imported == 1)

        model.chooseAmong([photos])
        let preview = try #require(model.importPreview)
        #expect(!model.isImporting && preview.isScanning)
        #expect(model.importTicked() == nil)
        await preview.scan()
        #expect(!preview.isScanning && preview.problem == nil)
        #expect(preview.candidates.files.map(\.url.lastPathComponent) == ["one.jpg", "three.jpg", "two.jpg", "x.jpg", "y.jpg"])
        #expect(preview.ticks == [false, true, true, true, true])
        #expect(preview.shownFolder == 0 && preview.visible == [0, 1, 2, 3, 4])

        // The folder of another program goes with everything below it.
        #expect(preview.summary(of: 1) == .init(count: 2, ticked: 2, state: .on, canTick: true))
        preview.toggle(folder: 1)
        #expect(preview.summary(of: 1).state == .off && preview.summary(of: 2).state == .off)
        #expect(preview.summary(of: 0).state == .mixed && preview.tickedCount == 2)
        preview.toggle(folder: 2)
        #expect(preview.ticks == [false, true, true, false, true] && preview.summary(of: 1).state == .mixed)
        preview.setTicks([2, 4], to: false)

        // What is in the catalog cannot be ticked, and can be hidden.
        preview.setTicks([0], to: true)
        #expect(preview.tickedCount == 1)
        preview.hidesKnown = true
        #expect(preview.visible == [1, 2, 3, 4])
        preview.shownFolder = 1
        preview.tickVisible()
        #expect(preview.ticks == [false, true, false, true, true])
        preview.untickVisible()
        #expect(preview.tickedURLs.map(\.lastPathComponent) == ["three.jpg"])

        await model.importTicked()?.value
        #expect(model.importPreview == nil)
        #expect(model.importProgress?.imported == 1 && model.importProgress?.discovered == 1)
        try await until { model.items.count == self.ids.count + 2 }
        #expect(Set(model.items.map(\.fileName)) == ["a.jpg", "b.jpg", "one.jpg", "three.jpg"])
        await model.importCompletion?.value
        await model.previewTask?.value
    }

    @Test func photosOnACardAreCopied() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let card = root.appending(path: "Card/DCIM")
        let library = root.appending(path: "Library")
        for folder in [card, library] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        // Of different brightness, so that no two have the same content.
        for (index, name) in ["1.jpg", "2.jpg", "3.jpg", "4.jpg"].enumerated() {
            try writeImage(card.appending(path: name), gray: 0.2 * Double(index + 1))
        }
        try FileManager.default.copyItem(at: card.appending(path: "1.jpg"), to: library.appending(path: "old.jpg"))
        await model.startImport([library])?.value
        try await until { !self.model.isImporting && self.model.importCompletion == nil }

        // Not even a single photo is added from a card without asking.
        model.isOnMemoryCard = { $0.path.contains("/Card/") }
        model.chooseAmong([card.appending(path: "2.jpg")])
        #expect(model.importPreview?.copies == true && !model.isImporting)
        model.chooseAmong([library])
        #expect(model.importPreview?.copies == false)

        model.chooseAmong([card])
        let preview = try #require(model.importPreview)
        preview.folder = nil
        await preview.scan()
        await preview.checkTask?.value
        // The first photo is in the catalog under another name.
        #expect(preview.candidates.files.map(\.state) == [.inCatalog, .new, .new, .new])
        #expect(preview.ticks == [false, true, true, true])
        #expect(preview.tickedBytes > 0 && !preview.lacksRoom)

        // What the user ticked stays so, whichever way is chosen.
        preview.setTicks([2], to: false)
        preview.copies = false
        #expect(preview.candidates.files.map(\.state) == [.new, .new, .new, .new])
        #expect(preview.ticks == [true, true, false, true])
        preview.setTicks([0], to: false)
        preview.copies = true
        #expect(preview.ticks == [false, true, false, true])

        // Nothing starts without a folder that can take the copies.
        #expect(!preview.isReady && model.importTicked() == nil)
        preview.folder = root.appending(path: "Nowhere")
        #expect(preview.folderProblem != nil && !preview.isReady)
        preview.folder = library
        preview.subfolders = .none
        #expect(preview.folderProblem == nil && preview.freeBytes != nil && preview.isReady)

        await model.importTicked()?.value
        #expect(model.importProgress?.copied == 2 && model.importProgress?.imported == 2)
        #expect(try Set(FileManager.default.contentsOfDirectory(atPath: library.path)) == ["old.jpg", "2.jpg", "4.jpg"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: card.path).count == 4)
        try await until { model.items.count == self.ids.count + 3 }
        await model.importCompletion?.value
        await model.previewTask?.value
    }

    /// A library with photos of these brightnesses, all of the same file name.
    private func library(_ photos: [String: Double], choosing chosen: [String]) throws -> PhotoLibraryAccess {
        let folder = root.appending(path: "Apple")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (name, gray) in photos { try writeImage(folder.appending(path: name + ".jpg"), gray: gray) }
        return PhotoLibraryAccess(isAvailable: true, request: { true }, choose: { _ in chosen }) { identifiers in
            identifiers.map { name in
                let source = folder.appending(path: name + ".jpg")
                return LibraryPhoto(taken: Date(timeIntervalSince1970: 1_500_000_000)) {
                    guard FileManager.default.fileExists(atPath: source.path) else { return [] }
                    return [LibraryPhoto.File(name: "IMG_1.jpg") { try FileManager.default.copyItem(at: source, to: $0) }]
                }
            }
        }
    }

    @Test func originalsFromALibraryAreCopied() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = root.appending(path: "Archive")
        try FileManager.default.createDirectory(at: archive, withIntermediateDirectories: true)

        model.photoLibrary = try library([:], choosing: [])
        await model.chooseFromApplePhotos()?.value
        #expect(model.importPreview == nil && model.errorMessage == nil && !model.isChoosingFromLibrary)

        // Two photos of the same name, and one that is gone.
        model.photoLibrary = try library(["a": 0.3, "b": 0.7], choosing: ["a", "b", "gone"])
        await model.chooseFromApplePhotos()?.value
        let preview = try #require(model.importPreview)
        #expect(preview.isFromLibrary && preview.copies && preview.libraryCount == 3 && !preview.isReady)
        #expect(model.chooseFromApplePhotos() == nil)
        preview.folder = archive
        preview.subfolders = .none
        preview.renames = false
        await preview.scan()
        await preview.checkTask?.value
        let fetched = try #require(preview.urls.first)
        #expect(preview.tickedCount == 2 && preview.fetchErrors.count == 1 && preview.problem == nil && preview.isReady)

        // What was fetched is only there to be copied.
        preview.copies = false
        #expect(!preview.isReady)
        preview.copies = true

        await model.importTicked()?.value
        // The sheet closes while the import runs, and must not take the files away.
        preview.close()
        #expect(model.importProgress?.copied == 2 && model.importProgress?.errors.count == 0)
        #expect(try Set(FileManager.default.contentsOfDirectory(atPath: archive.path)) == ["IMG_1.jpg", "IMG_1-2.jpg"])
        #expect(!FileManager.default.fileExists(atPath: fetched.path))
        try await until { model.items.count == self.ids.count + 2 }

        // The same photos again are known by their content.
        await model.chooseFromApplePhotos()?.value
        let second = try #require(model.importPreview)
        await second.scan()
        await second.checkTask?.value
        #expect(second.candidates.files.map(\.state) == [.inCatalog, .inCatalog] && second.tickedCount == 0)
        let folder = try #require(second.urls.first)
        #expect(FileManager.default.fileExists(atPath: folder.path))
        second.close()
        try await until { !FileManager.default.fileExists(atPath: folder.path) }
        await model.importCompletion?.value
        await model.previewTask?.value
    }

    @Test func withoutAccessNoPhotosAreChosen() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        var library = try library([:], choosing: ["a"])
        library.request = { false }
        model.photoLibrary = library
        await model.chooseFromApplePhotos()?.value
        #expect(model.importPreview == nil && model.errorMessage != nil && !model.isChoosingFromLibrary)
        model.errorMessage = nil
        library.isAvailable = false
        model.photoLibrary = library
        #expect(model.chooseFromApplePhotos() == nil && model.errorMessage != nil)
    }

    @Test func anImportCanBeCancelled() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let photos = root.appending(path: "Photos")
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
        for index in 0..<3 { try writeImage(photos.appending(path: "\(index).jpg"), gray: 0.5) }
        let task = try #require(model.startImport([photos]))
        model.cancelImport()
        await task.value
        #expect(model.importProgress?.stop == .cancelled && model.errorMessage == nil && !model.isImporting)
        // The same import again brings in what is missing.
        await model.startImport([photos])?.value
        #expect(model.importProgress?.stop == nil && model.importProgress?.imported == 3)
        try await until { model.items.count == self.ids.count + 3 }
        await model.importCompletion?.value
        await model.previewTask?.value
    }

    @Test func thePreviewRemembersWhereToCopy() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "folio-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = ImportPreview([root], catalog: catalog, copies: true, defaults: defaults)
        #expect(first.folder == nil && first.subfolders == .yearAndDay && first.destination == nil)
        first.folder = root
        first.subfolders = .day
        first.rememberDestination()
        let second = ImportPreview([root], catalog: catalog, copies: true, defaults: defaults)
        #expect(second.folder?.path == root.path && second.subfolders == .day && second.folderProblem == nil)
        second.copies = false
        #expect(second.destination == nil)
        // A catalog is no place for photos.
        second.folder = catalog.url
        #expect(second.folderProblem != nil)
    }

    @Test func copiesAreNamedByAPattern() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "folio-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let (photos, archive) = (root.appending(path: "Photos"), root.appending(path: "Archive"))
        for folder in [photos, archive] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        for (index, name) in ["one.jpg", "two.jpg"].enumerated() {
            try writeImage(photos.appending(path: name), gray: 0.3 + 0.3 * Double(index))
        }
        let preview = ImportPreview([photos], catalog: catalog, copies: true, defaults: defaults)
        #expect(!preview.renames && preview.pattern == NamePattern() && preview.savedPatterns.isEmpty)
        preview.folder = archive
        preview.subfolders = .none
        await preview.scan()
        await preview.checkTask?.value
        #expect(preview.isReady && preview.destination?.names == nil)
        // Else the old name would stand there for a moment once names are to be new.
        await preview.updateExample()
        #expect(preview.example == nil)

        preview.renames = true
        preview.pattern.text = "Trip_{rating}"
        #expect(!preview.isReady)
        preview.pattern.text = "Trip"
        let end = preview.insert(.number, at: nil)
        #expect(preview.pattern.text == "Trip{seq}" && end == preview.pattern.text.endIndex)
        let text = preview.pattern.text
        let place = text.index(text.startIndex, offsetBy: 4)
        let behind = preview.insert(.date, at: place..<place)
        #expect(preview.pattern.text == "Trip{date}{seq}" && preview.pattern.text[behind...] == "{seq}")
        preview.pattern = NamePattern("Trip_{seq}", start: 5, digits: 2)
        await preview.updateExample()
        #expect(preview.example == .init(source: "one.jpg", copy: "Trip_05.jpg"))
        // The name is that of the first photo that is ticked.
        preview.setTicks([0], to: false)
        await preview.updateExample()
        #expect(preview.example == .init(source: "two.jpg", copy: "Trip_05.jpg"))
        preview.rememberDestination()

        preview.savePattern(named: " Trip ")
        preview.pattern.digits = 3
        preview.savePattern(named: "trip")
        preview.savePattern(named: "By number")
        preview.savePattern(named: "  ")
        let later = ImportPreview([photos], catalog: catalog, copies: true, defaults: defaults)
        #expect(later.renames && later.pattern == NamePattern("Trip_{seq}", start: 5, digits: 2))
        #expect(later.savedPatterns.map(\.name) == ["By number", "trip"])
        later.apply(later.savedPatterns[1])
        #expect(later.pattern.digits == 3 && later.patternName == "trip")
        later.deletePattern(later.savedPatterns[1])
        #expect(later.savedPatterns.map(\.name) == ["By number"] && later.patternName == nil && later.pattern.digits == 3)
    }

    @Test func thePreviewGivesKeywordsToThePhotosAdded() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let photos = root.appending(path: "Photos")
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
        for name in ["one.jpg", "two.jpg"] { try writeImage(photos.appending(path: name), gray: 0.5) }
        try await catalog.dbPool.write { [ids] db in
            try Keyword.assign(db, paths: [["Places", "Iceland"], ["Ice cave"], ["Doe, Jane"]], to: ids)
        }
        model.observeCatalog()
        try await until { model.keywords.count == 4 }

        model.chooseAmong([photos])
        let preview = try #require(model.importPreview)
        await preview.scan()
        func suggested() -> [String] { model.keywordSuggestions(for: preview).map(\.name) }
        // A name with a comma would fall apart in the field.
        #expect(Set(suggested()) == ["Places", "Iceland", "Ice cave"])
        preview.keywordDraft = "Trip, ice"
        #expect(Set(suggested()) == ["Iceland", "Ice cave"])
        let iceland = try #require(model.keywords.first { $0.name == "Iceland" })
        model.addKeyword(iceland.id, to: preview)
        #expect(preview.keywordDraft == "Trip, Places > Iceland, ")
        #expect(Set(suggested()) == ["Places", "Ice cave"])

        preview.setTicks([1], to: false)
        await model.importTicked()?.value
        try await until { model.items.count == self.ids.count + 1 }
        let added = try #require(model.items.first { $0.fileName == "one.jpg" }?.id)
        #expect(try await catalog.dbPool.read { db in try Keyword.names(db, assetId: added) } == ["Iceland", "Trip"])

        // The next import starts with an empty field.
        try await until { !self.model.isImporting && self.model.importCompletion == nil }
        model.chooseAmong([photos])
        #expect(model.importPreview?.keywordDraft == "")
        await model.previewTask?.value
    }

    @Test func allLeavesExcludedPhotosOutOfThePreview() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let photos = root.appending(path: "Photos")
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
        for name in ["one.jpg", "two.jpg"] { try writeImage(photos.appending(path: name), gray: 0.5) }
        await model.startImport([photos.appending(path: "one.jpg")])?.value
        try await until { model.items.count == self.ids.count + 1 }
        let id = try #require(model.items.first { $0.fileName == "one.jpg" }?.id)
        try await catalog.dbPool.write { db in try Asset.setFlag(db, assetIds: [id], flag: .rejected) }
        try await catalog.excludeRejected(assetIds: [id])

        let preview = ImportPreview([photos], catalog: catalog)
        await preview.scan()
        #expect(preview.candidates.files.map(\.state) == [.excluded, .new])
        #expect(preview.ticks == [false, true] && preview.summary(of: 0).state == .on)
        preview.untickVisible()
        preview.tickVisible()
        #expect(preview.ticks == [false, true])
        // Ticked by itself it counts, and goes with the folder.
        preview.setTicks([0], to: true)
        #expect(preview.summary(of: 0) == .init(count: 2, ticked: 2, state: .on, canTick: true))
        preview.toggle(folder: 0)
        #expect(preview.tickedCount == 0)
        preview.setTicks([0], to: true)
        #expect(preview.summary(of: 0).state == .mixed)
        await model.importCompletion?.value
        await model.previewTask?.value
    }

    @Test func thePreviewGridShowsAndTicksPhotos() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let photos = root.appending(path: "Photos")
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
        for name in ["one.jpg", "two.jpg", "three.jpg"] { try writeImage(photos.appending(path: name), gray: 0.5) }
        try Data("no picture".utf8).write(to: photos.appending(path: "broken.jpg"))
        let preview = ImportPreview([photos], catalog: catalog)
        await preview.scan()

        // The first click on a window that is not in front would only bring it there.
        final class FrontWindow: NSWindow {
            override var isKeyWindow: Bool { true }
        }
        let window = FrontWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = NSHostingView(rootView: ImportPreviewSheet(preview: preview).environment(model))
        window.setFrameOrigin(NSPoint(x: -3000, y: -3000))
        window.orderBack(nil)
        func find<V: NSView>(_ type: V.Type, in view: NSView?) -> V? {
            guard let view else { return nil }
            if let match = view as? V { return match }
            return view.subviews.lazy.compactMap { find(type, in: $0) }.first
        }
        try await until { find(ImportPreviewCollectionView.self, in: window.contentView)?.visibleItems().count == 4 }
        let grid = try #require(find(ImportPreviewCollectionView.self, in: window.contentView))
        #expect(grid.numberOfItems(inSection: 0) == 4)

        grid.selectionIndexPaths = [IndexPath(item: 1, section: 0), IndexPath(item: 2, section: 0)]
        func press(_ key: String) throws {
            grid.keyDown(with: try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0)))
        }
        try press("x")
        #expect(preview.ticks == [true, false, false, true])
        try press(" ")
        #expect(preview.ticks == [true, true, true, true])
        try press(" ")
        #expect(preview.ticks == [true, false, false, true])
        try press("p")
        #expect(preview.tickedCount == 4)

        // A checkbox takes the selection along if its photo is in it. The clicks on pictures hold
        // ⌘: AppKit ignores a plain one made up here, in the library's grid as well.
        func click(_ position: Int, checkbox: Bool) throws {
            let cell = try #require(grid.item(at: IndexPath(item: position, section: 0))).view
            let target = checkbox ? try #require(cell.subviews.compactMap { $0 as? NSButton }.first) : cell
            let point = target.convert(NSPoint(x: target.bounds.midX, y: target.bounds.midY), to: nil)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: point, modifierFlags: checkbox ? [] : .command,
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                    eventNumber: 0, clickCount: 1, pressure: 1)))
            }
        }
        grid.selectionIndexPaths = []
        try click(1, checkbox: false)
        try click(3, checkbox: false)
        #expect(grid.selectionIndexPaths.map(\.item).sorted() == [1, 3] && preview.tickedCount == 4)
        try click(3, checkbox: true)
        #expect(preview.ticks == [true, false, true, false] && grid.selectionIndexPaths.count == 2)
        try click(0, checkbox: true)
        #expect(preview.ticks == [false, false, true, false])

        guard case .image = await preview.thumbnails.thumbnail(of: preview.candidates.files[1].url) else {
            Issue.record("no thumbnail"); return
        }
        guard case .unreadable = await preview.thumbnails.thumbnail(of: preview.candidates.files[0].url) else {
            Issue.record("a broken file has a thumbnail"); return
        }
    }

    @Test func rejectedPhotosLeaveTheCatalogAndComeBackOnRequest() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        model.observeCatalog()
        let photos = root.appending(path: "Photos")
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
        let file = photos.appending(path: "one.jpg")
        try writeImage(file, gray: 0.5)
        await model.startImport([photos])?.value
        try await until { model.items.count == self.ids.count + 1 }
        let id = try #require(model.items.first { $0.fileName == "one.jpg" }?.id)
        #expect(!model.canAddExcluded && model.addExcluded() == nil)

        // The flag was not set, so the photo stays.
        await model.excludeRejected([id])?.value
        #expect(model.items.contains { $0.id == id })
        try await #require(model.catalog).dbPool.write { db in try Asset.setFlag(db, assetIds: [id], flag: .rejected) }
        await model.excludeRejected([id])?.value
        try await until { !self.model.items.contains { $0.id == id } && self.model.cleanup.excludedCount == 1 }
        #expect(model.cleanupNote?.contains("1") == true)
        #expect(FileManager.default.fileExists(atPath: file.path))

        await model.startImport([photos])?.value
        #expect(model.importProgress?.excluded == 1 && model.importProgress?.imported == 0)
        await model.addExcluded()?.value
        #expect(model.cleanupNote == nil)
        #expect(model.importProgress?.imported == 1)
        try await until { self.model.items.contains { $0.fileName == "one.jpg" } && self.model.cleanup.excludedCount == 0 }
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
        .timeLimit(.minutes(5)),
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
