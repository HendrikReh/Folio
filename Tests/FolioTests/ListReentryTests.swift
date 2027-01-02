import AppKit
import FolioCatalog
import FolioCore
import OSLog
import SwiftUI
import Testing
@testable import Folio

/// NSTableView logs when one look-up of a row height runs inside another, and announces
/// that this will become an assertion failure. See `SteadyList`.
@Suite(.serialized) @MainActor struct ListReentryTests {
    let root: URL
    let catalog: Catalog
    let model: AppModel
    let photo: Int64

    init() throws {
        root = temporaryCatalogRoot()
        catalog = try Catalog(url: root.appending(path: "Test.folio"))
        photo = try catalog.dbPool.write { db in
            let volume = try Volume.findOrCreate(db, uuid: "TEST", name: "Test")
            // More than the 200 rows the table reads at once.
            let folders = try (1...300).map { try Folder.findOrCreate(db, volumeId: volume, path: "Day \($0)") }
            var file = FileRecord(folderId: folders[0], name: "a.jpg", size: 12, mtime: .now, partialHash: "a")
            try file.insert(db)
            var asset = Asset(uuid: UUID().uuidString.lowercased(), fileId: try #require(file.id),
                              captureTime: nil, width: nil, height: nil)
            try asset.insert(db)
            try ExifRecord(assetId: try #require(asset.id)).insert(db)
            return try #require(asset.id)
        }
        model = AppModel(catalog: catalog)
    }

    /// Shows the view in a window and passes its list on. Afterwards nothing may have been logged.
    private func withList(
        in view: some View, size: NSSize, _ check: @MainActor (@MainActor () -> NSTableView?) async throws -> Void
    ) async throws {
        _ = NSApplication.shared
        let suite = UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        func table(_ view: NSView) -> NSTableView? {
            (view as? NSTableView) ?? view.subviews.lazy.compactMap { table($0) }.first
        }
        let start = Date.now
        let content = NSHostingView(rootView: view.environment(model).defaultAppStorage(prefs))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = content
        defer { window.contentView = nil }
        try await check {
            content.layoutSubtreeIfNeeded()
            return table(content)
        }

        // The log takes a moment. What was logged before this line is there once the line is.
        let mark = UUID().uuidString
        Logger().notice("\(mark, privacy: .public)")
        var messages: [String] = []
        try await waitUntil {
            // The store ignores a position given as a date and also returns older entries.
            messages = (try? OSLogStore(scope: .currentProcessIdentifier).getEntries())?
                .filter { $0.date >= start }.map(\.composedMessage) ?? []
            return messages.contains(mark)
        }
        #expect(messages.filter { $0.contains("reentrant operation in its NSTableView delegate") } == [])
    }

    @Test func aLongSidebarOpensWithoutReentry() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        model.observeCatalog()
        try await waitUntil { model.folders.count == 300 }
        let chosen = SidebarSelection.folder(model.folders[249].id)
        model.selection = chosen
        try await withList(in: LibrarySidebar(), size: NSSize(width: 250, height: 700)) { list in
            try await waitUntil { (list()?.numberOfRows ?? 0) > 300 }
            // At first the chosen row is not there. That must not clear the scope.
            #expect(model.selection == chosen)
        }
    }

    @Test func keywordsComeInAroundOthersWithoutReentry() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await catalog.dbPool.write { [photo] db in try Keyword.assign(db, paths: [["M"]], to: [photo]) }
        model.observeCatalog()
        try await waitUntil { model.items.count == 1 }
        model.select([photo], clicked: photo)
        model.openKeywordEditor()
        try await waitUntil { model.targetKeywords.count == 1 }
        try await withList(in: KeywordEditor(), size: NSSize(width: 380, height: 400)) { list in
            try await waitUntil { (list()?.numberOfRows ?? 0) > 0 }
            let before = try #require(list()).numberOfRows
            model.keywordDraft = "A, Z"
            model.addDraftKeywords()
            try await waitUntil { list()?.numberOfRows == before + 2 }
        }
    }

    @Test func manyImportFoldersOpenWithoutReentry() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let seed = root.appending(path: "seed.jpg")
        try writeImage(seed, gray: 0.5)
        let folders = (1...250).map { root.appending(path: "Import/Day \($0)", directoryHint: .isDirectory) }
        for folder in folders {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: seed, to: folder.appending(path: "one.jpg"))
        }
        let preview = ImportPreview(folders, catalog: catalog)
        await preview.scan()
        try await withList(in: ImportPreviewSheet(preview: preview), size: NSSize(width: 900, height: 500)) { list in
            try await waitUntil { (list()?.numberOfRows ?? 0) > 250 }
            #expect(preview.shownFolder == nil)
            // The first row stands for all photos.
            try #require(list()).selectRowIndexes([3], byExtendingSelection: false)
            #expect(preview.shownFolder == 2)
        }
    }

    /// `onAppear` opens the folder before the list shows its rows. They must still follow.
    @Test func theImportWindowStartsWithTheSubfoldersShown() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let chosen = root.appending(path: "Import", directoryHint: .isDirectory)
        for day in 1...3 {
            let folder = chosen.appending(path: "Day \(day)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try writeImage(folder.appending(path: "one.jpg"), gray: 0.2 * Double(day))
        }
        let preview = ImportPreview([chosen], catalog: catalog)
        await preview.scan()
        try await withList(in: ImportPreviewSheet(preview: preview), size: NSSize(width: 900, height: 500)) { list in
            // The folder, the three below it and the empty last row.
            try await waitUntil { list()?.numberOfRows == 5 }
            #expect(list()?.numberOfRows == 5)
        }
    }
}
