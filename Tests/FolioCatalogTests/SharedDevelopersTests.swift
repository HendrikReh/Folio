import Foundation
import GRDB
import Testing

@testable import FolioCatalog

/// The external developers every catalog shares, and the rows each catalog has for them.
@Suite struct SharedDevelopersTests {
    let folder: URL
    let shared: SharedSettings
    let first: Catalog
    let second: Catalog

    init() throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "folio-developers-\(UUID().uuidString)", directoryHint: .isDirectory)
        self.folder = folder
        shared = try SharedSettings(url: folder.appending(path: "Shared.sqlite"))
        first = try Catalog(url: folder.appending(path: "First.folio", directoryHint: .isDirectory))
        second = try Catalog(url: folder.appending(path: "Second.folio", directoryHint: .isDirectory))
    }

    private func clean() { try? FileManager.default.removeItem(at: folder) }

    /// Enters a developer whose subfolder tells it from others.
    @discardableResult
    private func add(_ name: String, _ subfolder: String = "DxO", to catalog: Catalog) throws -> Int64 {
        try catalog.dbPool.write { db in
            var developer = ExternalDeveloper(name: name, appPath: "/Applications/App.app", outputPath: subfolder)
            try developer.insert(db)
            return try #require(developer.id)
        }
    }

    private func change(_ name: String, to subfolder: String, in catalog: Catalog) throws {
        try catalog.dbPool.write { db in
            var developer = try #require(try ExternalDeveloper.find(db, named: name))
            developer.outputPath = subfolder
            try developer.update(db)
        }
    }

    private func remove(_ name: String, from catalog: Catalog) throws {
        try catalog.dbPool.write { db in _ = try ExternalDeveloper.find(db, named: name)?.delete(db) }
    }

    private func developers(_ catalog: Catalog) throws -> [String: String] {
        let all = try catalog.dbPool.read(ExternalDeveloper.fetchAll)
        return Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0.outputPath) })
    }

    private func list(_ shared: SharedSettings) throws -> [String: String] {
        let rows = try shared.database.read { db in try Row.fetchAll(db, sql: "SELECT name, outputPath FROM developer") }
        return Dictionary(uniqueKeysWithValues: rows.map { ($0["name"], $0["outputPath"]) })
    }

    /// Notes that one original is out at the developer.
    private func handOut(to developerId: Int64, in catalog: Catalog) throws {
        try catalog.dbPool.write { db in
            let volume = try Volume.findOrCreate(db, uuid: "VOL", name: "Photos")
            let folder = try Folder.findOrCreate(db, volumeId: volume, path: "Shoot")
            var file = FileRecord(folderId: folder, name: "a.cr2", size: 1, mtime: .now, partialHash: "a")
            try file.insert(db)
            var asset = Asset(
                uuid: UUID().uuidString, fileId: try #require(file.id), captureTime: nil, width: nil, height: nil)
            try asset.insert(db)
            try ExternalHandoff.record(db, assetIds: [try #require(asset.id)], developerId: developerId)
        }
    }

    private func waitingAt(_ catalog: Catalog) throws -> [Int64] {
        try catalog.dbPool.read { db in try ExternalHandoff.fetchAll(db).map(\.developerId) }
    }

    @Test func catalogsShareTheirDevelopers() throws {
        defer { clean() }
        try add("PureRAW", to: first)
        try add("Other", "Out", to: second)
        try shared.join(first)
        try shared.join(second)
        try shared.join(first)
        let both = ["PureRAW": "DxO", "Other": "Out"]
        #expect(try list(shared) == both)
        #expect(try developers(first) == both && developers(second) == both)
    }

    /// Every catalog entered an installed PureRAW by itself so far.
    @Test func theSameDeveloperInTwoCatalogsIsOne() throws {
        defer { clean() }
        try add("PureRAW", to: first)
        try add("PureRAW", to: second)
        for catalog in [first, second, first] { try shared.join(catalog) }
        #expect(try list(shared) == ["PureRAW": "DxO"])
        #expect(try developers(first).count == 1 && developers(second).count == 1)
    }

    @Test func developersOfOneNameWithOtherSettingsBothStay() throws {
        defer { clean() }
        try add("PureRAW", to: first)
        let other = try add("PureRAW", "Out", to: second)
        try handOut(to: other, in: second)
        // A third catalog with the second one's version goes with that, not with a new number.
        let third = try Catalog(url: folder.appending(path: "Third.folio", directoryHint: .isDirectory))
        try add("PureRAW", "Out", to: third)
        for catalog in [first, second, third, first] { try shared.join(catalog) }

        let both = ["PureRAW": "DxO", "PureRAW (2)": "Out"]
        #expect(try list(shared) == both)
        #expect(try developers(first) == both && developers(second) == both && developers(third) == both)
        #expect(try waitingAt(second) == [other])
    }

    @Test func aChangeReachesTheOtherCatalogAndWaitingOriginalsStay() throws {
        defer { clean() }
        try add("PureRAW", to: first)
        try shared.join(first)
        try shared.join(second)
        let id = try #require(try second.dbPool.read { db in try ExternalDeveloper.find(db, named: "PureRAW")?.id })
        try handOut(to: id, in: second)

        try change("PureRAW", to: "Out", in: first)
        try shared.syncDevelopers(with: first)
        try shared.join(second)
        #expect(try developers(second) == ["PureRAW": "Out"])
        #expect(try waitingAt(second) == [id])
        #expect(try second.dbPool.read { db in try ExternalDeveloper.fetchOne(db, key: id)?.outputPath } == "Out")
    }

    @Test func aRemovedDeveloperStaysWhereOriginalsAreOut() throws {
        defer { clean() }
        try add("PureRAW", to: first)
        try shared.join(first)
        try shared.join(second)
        let id = try #require(try second.dbPool.read { db in try ExternalDeveloper.find(db, named: "PureRAW")?.id })
        try handOut(to: id, in: second)

        try remove("PureRAW", from: first)
        try shared.syncDevelopers(with: first)
        #expect(try list(shared).isEmpty)
        for _ in 1...2 {
            try shared.join(second)
            #expect(try waitingAt(second) == [id])
            #expect(try list(shared).isEmpty)
        }
        // A catalog opened in between does not get it back.
        try shared.join(first)
        #expect(try developers(first).isEmpty)

        _ = try second.dbPool.write(ExternalHandoff.removeAll)
        try shared.join(second)
        #expect(try developers(second).isEmpty)
    }

    @Test func whatAnEarlierFolioChangedCounts() throws {
        defer { clean() }
        try add("PureRAW", to: first)
        try add("Other", to: first)
        try shared.join(first)
        try shared.join(second)

        // Folio 0.10.1 knows only the catalog's table.
        try change("PureRAW", to: "Out", in: first)
        try remove("Other", from: first)
        try add("Third", to: first)
        try shared.join(first)
        let now = ["PureRAW": "Out", "Third": "DxO"]
        #expect(try list(shared) == now && developers(first) == now)
        try shared.join(second)
        #expect(try developers(second) == now)
    }

    @Test func changesOnBothSidesBothStay() throws {
        defer { clean() }
        let id = try add("PureRAW", to: first)
        try handOut(to: id, in: first)
        try shared.join(first)
        try shared.join(second)
        try change("PureRAW", to: "Here", in: first)
        try change("PureRAW", to: "There", in: second)
        for catalog in [first, second, first] { try shared.join(catalog) }

        let both = ["PureRAW": "Here", "PureRAW (2)": "There"]
        #expect(try list(shared) == both)
        #expect(try developers(first) == both && developers(second) == both)
        #expect(try waitingAt(first) == [id])
    }

    /// Removed in one catalog, changed in the other: the change is the newer wish.
    @Test func aChangedDeveloperIsNotRemoved() throws {
        defer { clean() }
        try add("PureRAW", to: first)
        try shared.join(first)
        try shared.join(second)
        try remove("PureRAW", from: first)
        try change("PureRAW", to: "Out", in: second)
        try shared.join(second)
        try shared.join(first)
        #expect(try list(shared) == ["PureRAW": "Out"])
        #expect(try developers(first) == ["PureRAW": "Out"])
    }

    @Test func aLostListComesBackAndWaitingOriginalsStay() throws {
        defer { clean() }
        let id = try add("PureRAW", to: first)
        try handOut(to: id, in: first)
        try shared.join(first)
        try shared.join(second)

        let new = try SharedSettings(url: folder.appending(path: "New.sqlite"))
        try new.join(first)
        try new.join(second)
        #expect(try list(new) == ["PureRAW": "DxO"])
        #expect(try developers(first) == ["PureRAW": "DxO"] && developers(second) == ["PureRAW": "DxO"])
        #expect(try waitingAt(first) == [id])
    }

    @Test func aRemovedPureRawDoesNotComeBackInANewCatalog() throws {
        defer { clean() }
        try first.dbPool.write { db in try CatalogSetting.set(db, key: ExternalDeveloper.seededKey, value: "1") }
        try shared.join(first)
        try shared.join(second)
        #expect(try second.dbPool.read { db in try CatalogSetting.value(db, key: ExternalDeveloper.seededKey) } == "1")
    }

    @Test func restoringABackupKeepsTheListAsItIs() throws {
        defer { clean() }
        let url = folder.appending(path: "Third.folio", directoryHint: .isDirectory)
        let backup: URL
        do {
            let catalog = try Catalog(url: url)
            try add("PureRAW", to: catalog)
            try shared.join(catalog)
            backup = try CatalogBackup.create(catalog)
            try change("PureRAW", to: "Out", in: catalog)
            try add("Other", to: catalog)
            try shared.syncDevelopers(with: catalog)
        }
        let restored = try CatalogBackup.restore(of: backup, catalogURL: url)
        try shared.join(restored)
        let now = ["PureRAW": "Out", "Other": "DxO"]
        #expect(try list(shared) == now && developers(restored) == now)
        #expect(try CatalogBackup.problems(of: restored).isEmpty)
    }

    @Test func theCommandLineFollowsTheListOfAJoinedCatalog() throws {
        defer { clean() }
        let url = folder.appending(path: "Shared.sqlite")
        try add("PureRAW", to: first)
        try shared.join(first)
        try shared.join(second)
        try change("PureRAW", to: "Out", in: first)
        try shared.syncDevelopers(with: first)
        try SharedSettings.syncDevelopers(ofJoined: second, url: url)
        #expect(try developers(second) == ["PureRAW": "Out"])

        // Another list, e.g. the real one while the catalog was made for a trial.
        let other = folder.appending(path: "Other.sqlite")
        _ = try SharedSettings(url: other)
        try SharedSettings.syncDevelopers(ofJoined: second, url: other)
        #expect(try list(SharedSettings(url: other)).isEmpty)
        #expect(try developers(second) == ["PureRAW": "Out"])
    }

    @Test func theCommandLineLeavesOtherCatalogsAlone() throws {
        defer { clean() }
        try add("PureRAW", to: first)
        try shared.join(first)
        try SharedSettings.syncDevelopers(ofJoined: second, url: folder.appending(path: "Shared.sqlite"))
        #expect(try developers(second).isEmpty)

        let missing = folder.appending(path: "Missing/Shared.sqlite")
        try SharedSettings.syncDevelopers(ofJoined: first, url: missing)
        #expect(!FileManager.default.fileExists(atPath: missing.deletingLastPathComponent().path))
    }

    @Test func nothingIsWrittenWhenBothSidesAgree() throws {
        defer { clean() }
        try add("PureRAW", to: first)
        try shared.join(first)
        let before = try first.dbPool.write { db in db.totalChangesCount }
        let listBefore = try shared.database.write { db in db.totalChangesCount }
        try shared.join(first)
        #expect(try first.dbPool.write { db in db.totalChangesCount } == before)
        #expect(try shared.database.write { db in db.totalChangesCount } == listBefore)
    }

    /// Lists made before external developers joined have only the presets.
    @Test func aListWithPresetsOnlyIsBroughtUpToDate() throws {
        defer { clean() }
        let url = folder.appending(path: "Old.sqlite")
        do {
            let old = try SharedSettings(url: url)
            try old.database.write { db in
                try db.execute(sql: "DROP TABLE developer; DELETE FROM grdb_migrations WHERE identifier = 'v2-developers'")
                try DevelopPreset.save(db, name: "Soft", settings: .init())
            }
        }
        let list = try SharedSettings(url: url)
        try add("PureRAW", to: first)
        try list.join(first)
        #expect(try self.list(list) == ["PureRAW": "DxO"])
        #expect(try list.database.read(DevelopPreset.fetchAll).map(\.name) == ["Soft"])
    }
}
