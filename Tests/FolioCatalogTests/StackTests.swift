import FolioCore
import Foundation
import GRDB
import Testing

@testable import FolioCatalog

@Suite struct StackTests {
    let catalog: Catalog
    let folder: Int64

    init() throws {
        catalog = try Catalog(url: SearchTests.temporaryCatalogURL())
        folder = try catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "VOL-T", name: "Extern")
            return try Folder.findOrCreate(db, volumeId: volumeId, path: "Archiv/2016")
        }
    }

    /// Adds a photo taken `minute` minutes into the day.
    @discardableResult
    private func add(
        _ name: String, in otherFolder: Int64? = nil, minute: Int = 0, rating: Int = 0, flag: PhotoFlag = .unflagged
    ) throws -> Int64 {
        try catalog.dbPool.write { db in
            var file = FileRecord(folderId: otherFolder ?? folder, name: name, size: 1, mtime: .now, partialHash: name)
            try file.insert(db)
            var asset = Asset(
                uuid: UUID().uuidString.lowercased(),
                fileId: try #require(file.id),
                captureTime: try PhotoFilterTests.day(2016, 8, 1).addingTimeInterval(Double(minute) * 60),
                width: nil,
                height: nil,
                rating: rating,
                flag: flag.rawValue
            )
            try asset.insert(db)
            let id = try #require(asset.id)
            try ExifRecord(assetId: id).insert(db)
            return id
        }
    }

    private func grid(_ filter: PhotoFilter = PhotoFilter(), collapsed: Bool) throws -> [GridPhoto] {
        try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db, filter: filter, collapsingStacks: collapsed) }
    }

    private func stackCount() throws -> Int {
        try catalog.dbPool.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM stack") ?? 0 }
    }

    @Test func aCollapsedStackShowsItsCoverWithTheNumberOfPhotos() throws {
        let a = try add("a.cr2", minute: 0)
        let b = try add("b.cr2", minute: 1)
        let c = try add("c.cr2", minute: 2)
        try add("d.cr2", minute: 3)
        try catalog.dbPool.write { db in _ = try PhotoStack.group(db, assetIds: [a, b, c], cover: b) }

        let collapsed = try grid(collapsed: true)
        #expect(collapsed.map(\.fileName) == ["b.cr2", "d.cr2"])
        #expect(collapsed.map(\.stackCount) == [3, 0])
        #expect(collapsed.map(\.isStackCover) == [true, false])

        // Expanded, the members stand where the cover belongs, the cover first.
        let expanded = try grid(collapsed: false)
        #expect(expanded.map(\.fileName) == ["b.cr2", "a.cr2", "c.cr2", "d.cr2"])
        #expect(expanded.map(\.isStackCover) == [true, false, false, false])
        #expect(expanded.map(\.stackCount) == [3, 3, 3, 0])
    }

    /// The command line picks photos by their ids alone. They come in the order the grid
    /// shows with open stacks, also for photos that share their time and name.
    @Test func theIdsAloneComeInTheOrderOfTheGrid() throws {
        let late = try add("late.cr2", minute: 9, rating: 5)
        let twins = try ["A", "B", "C"].map { path in
            let copies = try catalog.dbPool.write { db in
                try Folder.findOrCreate(db, volumeId: Volume.findOrCreate(db, uuid: "VOL-T", name: "Extern"), path: path)
            }
            return try add("twin.cr2", in: copies, minute: 2)
        }
        let cover = try add("cover.dng", minute: 5, rating: 5)
        let early = try add("early.cr2", minute: 0, rating: 5)
        // The stack stands where its cover belongs, although one member is the earliest.
        try catalog.dbPool.write { db in _ = try PhotoStack.group(db, assetIds: [early, late, cover], cover: cover) }

        func ids(_ filter: PhotoFilter) throws -> [Int64] {
            try catalog.dbPool.read { db in try GridPhoto.fetchIds(db, filter: filter) }
        }
        #expect(try ids(PhotoFilter()) == twins + [cover, early, late])
        for filter in [PhotoFilter(), PhotoFilter(minimumRating: 5), PhotoFilter(text: "twin"), PhotoFilter(text: "nothing")] {
            #expect(try ids(filter) == grid(filter, collapsed: false).map(\.id))
        }
    }

    @Test func aStackNeverHidesAPhotoTheFilterLooksFor() throws {
        let original = try add("a.cr2", rating: 5)
        let result = try add("a-dxo.dng")
        try catalog.dbPool.write { db in _ = try PhotoStack.group(db, assetIds: [original, result], cover: result) }

        // Only the original has five stars, so it stands for the stack.
        let shown = try grid(PhotoFilter(minimumRating: 5), collapsed: true)
        #expect(shown.map(\.fileName) == ["a.cr2"])
        // It stands for the stack there, so it carries the number of photos.
        #expect(shown.first?.isStackCover == true)
        #expect(shown.first?.stackCount == 2)
        #expect(try grid(collapsed: true).map(\.fileName) == ["a-dxo.dng"])

        // The representative carries its own edit, even in a filtered stack.
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        try catalog.dbPool.write { db in
            var settings = DevelopSettings()
            settings.tone.exposure = 1
            try Edit.save(db, assetId: original, settings: settings, now: now)
            try Edit.markRendered(db, assetId: original, updatedAt: now)
        }
        let filter = PhotoFilter(text: "a.cr2", minimumRating: 5)
        let edited = try #require(grid(filter, collapsed: true).first)
        #expect(edited.id == original && edited.isEdited && edited.renderStamp != nil)
        #expect(try grid(filter, collapsed: false).first?.renderStamp == edited.renderStamp)
        let cover = try #require(grid(collapsed: true).first)
        #expect(cover.id == result && !cover.isEdited && cover.renderStamp == nil)
        try catalog.dbPool.write { db in try Edit.save(db, assetId: original, settings: DevelopSettings()) }
        let pending = try #require(grid(filter, collapsed: true).first)
        #expect(!pending.isEdited && pending.renderStamp == edited.renderStamp)
    }

    @Test func groupingTakesWholeStacksAlongAndUngroupingDissolvesThem() throws {
        let ids = try (0..<5).map { try add("p\($0).cr2", minute: $0) }
        try catalog.dbPool.write { db in
            _ = try PhotoStack.group(db, assetIds: [ids[0], ids[1]])
            _ = try PhotoStack.group(db, assetIds: [ids[2], ids[3]])
            // One photo of each stack is enough to merge the two.
            _ = try PhotoStack.group(db, assetIds: [ids[1], ids[2]])
        }
        #expect(try stackCount() == 1)
        #expect(try grid(collapsed: true).map(\.fileName) == ["p0.cr2", "p4.cr2"])
        #expect(try grid(collapsed: true).first?.stackCount == 4)

        // A single photo makes no stack.
        let none = try catalog.dbPool.write { db in try PhotoStack.group(db, assetIds: [ids[4]]) }
        #expect(none == nil)

        try catalog.dbPool.write { db in try PhotoStack.ungroup(db, assetIds: [ids[3]]) }
        #expect(try stackCount() == 0)
        let single = try grid(collapsed: true)
        #expect(single.count == 5)
        #expect(single.allSatisfy { $0.stackId == nil && $0.stackCount == 0 })
    }

    @Test func aStackSurvivesLosingAPhotoOnlyWithTwoLeft() throws {
        let a = try add("a.cr2", minute: 0)
        let b = try add("b.cr2", minute: 1)
        let c = try add("c.cr2", minute: 2)
        try catalog.dbPool.write { db in
            _ = try PhotoStack.group(db, assetIds: [a, b, c], cover: a)
            // The cover leaves the catalog: another member takes its place.
            try Asset.remove(db, assetIds: [a])
        }
        #expect(try grid(collapsed: true).map(\.fileName) == ["b.cr2"])
        #expect(try grid(collapsed: true).first?.stackCount == 2)

        try catalog.dbPool.write { db in try Asset.remove(db, assetIds: [b]) }
        #expect(try stackCount() == 0)
        #expect(try grid(collapsed: true).map(\.stackCount) == [0])
    }

    @Test func aResultGoesOnTopAndTakesOverWhatItLacks() throws {
        let original = try add("a.cr2", rating: 4, flag: .picked)
        let bare = try add("a-dxo.dng")
        let rated = try add("a-dxo.jpg", rating: 2)
        try catalog.dbPool.write { db in
            try Keyword.assign(db, names: ["Island"], to: [original])
            try Keyword.assign(db, names: ["Export"], to: [rated])
            try PhotoStack.attach(db, result: rated, to: original)
            try PhotoStack.attach(db, result: bare, to: original)
        }

        let photos = try grid(collapsed: false)
        #expect(photos.first?.fileName == "a-dxo.dng")
        #expect(photos.allSatisfy { $0.stackCount == 3 })
        let byName = Dictionary(uniqueKeysWithValues: photos.map { ($0.fileName, $0) })
        #expect(byName["a-dxo.dng"]?.rating == 4)
        #expect(byName["a-dxo.dng"]?.flag == .picked)
        // Its own rating and keywords stay.
        #expect(byName["a-dxo.jpg"]?.rating == 2)

        let (bareDetail, ratedDetail) = try catalog.dbPool.read { db in
            (try PhotoDetail.fetch(db, assetId: bare), try PhotoDetail.fetch(db, assetId: rated))
        }
        #expect(bareDetail?.keywords == ["Island"])
        #expect(bareDetail?.originalName == "a.cr2")
        #expect(bareDetail?.stackCount == 3)
        #expect(ratedDetail?.keywords == ["Export"])

        // The result stays when its original leaves the catalog.
        try catalog.dbPool.write { db in try Asset.remove(db, assetIds: [original]) }
        let left = try catalog.dbPool.read { db in try PhotoDetail.fetch(db, assetId: bare) }
        #expect(left?.originalName == nil)
        #expect(try grid(collapsed: true).map(\.fileName) == ["a-dxo.dng"])
    }

    @Test func aDevelopedPhotoStandsForItsOriginalWhenHandedOut() throws {
        let original = try add("a.cr2")
        let result = try add("a-dxo.dng")
        let other = try add("b.cr2")
        try catalog.dbPool.write { db in try PhotoStack.attach(db, result: result, to: original) }

        let originals = try catalog.dbPool.read { db in
            try HandoffOriginal.fetch(db, assetIds: [result, original, other])
        }
        #expect(originals.map(\.fileName) == ["a.cr2", "b.cr2"])
        #expect(originals.first?.relativePath == "Archiv/2016/a.cr2")
    }

    @Test func aResultTakesOverLabelAndTextsItDoesNotHave() throws {
        let original = try add("a.cr2")
        let bare = try add("a-dxo.dng")
        let written = try add("a-dxo.tif")
        try catalog.dbPool.write { db in
            try db.execute(
                sql: "UPDATE asset SET colorLabel = 3, title = 'Harbour', caption = 'Morning' WHERE id = ?",
                arguments: [original])
            try db.execute(sql: "UPDATE asset SET colorLabel = 1, title = 'Print' WHERE id = ?", arguments: [written])
            for result in [bare, written] { try PhotoStack.attach(db, result: result, to: original) }
        }
        let rows = try catalog.dbPool.read { db in
            try Row.fetchAll(
                db, sql: "SELECT colorLabel, title, caption FROM asset WHERE id <> ? ORDER BY id", arguments: [original])
        }
        #expect(rows.map { $0["colorLabel"] } == [3, 1])
        #expect(rows.map { $0["title"] } == ["Harbour", "Print"])
        #expect(rows.map { $0["caption"] } == ["Morning", "Morning"])
    }

    @Test func aFileSaysWhichAppWroteItWhateverTheVersion() {
        let pureRAW = ExternalDeveloper(name: "Rauschen weg", appPath: "/Applications/DxO PureRAW 4.app")
        #expect(pureRAW.wrote("DxO PureRAW 4"))
        #expect(pureRAW.wrote("DxO PureRAW 3.7.1"))
        #expect(pureRAW.wrote("dxo pureraw"))
        #expect(!pureRAW.wrote("DxO PhotoLab 8"))
        #expect(!pureRAW.wrote("DxO PureRAWish"))
        #expect(!pureRAW.wrote("Folio"))
        #expect(!ExternalDeveloper(name: "X", appPath: "/Applications/42.app").wrote("42"))
        #expect(ExternalDeveloper.isPureRAW("DxO PureRAW 5"))
    }

    /// PureRAW cannot read the TIFF an image editor saved, nor a DNG it made itself.
    @Test func theWholeChainLeadsBackToItsStart() throws {
        let raw = try add("a.cr2")
        let dng = try add("a-dxo.dng")
        let tiff = try add("a-dxo-Edit.tif")
        let (left, right) = (try add("c.tif"), try add("d.tif"))
        try catalog.dbPool.write { db in
            try PhotoStack.attach(db, result: dng, to: raw)
            try EditedCopy.record(db, copy: tiff, of: dng)
            // Nothing makes such a pair, but it must not hang.
            try PhotoStack.attach(db, result: left, to: right)
            try PhotoStack.attach(db, result: right, to: left)
        }

        func originals(_ ids: [Int64]) throws -> [String] {
            try catalog.dbPool.read { db in try HandoffOriginal.fetch(db, assetIds: ids).map(\.fileName) }
        }
        #expect(try originals([tiff]) == ["a.cr2"])
        #expect(try originals([tiff, dng, raw]) == ["a.cr2"])
        #expect(try originals([left]).count == 1)
        #expect(try grid(collapsed: true).first { $0.id == tiff }?.stackCount == 3)

        // Without the start of the chain it begins with what is left.
        try catalog.dbPool.write { db in try db.execute(sql: "DELETE FROM asset WHERE id = ?", arguments: [raw]) }
        #expect(try originals([tiff]) == ["a-dxo.dng"])
    }

    @Test func editedCopiesAreForgottenWithTheirPhoto() throws {
        let source = try add("a.dng")
        let copy = try add("a-Edit.tif")
        try catalog.dbPool.write { db in
            try EditedCopy.record(db, copy: copy, of: source)
            try EditedCopy.record(db, copy: copy, of: source)
        }
        #expect(try catalog.dbPool.read(EditedCopy.fetchAll).map(\.fileName) == ["a-Edit.tif"])
        #expect(try catalog.dbPool.read(EditedCopyFolder.fetchAll).map(\.path) == ["Archiv/2016"])
        #expect(try catalog.dbPool.read { db in try EditedCopy.ids(db, among: [source, copy]) } == [copy])

        try catalog.dbPool.write { db in try db.execute(sql: "DELETE FROM asset WHERE id = ?", arguments: [copy]) }
        #expect(try catalog.dbPool.read(EditedCopy.fetchAll).isEmpty)
        #expect(try catalog.dbPool.read(EditedCopyFolder.fetchAll).isEmpty)
    }

    @Test func handoffsWaitAndRunOut() throws {
        let a = try add("a.cr2")
        let b = try add("b.cr2")
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        try catalog.dbPool.write { db in
            var developer = ExternalDeveloper(name: "DxO PureRAW 4", appPath: "/Applications/DxO PureRAW 4.app")
            try developer.insert(db)
            let id = try #require(developer.id)
            try ExternalHandoff.record(db, assetIds: [a, b], developerId: id, at: start)
            // Sending again does not double the entry.
            try ExternalHandoff.record(db, assetIds: [a], developerId: id, at: start.addingTimeInterval(60))
        }
        var handoffs = try catalog.dbPool.read { db in try ExternalHandoff.fetchAll(db) }
        #expect(handoffs.map(\.fileName) == ["a.cr2", "b.cr2"])
        #expect(handoffs.first?.sentAt == start.addingTimeInterval(60))

        try catalog.dbPool.write { db in
            try ExternalHandoff.markCollected(db, ids: [handoffs[0].id], at: start.addingTimeInterval(120))
        }
        #expect(try catalog.dbPool.read { db in try HandoffSummary.fetch(db) } == HandoffSummary(waiting: 1, open: 2))

        // The served entry lingers for a second file, then goes. The other waits a week.
        let givenUp = try catalog.dbPool.write { db in
            try ExternalHandoff.expire(db, now: start.addingTimeInterval(3_600))
        }
        #expect(givenUp == 0)
        handoffs = try catalog.dbPool.read { db in try ExternalHandoff.fetchAll(db) }
        #expect(handoffs.map(\.fileName) == ["b.cr2"])
        let later = try catalog.dbPool.write { db in
            try ExternalHandoff.expire(db, now: start.addingTimeInterval(8 * 86_400))
        }
        #expect(later == 1)
        #expect(try catalog.dbPool.read { db in try HandoffSummary.fetch(db) } == HandoffSummary())
    }

    @Test func aDeveloperKnowsWhereItsResultsGo() throws {
        var developer = ExternalDeveloper(name: "DxO PureRAW 4", appPath: "/Applications/DxO PureRAW 4.app")
        let directory = URL(filePath: "/Volumes/Fotos/2016", directoryHint: .isDirectory)
        #expect(developer.outputFolder(forOriginalIn: directory).path == "/Volumes/Fotos/2016/DxO")
        #expect(developer.accepts(extension: "DNG"))
        #expect(developer.accepts(extension: "tif"))

        developer.outputKind = .besideOriginal
        #expect(developer.outputFolder(forOriginalIn: directory).path == "/Volumes/Fotos/2016")
        developer.outputKind = .fixedFolder
        developer.outputPath = "/Volumes/Fotos/DxO RAW"
        #expect(developer.outputFolder(forOriginalIn: directory).path == "/Volumes/Fotos/DxO RAW")
        developer.types = [.dng]
        #expect(developer.resultTypes == "dng")
        #expect(!developer.accepts(extension: "jpg"))

        try catalog.dbPool.write { db in
            try developer.insert(db)
            var other = ExternalDeveloper(name: "Capture One", appPath: "/Applications/Capture One.app")
            try other.insert(db)
        }
        let found = try catalog.dbPool.read { db in
            (try ExternalDeveloper.find(db, named: "pureraw"), try ExternalDeveloper.find(db, named: "e"))
        }
        #expect(found.0?.name == "DxO PureRAW 4")
        #expect(found.0?.outputKind == .fixedFolder)
        // "e" fits both, so it names none.
        #expect(found.1 == nil)
    }

    @Test func theCatalogRemembersSettings() throws {
        try catalog.dbPool.write { db in
            #expect(try CatalogSetting.value(db, key: "x") == nil)
            try CatalogSetting.set(db, key: "x", value: "1")
            try CatalogSetting.set(db, key: "x", value: "2")
            #expect(try CatalogSetting.value(db, key: "x") == "2")
        }
    }
}
