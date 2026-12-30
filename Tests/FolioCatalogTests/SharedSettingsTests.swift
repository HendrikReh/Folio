import FolioCore
import Foundation
import GRDB
import Testing

@testable import FolioCatalog

/// The presets every catalog shares, and the copy each catalog keeps of them.
@Suite struct SharedSettingsTests {
    let folder: URL

    init() {
        folder = FileManager.default.temporaryDirectory
            .appending(path: "folio-shared-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    private func list(_ name: String = "Shared") throws -> SharedSettings {
        try SharedSettings(url: folder.appending(path: "Support/\(name).sqlite"))
    }

    private func catalog(_ name: String) throws -> Catalog {
        try Catalog(url: folder.appending(path: "\(name).folio", directoryHint: .isDirectory))
    }

    /// Saves a preset whose contrast tells it from others.
    private func save(_ name: String, _ contrast: Double, in database: any DatabaseWriter) throws {
        var settings = DevelopSettings()
        settings.tone.contrast = contrast
        _ = try database.write { db in try DevelopPreset.save(db, name: name, settings: settings) }
    }

    private func remove(_ name: String, in database: any DatabaseWriter) throws {
        _ = try database.write { db in try DevelopPreset.filter(Column("name") == name).deleteAll(db) }
    }

    private func presets(_ database: any DatabaseReader) throws -> [String: Double] {
        let all = try database.read(DevelopPreset.fetchAll)
        return Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0.settings.tone.contrast) })
    }

    @Test func catalogsShareTheirPresets() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let shared = try list()
        let first = try catalog("First"), second = try catalog("Second")
        try save("Soft", 10, in: first.dbPool)
        try save("Hard", 40, in: second.dbPool)

        try shared.join(first)
        try shared.join(second)
        #expect(try presets(shared.database) == ["Soft": 10, "Hard": 40])
        #expect(try presets(second.dbPool) == ["Soft": 10, "Hard": 40])

        try shared.join(first)
        #expect(try presets(first.dbPool) == ["Soft": 10, "Hard": 40])
    }

    @Test func presetsOfOneNameBothStay() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let shared = try list()
        let first = try catalog("First"), second = try catalog("Second"), third = try catalog("Third")
        try save("Soft", 10, in: first.dbPool)
        try save("soft", 20, in: second.dbPool)
        try save("Soft", 10, in: third.dbPool)

        for catalog in [first, second, third, first] { try shared.join(catalog) }
        #expect(try presets(shared.database) == ["Soft": 10, "soft 2": 20])
    }

    @Test func changesInTheListReachACatalogOpenedLater() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let shared = try list()
        let first = try catalog("First"), second = try catalog("Second")
        try save("Soft", 10, in: first.dbPool)
        try save("Hard", 40, in: first.dbPool)
        try shared.join(first)
        try shared.join(second)

        // With the second catalog open: one preset goes, one changes.
        try remove("Soft", in: shared.database)
        try save("Hard", 50, in: shared.database)
        try shared.copy(to: second)
        #expect(try presets(second.dbPool) == ["Hard": 50])

        // The first catalog's old copy must not bring them back.
        try shared.join(first)
        #expect(try presets(shared.database) == ["Hard": 50])
        #expect(try presets(first.dbPool) == ["Hard": 50])
    }

    @Test func whatAnEarlierFolioSavedInTheCatalogIsAdded() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let shared = try list()
        let catalog = try catalog("First")
        try save("Soft", 10, in: catalog.dbPool)
        try shared.join(catalog)

        // Folio 0.10.1 knows only the catalog's table.
        try save("Hard", 40, in: catalog.dbPool)
        try shared.join(catalog)
        #expect(try presets(shared.database) == ["Soft": 10, "Hard": 40])
    }

    @Test func sharedPresetsKeepUnsupportedRecipesAndRejectReplacement() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = try catalog("First")
        let destination = try catalog("Second")
        let shared = try list()
        let text = #"{"process_version":7,"tone":{"new":true}}"#
        try source.dbPool.write { db in
            var preset = DevelopPreset(id: nil, name: "Soft", foldedName: Keyword.fold("Soft"), settingsJSON: text)
            try preset.insert(db)
        }
        try shared.join(source)
        #expect(throws: DevelopSettings.CompatibilityError.self) {
            try save("SOFT", 20, in: shared.database)
        }
        try shared.join(destination)
        let copy = try #require(try destination.dbPool.read(DevelopPreset.fetchAll).first)
        #expect(copy.settingsJSON == text)
        #expect(copy.settings.json == text)
        #expect(copy.settings.compatibilityError == .unsupportedVersion(7))
    }

    @Test func aLostListComesBackFromTheCatalog() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let catalog = try catalog("First")
        try save("Soft", 10, in: catalog.dbPool)
        try list().join(catalog)

        let new = try list("New")
        try new.join(catalog)
        #expect(try presets(new.database) == ["Soft": 10])
        #expect(try presets(catalog.dbPool) == ["Soft": 10])
    }

    @Test func aDamagedListIsSetAsideAndMadeAgain() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let catalog = try catalog("First")
        try save("Soft", 10, in: catalog.dbPool)
        try list().join(catalog)
        let support = folder.appending(path: "Support")
        let damaged = Data(repeating: 0x5A, count: 8192)
        try damaged.write(to: support.appending(path: "Shared.sqlite"))

        let new = try list()
        try new.join(catalog)
        #expect(try presets(new.database) == ["Soft": 10])
        let kept = try FileManager.default.contentsOfDirectory(atPath: support.path).filter { $0.contains("damaged") }
        #expect(kept.count == 1)
        #expect(try Data(contentsOf: support.appending(path: try #require(kept.first))) == damaged)
    }

    @Test func restoringABackupBringsItsPresetsBack() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let shared = try list()
        let url = folder.appending(path: "First.folio", directoryHint: .isDirectory)
        let backup: URL
        do {
            let catalog = try Catalog(url: url)
            try save("Soft", 10, in: catalog.dbPool)
            try shared.join(catalog)
            backup = try CatalogBackup.create(catalog)
            try remove("Soft", in: shared.database)
            try save("Hard", 40, in: shared.database)
            try shared.copy(to: catalog)
            #expect(try presets(catalog.dbPool) == ["Hard": 40])
        }

        let restored = try CatalogBackup.restore(of: backup, catalogURL: url)
        try shared.join(restored)
        #expect(try presets(shared.database) == ["Soft": 10, "Hard": 40])
        #expect(try CatalogBackup.problems(of: restored).isEmpty)
    }

    @Test func aCurrentCopyIsNotWrittenAgain() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let shared = try list()
        let catalog = try catalog("First")
        try save("Soft", 10, in: catalog.dbPool)
        try shared.join(catalog)

        let before = try catalog.dbPool.read { db in try DevelopPreset.fetchAll(db).map(\.id) }
        let changes = try catalog.dbPool.write { db in db.totalChangesCount }
        try shared.join(catalog)
        try shared.copy(to: catalog)
        #expect(try catalog.dbPool.write { db in db.totalChangesCount } == changes)
        #expect(try catalog.dbPool.read { db in try DevelopPreset.fetchAll(db).map(\.id) } == before)
    }

    @Test func theListOpensAgainAsTheSameOne() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let catalog = try catalog("First")
        try save("Soft", 10, in: catalog.dbPool)
        try list().join(catalog)
        let again = try list()
        try remove("Soft", in: again.database)
        // A list with another identity would add the preset again.
        try again.join(catalog)
        #expect(try presets(again.database).isEmpty)
        #expect(try presets(catalog.dbPool).isEmpty)
    }
}
