import AppKit
import FolioCatalog
import FolioCore
import Foundation
import GRDB
import SwiftUI
import Testing

@testable import Folio

/// The rule editor of smart collections, and going on to the next photo after a key.
@Suite(.serialized) @MainActor struct RuleTests {
    let root: URL
    let catalog: Catalog
    let model: AppModel
    let ids: [Int64]

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "folio-rules-\(UUID().uuidString)")
        let catalog = try Catalog(url: root.appending(path: "Test.folio"))
        self.catalog = catalog
        ids = try catalog.dbPool.write { db in
            let volume = try Volume.findOrCreate(db, uuid: "TEST", name: "Test")
            let folder = try Folder.findOrCreate(db, volumeId: volume, path: "Photos")
            return try (1...4).map { number in
                let name = "\(number).jpg"
                var file = FileRecord(folderId: folder, name: name, size: 12, mtime: .now, partialHash: name)
                try file.insert(db)
                var asset = Asset(
                    uuid: UUID().uuidString.lowercased(), fileId: try #require(file.id),
                    captureTime: Date(timeIntervalSince1970: Double(number) * 1000), width: nil, height: nil)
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
            state: "items \(model.items.map(\.fileName)), focus \(model.focusedID ?? -1)",
            sourceLocation: sourceLocation, ready)
    }

    private func flags() async throws -> [Int] {
        try await catalog.dbPool.read { db in try Int.fetchAll(db, sql: "SELECT flag FROM asset ORDER BY id") }
    }

    // MARK: The rule editor

    @Test func anotherConditionStartsAnew() throws {
        var draft = RuleDraft()
        #expect(draft.rows.map(\.criterion) == [.rating])
        #expect(draft.isComplete && !draft.canSave)
        draft.name = "  Best  "
        #expect(draft.canSave && draft.trimmedName == "Best")

        draft.rows[0].change(to: .keyword)
        #expect(!draft.canSave, "a condition without a value would show every photo")
        draft.rows[0].filter.keywordId = 7
        #expect(draft.rule == PhotoFilter(within: [PhotoFilter(keywordId: 7)]))
        draft.rows[0].change(to: .keyword)
        #expect(draft.rows[0].filter.keywordId == 7)

        draft.addRow(after: draft.rows[0].id)
        #expect(draft.rows.map(\.criterion) == [.keyword, .keyword])
        #expect(!draft.isComplete)
        draft.removeRow(draft.rows[0].id)
        draft.removeRow(draft.rows[0].id)
        #expect(draft.rows.count == 1, "the last one stays")
    }

    @Test func everyConditionIsRecognisedAgain() throws {
        var filled: [RuleCriterion: PhotoFilter] = [:]
        for criterion in RuleCriterion.allCases { filled[criterion] = criterion.start }
        filled[.color] = PhotoFilter(colors: [.red, .green])
        filled[.keyword] = PhotoFilter(keywordId: 1)
        filled[.person] = PhotoFilter(personId: 1)
        filled[.camera] = PhotoFilter(cameraModel: "X")
        filled[.lens] = PhotoFilter(lens: "X")
        filled[.folder] = PhotoFilter(folderId: 1)
        filled[.collection] = PhotoFilter(collectionId: 1)
        filled[.text] = PhotoFilter(text: "island")
        for (criterion, filter) in filled {
            #expect(RuleCriterion(of: filter) == criterion)
            #expect(!filter.matchesEverything)
        }
        // Set up elsewhere: the editor keeps such a condition as it is.
        let similar = PhotoFilter(assetIds: [1, 2])
        let nested = PhotoFilter(within: [PhotoFilter(flag: .picked), PhotoFilter(minimumRating: 5)], match: .any)
        let range = PhotoFilter(minimumRating: 2, maximumRating: 4)
        for filter in [similar, nested, range] { #expect(RuleCriterion(of: filter) == nil) }
        let draft = RuleDraft(name: "A", rule: PhotoFilter(within: [similar, nested, range]))
        #expect(draft.rows.map(\.criterion) == [nil, nil, nil])
        #expect(draft.rule.within == [similar, nested, range] && draft.canSave)
        // One without a value finds nothing by itself, so it is left out.
        #expect(RuleDraft(rule: PhotoFilter(within: [PhotoFilter(), range], match: .any)).rule.within == [range])
    }

    @Test func foldersOfTheSameNameShowTheirPath() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await catalog.dbPool.write { db in
            let volume = try #require(try Int64.fetchOne(db, sql: "SELECT id FROM volume"))
            for path in ["2015/Iceland", "2016/Iceland"] { _ = try Folder.findOrCreate(db, volumeId: volume, path: path) }
        }
        model.observeCatalog()
        try await until { model.folders.count == 3 }
        let titles = Set(RuleDraft.folderTitles(model.folders).map(\.1))
        #expect(titles == ["Photos", "Iceland – Test/2015/Iceland", "Iceland – Test/2016/Iceland"])
    }

    @Test func starsStayWithinWhatMakesSense() throws {
        var rule = try #require(RatingRule(PhotoFilter(minimumRating: 3)))
        #expect(rule.comparison == .atLeast && rule.stars == 3)
        rule.comparison = .exactly
        #expect(rule.filter == PhotoFilter(minimumRating: 3, maximumRating: 3))
        rule.stars = 0
        #expect(rule.filter == PhotoFilter(maximumRating: 0))
        #expect(RatingRule(rule.filter) == rule)
        rule.comparison = .atLeast
        #expect(rule.filter == PhotoFilter(minimumRating: 1), "at least none would be every photo")
        rule.stars = 5
        rule.comparison = .atMost
        #expect(rule.filter == PhotoFilter(maximumRating: 4))
        #expect(RatingRule(rule.filter) == rule)
    }

    @Test func oneColorIsStoredAsBefore() {
        var filter = PhotoFilter()
        filter.labels.insert(.red)
        #expect(filter == PhotoFilter(colorLabel: .red))
        filter.labels.insert(.unlabeled)
        #expect(filter == PhotoFilter(colors: [.unlabeled, .red]))
        filter.labels.remove(.red)
        #expect(filter == PhotoFilter(colorLabel: .unlabeled))
        filter.labels = []
        #expect(filter.matchesEverything)
    }

    @Test func daysCountFromMorningToMidnight() throws {
        let calendar = TimelineBucket.calendar
        func at(_ day: Int, _ hour: Int) throws -> Date {
            try #require(calendar.date(from: DateComponents(year: 2016, month: 8, day: day, hour: hour)))
        }
        let range = CaptureDays.range(from: try at(3, 15), through: try at(5, 9))
        #expect(range == (try at(3, 0)..<(try at(6, 0))))
        #expect(calendar.isDate(CaptureDays.lastDay(of: range), inSameDayAs: try at(5, 0)))
        #expect(CaptureDays.range(from: try at(5, 9), through: try at(3, 15)) == range)

        let language = L10n.language
        defer { L10n.language = language }
        L10n.language = .english
        #expect(CaptureRangeFormat.string(for: range) == "Aug 3, 2016 – Aug 5, 2016")
        #expect(CaptureRangeFormat.string(for: CaptureDays.range(from: try at(3, 1), through: try at(3, 2))) == "Aug 3, 2016")
        let month = try #require(calendar.dateInterval(of: .month, for: try at(3, 1)))
        #expect(CaptureRangeFormat.string(for: month.start..<month.end) == "August 2016")
    }

    @Test func aRuleReadsAsASentence() {
        let language = L10n.language
        defer { L10n.language = language }
        let colors = PhotoFilter(colors: [.red, .blue])
        let good = PhotoFilter(minimumRating: 4, flag: .picked)
        let rule = PhotoFilter(within: [good, colors], match: .any)
        let none = PhotoFilter(within: [PhotoFilter(maximumRating: 0), colors], match: .noneOf)
        L10n.language = .german
        #expect(model.ruleSummary(rule) == "((≥ ★★★★ · Ausgewählt) oder Rot oder Blau)")
        #expect(model.ruleSummary(none) == "keines von: (ohne Sterne, Rot oder Blau)")
        L10n.language = .english
        #expect(model.ruleSummary(PhotoFilter(within: [rule], hasFaces: true)) == "((≥ ★★★★ · Picked) or Red or Blue) · With Faces")
        #expect(model.ruleSummary(PhotoFilter(minimumRating: 3, maximumRating: 3)) == "= ★★★")
        #expect(model.ruleSummary(PhotoFilter(maximumRating: 2)) == "≤ ★★")
    }

    @Test func aNewSmartCollectionStartsWithTheFilterBar() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        model.observeCatalog()
        try await until { model.items.count == 4 && !model.folders.isEmpty }
        model.editNewSmartCollection()
        #expect(model.ruleDraft?.rows.map(\.criterion) == [.rating])

        model.selection = .folder(model.folders[0].id)
        model.filter.flag = .unflagged
        model.filter.minimumRating = 2
        model.editNewSmartCollection()
        #expect(model.ruleDraft?.rows.map(\.criterion) == [.folder, .rating, .flag])
        #expect(model.ruleDraft?.match == .all)
    }

    @Test func aChangedRuleShowsAtOnce() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        model.observeCatalog()
        try await until { model.items.count == 4 }
        var draft = RuleDraft(name: "Two", rule: PhotoFilter(within: [PhotoFilter(text: "1.jpg"), PhotoFilter(text: "2.jpg")], match: .any))
        #expect(await model.photoCount(matching: draft.rule) == 2)
        model.save(draft)
        try await until { model.collections.count == 1 }
        let collection = try #require(model.collections.first)
        #expect(collection.name == "Two" && collection.photoCount == 2)
        model.selection = .collection(collection.id)
        try await until { model.items.map(\.fileName) == ["1.jpg", "2.jpg"] }

        // The rule of the collection that is showing.
        model.editRule(of: collection)
        draft = try #require(model.ruleDraft)
        #expect(draft.collectionId == collection.id && draft.rows.count == 2)
        draft.match = .noneOf
        draft.name = "Others"
        model.save(draft)
        try await until { model.items.map(\.fileName) == ["3.jpg", "4.jpg"] }
        #expect(model.scopeTitle == "Others" && model.collections.count == 1)

        // Nothing is saved without a name, and a collection by hand has no rule.
        draft.name = " "
        model.save(draft)
        model.ruleDraft = nil
        try await catalog.dbPool.write { db in _ = try PhotoCollection.create(db, name: "By hand") }
        try await until { model.collections.count == 2 }
        #expect(Set(model.collections.map(\.name)) == ["Others", "By hand"])
        model.editRule(of: try #require(model.manualCollections.first))
        #expect(model.ruleDraft == nil)
    }

    // MARK: Groups of collections

    @Test func newCollectionsGoWhereTheSelectionIs() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        model.observeCatalog()
        try await until { model.items.count == 4 }
        func answer(_ name: String) throws {
            model.nameDraft = name
            model.confirm(try #require(model.namePrompt))
        }
        model.promptForNewCollectionGroup(in: model.groupForNewCollection)
        try answer("Trips")
        try await until { model.collectionGroups.summaries.count == 1 }
        let trips = try #require(model.collectionGroups.summaries.first)
        model.select([ids[0]], clicked: ids[0])
        model.selection = .collectionGroup(trips.id)
        #expect(model.scopeTitle == "Trips" && model.scopeCount == 0)
        try await until { model.items.isEmpty }

        // Into the selected group, by hand and by rule.
        model.promptForNewCollection(in: model.groupForNewCollection)
        try answer("Best")
        model.editNewSmartCollection(in: model.groupForNewCollection)
        var draft = try #require(model.ruleDraft)
        draft.name = "First two"
        draft.rows = [RuleDraft.Row(PhotoFilter(assetIds: Array(ids.prefix(2))))]
        model.save(draft)
        // The group that is showing follows what comes into it.
        try await until { model.items.map(\.id) == Array(ids.prefix(2)) }
        #expect(model.collections.map(\.groupId) == [trips.id, trips.id] && model.scopeCount == 2)

        // Next to the selected collection. Two of the same name are told apart.
        model.selection = .collection(try #require(model.manualCollections.first).id)
        #expect(model.groupForNewCollection == trips.id)
        model.promptForNewCollection(in: nil)
        try answer("Best")
        try await until { model.collections.count == 3 }
        #expect(model.collectionChoices.map(\.title) == ["Best", "Trips › Best"])

        // The group that is showing goes, what is in it stays.
        model.selection = .collectionGroup(trips.id)
        model.deleteCollectionGroup(trips.id)
        try await until { model.selection == .all }
        #expect(model.collections.map(\.groupId) == [nil, nil, nil])
    }

    /// What a right-click on a row offers, chosen as with the mouse.
    @Test func theContextMenuMovesAndEdits() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let language = L10n.language
        defer { L10n.language = language }
        L10n.language = .english
        let (trips, work) = try await catalog.dbPool.write { db in
            let trips = try CollectionGroup.create(db, name: "Trips")
            _ = try CollectionGroup.create(db, name: "Iceland", parentId: trips)
            _ = try PhotoCollection.create(db, name: "Best", groupId: trips)
            _ = try PhotoCollection.create(db, name: "Stars", rule: PhotoFilter(minimumRating: 3))
            return (trips, try CollectionGroup.create(db, name: "Work"))
        }
        let suite = UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        _ = NSApplication.shared
        let content = NSHostingView(rootView: LibrarySidebar().environment(model).defaultAppStorage(prefs))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 250, height: 700),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = content
        defer { window.contentView = nil }
        model.observeCatalog()

        func table(_ view: NSView) -> NSTableView? {
            (view as? NSTableView) ?? view.subviews.lazy.compactMap { table($0) }.first
        }
        func menu(of scope: SidebarSelection) throws -> NSMenu? {
            content.layoutSubtreeIfNeeded()
            guard let list = table(content) else { return nil }
            for row in 0..<list.numberOfRows {
                model.selection = .all
                list.selectRowIndexes([row], byExtendingSelection: false)
                guard model.selection == scope else { continue }
                let place = list.convert(NSPoint(x: 70, y: list.rect(ofRow: row).midY), to: nil)
                return list.menu(for: try #require(NSEvent.mouseEvent(
                    with: .rightMouseDown, location: place, modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)))
            }
            return nil
        }
        func choose(_ path: String..., of scope: SidebarSelection) async throws {
            var found: NSMenu?
            try await until {
                found = try? menu(of: scope)
                return found != nil
            }
            var menu = try #require(found)
            for title in path.dropLast() { menu = try #require(menu.item(withTitle: title)?.submenu) }
            let index = menu.indexOfItem(withTitle: try #require(path.last))
            #expect(try #require(menu.item(at: index)).isEnabled)
            menu.performActionForItem(at: index)
        }

        let best = try #require(try await catalog.dbPool.read(CollectionList.fetch).collections.first { $0.name == "Best" })
        try await choose("Move To", "Work", of: best.sidebarRow)
        try await until { model.collections.first { $0.name == "Best" }?.groupId == work }
        // A group cannot go into itself or into the one inside it.
        try await until { (try? menu(of: .collectionGroup(trips))) != nil }
        let places = try #require(try menu(of: .collectionGroup(trips))?.item(withTitle: "Move To")?.submenu)
        #expect(places.items.filter { !$0.isSeparatorItem }.map(\.title) == ["Top Level", "Work"])
        try await choose("Move To", "Work", of: .collectionGroup(trips))
        try await until { model.collectionGroups[trips]?.parentId == work }

        let stars = try #require(model.collections.first { $0.kind == .smart })
        try await choose("Edit …", of: stars.sidebarRow)
        #expect(model.ruleDraft?.collectionId == stars.id)
        try await choose("New Collection …", of: .collectionGroup(work))
        #expect(model.namePrompt == .newCollection(in: work))
        try await choose("Delete …", of: .collectionGroup(work))
        #expect(model.collectionGroupPendingDeletion?.id == work)
    }

    /// Drags rows as AppKit does it: the list hands out what is dragged, the view under the
    /// pointer is asked whether it takes it.
    @Test func draggingMovesCollectionsAndGroups() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let (trips, iceland, work, best, prints) = try await catalog.dbPool.write { db in
            let trips = try CollectionGroup.create(db, name: "Trips")
            let iceland = try CollectionGroup.create(db, name: "Iceland", parentId: trips)
            let work = try CollectionGroup.create(db, name: "Work")
            return (trips, iceland, work, try PhotoCollection.create(db, name: "Best", groupId: trips),
                    try PhotoCollection.create(db, name: "Prints"))
        }
        let suite = UUID().uuidString
        let prefs = try #require(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        _ = NSApplication.shared
        let undo = UndoManager()
        undo.groupsByEvent = false
        model.undoManager = undo
        let content = NSHostingView(rootView: LibrarySidebar().environment(model).defaultAppStorage(prefs))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 250, height: 700),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = content
        defer { window.contentView = nil }
        model.observeCatalog()

        func outline(_ view: NSView) -> NSOutlineView? {
            (view as? NSOutlineView) ?? view.subviews.lazy.compactMap { outline($0) }.first
        }
        /// Where each collection and group stands in the list, and the heading as nil.
        func rows() throws -> (list: NSOutlineView, collections: [SidebarSelection?: Int]) {
            content.layoutSubtreeIfNeeded()
            let list = try #require(outline(content))
            var found: [SidebarSelection?: Int] = [:]
            for row in 0..<list.numberOfRows {
                model.selection = .all
                list.selectRowIndexes([row], byExtendingSelection: false)
                switch model.selection {
                case .collection, .collectionGroup: found[model.selection] = row
                default: break
                }
            }
            model.selection = .all
            // The heading is not a choice. It is right above the first group.
            if let first = found.values.min() { found[nil] = first - 1 }
            return (list, found)
        }
        /// The view that takes a drag at this height, and whether there is one.
        func destination(in list: NSOutlineView, y: CGFloat) -> NSView? {
            let point = list.convert(NSPoint(x: 120, y: y), to: nil)
            func deepest(_ view: NSView) -> NSView? {
                guard view.bounds.contains(view.convert(point, from: nil)) else { return nil }
                return view.subviews.reversed().lazy.compactMap { deepest($0) }.first
                    ?? (view.registeredDraggedTypes.isEmpty || view === list ? nil : view)
            }
            return deepest(list)
        }
        /// Picks up a row and lets go over another. Returns whether that one took it.
        func drag(_ item: SidebarSelection, onto target: SidebarSelection?, at height: CGFloat = 0.5) throws -> Bool {
            let (list, rows) = try rows()
            let row = try #require(rows[item])
            let picked = try #require(list.item(atRow: row))
            let writer = try #require(list.dataSource?.outlineView?(list, pasteboardWriterForItem: picked))
            let pasteboard = NSPasteboard(name: .init("folio-test-\(UUID().uuidString)"))
            defer { pasteboard.releaseGlobally() }
            pasteboard.clearContents()
            pasteboard.writeObjects([writer])
            let targetRow = try #require(rows[target])
            let place = list.rect(ofRow: targetRow)
            let y = place.minY + place.height * height
            let view = try #require(destination(in: list, y: y))
            let info = FakeDrag(pasteboard: pasteboard, window: window,
                                location: list.convert(NSPoint(x: 120, y: y), to: nil))
            guard view.draggingEntered(info) != [] else { return false }
            defer { view.draggingEnded(info) }
            return view.draggingUpdated(info) != [] && view.prepareForDragOperation(info) && view.performDragOperation(info)
        }
        func grouped<T>(_ work: () throws -> T) rethrows -> T {
            undo.beginUndoGrouping()
            defer { undo.endUndoGrouping() }
            return try work()
        }
        func place(of collection: Int64) -> Int64? { model.collections.first { $0.id == collection }?.groupId }
        try await until { (try? rows().collections.count) == 6 }

        // Into a group, also at the edge of its row, and next to a collection in one.
        #expect(try grouped { try drag(.collection(prints), onto: .collectionGroup(work), at: 0.05) })
        try await until { place(of: prints) == work }
        #expect(try grouped { try drag(.collection(best), onto: .collection(prints), at: 0.95) })
        try await until { place(of: best) == work }
        // A group with what is in it, and out to the top.
        #expect(try grouped { try drag(.collectionGroup(iceland), onto: .collectionGroup(work)) })
        try await until { model.collectionGroups[iceland]?.parentId == work }
        #expect(try grouped { try drag(.collection(prints), onto: nil) })
        try await until { place(of: prints) == nil }

        // Not where it is already, not into itself and not into what is inside it.
        #expect(try !drag(.collection(best), onto: .collectionGroup(work)))
        #expect(try !drag(.collectionGroup(trips), onto: nil))
        #expect(try !drag(.collectionGroup(work), onto: .collectionGroup(work)))
        #expect(try !drag(.collectionGroup(work), onto: .collectionGroup(iceland)))
        #expect(try !drag(.collectionGroup(work), onto: .collection(best)))

        // ⌘Z takes back one drag at a time, ⇧⌘Z does it again.
        // Other tests change the language meanwhile.
        #expect(["Sammlung verschieben", "Move Collection"].contains(undo.undoActionName))
        undo.undo()
        try await until { place(of: prints) == work }
        undo.undo()
        try await until { model.collectionGroups[iceland]?.parentId == trips }
        undo.redo()
        try await until { model.collectionGroups[iceland]?.parentId == work }
    }

    /// macOS drops a drag whose type no app declares, which the test above cannot see.
    @Test func theAppDeclaresWhatIsDragged() throws {
        let script = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "scripts/release.py")
        #expect(try String(contentsOf: script, encoding: .utf8)
            .contains("UTTypeIdentifier=\"\(CollectionDrag.type.identifier)\""))
    }

    // MARK: On to the next photo

    private func key(_ character: String, _ flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                characters: character, charactersIgnoringModifiers: character, isARepeat: false, keyCode: 0))
    }

    @Test func capsLockAndTheMenuGoOnToTheNextPhoto() throws {
        #expect(PhotoCommand.keyCommand(for: try key("p"), autoAdvance: false) == .flag(.picked))
        #expect(PhotoCommand.keyCommand(for: try key("P", .capsLock), autoAdvance: false) == .andNext(.flag(.picked)))
        #expect(PhotoCommand.keyCommand(for: try key("x"), autoAdvance: true) == .andNext(.flag(.rejected)))
        #expect(PhotoCommand.keyCommand(for: try key("u"), autoAdvance: true) == .andNext(.flag(.unflagged)))
        #expect(PhotoCommand.keyCommand(for: try key("0"), autoAdvance: true) == .andNext(.rate(0)))
        // The grid hands the key on like this.
        let grid = GridCollectionView()
        var commands: [PhotoCommand] = []
        grid.onCommand = { commands.append($0) }
        grid.keyDown(with: try key("P", .capsLock))
        #expect(commands == [.andNext(.flag(.picked))])
        // Only after rating and flagging.
        #expect(PhotoCommand.keyCommand(for: try key("K", .capsLock), autoAdvance: true) == .editKeywords)
        #expect(PhotoCommand.keyCommand(for: try key("p", .command), autoAdvance: true) == nil)
    }

    @Test(arguments: [ViewMode.grid, .loupe]) func flaggingGoesThroughThePhotosEvenIfTheyLeaveTheView(
        _ mode: ViewMode
    ) async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        model.filter.flag = .unflagged
        try await until { model.library.isCurrent && model.items.count == 4 }
        let order = model.items.map(\.id)
        model.select([order[0]], clicked: order[0])
        model.setViewMode(mode)
        model.perform(.andNext(.flag(.picked)))
        #expect(model.focusedID == order[1] && model.selectedIDs == [order[1]])
        try await until { model.items.count == 3 }
        #expect(model.focusedID == order[1])
        // Two keys before the grid has heard of the first.
        model.perform(.andNext(.flag(.rejected)))
        model.perform(.andNext(.flag(.picked)))
        try await until { model.items.map(\.id) == [order[3]] }
        #expect(model.focusedID == order[3] && model.viewMode == mode)
        await model.pendingWrite?.value
        #expect(try await flags() == [1, -1, 1, 0])
    }

    @Test func severalPhotosAndTheLastOneStay() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try await until { model.items.count == 4 }
        let order = model.items.map(\.id)
        model.select([order[0], order[1]], clicked: order[1])
        model.perform(.andNext(.rate(3)))
        #expect(model.selectedIDs == [order[0], order[1]])
        try await until { model.items.filter { $0.rating == 3 }.count == 2 }
        model.select([order[3]], clicked: order[3])
        model.perform(.andNext(.rate(5)))
        #expect(model.selectedIDs == [order[3]])
        try await until { model.items.last?.rating == 5 }
    }
}

/// A drag that is over a window, as AppKit describes it to the view below.
@MainActor private final class FakeDrag: NSObject, @preconcurrency NSDraggingInfo {
    let draggingPasteboard: NSPasteboard
    let draggingDestinationWindow: NSWindow?
    let draggingLocation: NSPoint
    let draggingSourceOperationMask: NSDragOperation = [.copy, .move, .generic]
    var draggedImageLocation: NSPoint { draggingLocation }
    var draggedImage: NSImage? { nil }
    var draggingSource: Any? { nil }
    let draggingSequenceNumber = Int.random(in: 1...Int(Int32.max))
    var draggingFormation = NSDraggingFormation.default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }

    init(pasteboard: NSPasteboard, window: NSWindow, location: NSPoint) {
        draggingPasteboard = pasteboard
        draggingDestinationWindow = window
        draggingLocation = location
    }

    func slideDraggedImage(to screenPoint: NSPoint) {}
    func resetSpringLoading() {}
    func enumerateDraggingItems(
        options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass],
        searchOptions: [NSPasteboard.ReadingOptionKey: Any],
        using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {}
}
