import Foundation
import GRDB
import Testing

@testable import FolioCatalog

@Suite struct SearchTests: CatalogSuite {
    let catalog: Catalog
    let egyptFolderId: Int64

    init() throws {
        catalog = try Catalog(url: Self.temporaryCatalogURL())
        egyptFolderId = try catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "VOL-S", name: "Extern")
            let egypt = try Folder.findOrCreate(db, volumeId: volumeId, path: "Reisen/Ägypten 2019")
            // Decomposed, as an older file system hands it out: "o" followed by a combining diaeresis.
            let malmo = try Folder.findOrCreate(db, volumeId: volumeId, path: "Reisen/Malmo\u{0308}")
            let verde = try Folder.findOrCreate(db, volumeId: volumeId, path: "Reisen/Kap Verde")
            let sport = try Folder.findOrCreate(db, volumeId: volumeId, path: "Sport/Handball")

            try Self.add(db, "DSC00042.ARW", folder: egypt, make: "SONY", camera: "ILCE-7M2", lens: "FE 16-35mm F4 ZA OSS")
            try Self.add(db, "DSC00043.ARW", folder: malmo, make: "SONY", camera: "ILCE-7M2", lens: "FE 55mm F1.8 ZA")
            try Self.add(db, "IMG_0001.CR2", folder: verde, make: "Canon", camera: "Canon EOS-1D X Mark II", lens: "EF70-200mm f/2.8L IS II USM")
            try Self.add(db, "IMG_0002.CR2", folder: sport, make: "Canon", camera: "Canon EOS-1D X Mark II", lens: "EF70-200mm f/2.8L IS II USM")
            try Self.add(db, "Straße.jpg", folder: sport, make: nil, camera: nil, lens: nil)
            return egypt
        }
    }

    static func temporaryCatalogURL() -> URL {
        FileManager.default.temporaryDirectory
            .appending(path: "folio-tests-\(UUID().uuidString).folio", directoryHint: .isDirectory)
    }

    @discardableResult
    static func add(
        _ db: Database, _ name: String, folder: Int64, make: String?, camera: String?, lens: String?
    ) throws -> Int64 {
        var file = FileRecord(folderId: folder, name: name, size: 1, mtime: .now, partialHash: name)
        try file.insert(db)
        var asset = Asset(
            uuid: UUID().uuidString.lowercased(),
            fileId: try #require(file.id),
            captureTime: try PhotoFilterTests.day(2019, 3, 1),
            width: nil,
            height: nil
        )
        try asset.insert(db)
        let assetId = try #require(asset.id)
        try ExifRecord(assetId: assetId, cameraMake: make, cameraModel: camera, lens: lens).insert(db)
        return assetId
    }

    private func found(_ text: String, in scope: PhotoFilter = PhotoFilter()) throws -> [String] {
        var filter = scope
        filter.text = text
        return try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db, filter: filter) }
            .map(\.fileName).sorted()
    }

    /// The index must hold exactly what the catalog says, for every asset.
    private func expectIndexIsCurrent(sourceLocation: SourceLocation = #_sourceLocation) throws {
        let (stale, extra) = try catalog.dbPool.read { db in
            (
                try Int.fetchOne(
                    db,
                    sql: """
                        SELECT COUNT(*) FROM assetSearchSource
                        LEFT JOIN assetSearch ON assetSearch.rowid = assetSearchSource.assetId
                        WHERE assetSearch.text IS NOT assetSearchSource.text
                        """) ?? -1,
                try Int.fetchOne(
                    db, sql: "SELECT COUNT(*) FROM assetSearch WHERE rowid NOT IN (SELECT id FROM asset)") ?? -1
            )
        }
        #expect(stale == 0, sourceLocation: sourceLocation)
        #expect(extra == 0, sourceLocation: sourceLocation)
    }

    // MARK: Reading the search text

    @Test func queryIsTakenApartIntoTermsPhrasesAndExclusions() {
        let query = SearchQuery("  Island \"Kap  Verde\" -sport -\"EOS 5D\" ")
        #expect(query.required == ["island", "kap verde"])
        #expect(query.excluded == ["sport", "eos 5d"])

        #expect(SearchQuery("").isEmpty)
        #expect(SearchQuery("   ").isEmpty)
        // Half typed: a lone minus, an empty phrase, a phrase without its closing quote.
        #expect(SearchQuery("-").isEmpty)
        #expect(SearchQuery("island -").required == ["island"])
        #expect(SearchQuery("\"\"").isEmpty)
        #expect(SearchQuery("\"kap ve").required == ["kap ve"])
        // Curly quotes, as pasted text has them, work like straight ones.
        #expect(SearchQuery("\u{201E}Kap Verde\u{201C} -\u{201C}EOS 5D\u{201D}") == SearchQuery("\"kap verde\" -\"eos 5d\""))
        #expect(SearchQuery("kap\"verde").required == ["kapverde"])
        // A minus inside a word is part of the word.
        #expect(SearchQuery("16-35 EF70-200mm").required == ["16-35", "ef70-200mm"])
        #expect(SearchQuery("16-35").excluded.isEmpty)
    }

    @Test func foldingIgnoresCaseAccentsAndHowTextIsComposed() {
        #expect(SearchText.fold("Ägypten") == "agypten")
        #expect(SearchText.fold("A\u{0308}GYPTEN") == "agypten")
        #expect(SearchText.fold("Straße") == "strasse")
        #expect(SearchText.fold("Café São Paulo") == "cafe sao paulo")
        #expect(SearchText.fold("ＤＳＣ") == "dsc")
    }

    // MARK: Finding

    @Test func findsTextInEveryField() throws {
        #expect(try found("dsc00042") == ["DSC00042.ARW"])
        #expect(try found("handball") == ["IMG_0002.CR2", "Straße.jpg"])
        #expect(try found("sony") == ["DSC00042.ARW", "DSC00043.ARW"])
        #expect(try found("mark ii") == ["IMG_0001.CR2", "IMG_0002.CR2"])
        #expect(try found("55mm") == ["DSC00043.ARW"])

        try catalog.dbPool.write { db in
            try Keyword.assign(db, names: ["Pyramide"], to: [try id("DSC00042.ARW")])
        }
        #expect(try found("pyramide") == ["DSC00042.ARW"])
        // Every term must occur, each in whatever field.
        #expect(try found("sony pyramide reisen") == ["DSC00042.ARW"])
        #expect(try found("sony handball").isEmpty)
    }

    @Test func findsTextInsideWords() throws {
        #expect(try found("0042") == ["DSC00042.ARW"])
        #expect(try found("gypt") == ["DSC00042.ARW"])
        #expect(try found("70-200") == ["IMG_0001.CR2", "IMG_0002.CR2"])
        #expect(try found(".cr2") == ["IMG_0001.CR2", "IMG_0002.CR2"])
    }

    @Test func ignoresCaseAccentsAndComposition() throws {
        #expect(try found("ägypten") == ["DSC00042.ARW"])
        #expect(try found("ÄGYPTEN") == ["DSC00042.ARW"])
        #expect(try found("agypten") == ["DSC00042.ARW"])
        // The folder is stored decomposed and found however the term is typed.
        #expect(try found("malmö") == ["DSC00043.ARW"])
        #expect(try found("malmo") == ["DSC00043.ARW"])
        #expect(try found("strasse") == ["Straße.jpg"])
        #expect(try found("STRAßE") == ["Straße.jpg"])
    }

    @Test func phrasesKeepWordsTogether() throws {
        #expect(try found("verde kap") == ["IMG_0001.CR2"])
        #expect(try found("\"kap verde\"") == ["IMG_0001.CR2"])
        #expect(try found("\"verde kap\"").isEmpty)
        #expect(try found("\"ägypten 2019\"") == ["DSC00042.ARW"])
        // A phrase never reaches from one field into the next: the file name ends with
        // "arw" and the folder path starts with "reisen".
        #expect(try found("\"arw reisen\"").isEmpty)
    }

    @Test func minusExcludes() throws {
        #expect(try found("reisen -sony") == ["IMG_0001.CR2"])
        #expect(try found("-reisen") == ["IMG_0002.CR2", "Straße.jpg"])
        #expect(try found("-reisen -canon") == ["Straße.jpg"])
        #expect(try found("canon -\"kap verde\"") == ["IMG_0002.CR2"])
        // Also for terms too short for the index.
        #expect(try found("reisen -f4") == ["DSC00043.ARW", "IMG_0001.CR2"])
    }

    @Test func shortTermsAreFoundToo() throws {
        #expect(try found("f4") == ["DSC00042.ARW"])
        #expect(try found("ii") == ["IMG_0001.CR2", "IMG_0002.CR2"])
        // "ß" counts as "ss", which the lens "… ZA OSS" has as well.
        #expect(try found("ß") == ["DSC00042.ARW", "Straße.jpg"])
        #expect(try found("1d x") == ["IMG_0001.CR2", "IMG_0002.CR2"])
        #expect(try found("zz").isEmpty)
    }

    @Test func signsOfTheQueryLanguageAreJustText() throws {
        try catalog.dbPool.write { db in
            try Self.add(db, "100%_a*b (1).jpg", folder: egyptFolderId, make: nil, camera: nil, lens: nil)
            try Self.add(db, "AND OR NOT.jpg", folder: egyptFolderId, make: nil, camera: nil, lens: nil)
        }
        #expect(try found("100%_a*b") == ["100%_a*b (1).jpg"])
        #expect(try found("(1)") == ["100%_a*b (1).jpg"])
        #expect(try found("a*b") == ["100%_a*b (1).jpg"])
        #expect(try found("%").count == 1)
        #expect(try found("AND") == ["AND OR NOT.jpg", "IMG_0002.CR2", "Straße.jpg"])
        #expect(try found("NOT") == ["AND OR NOT.jpg"])
        #expect(try found("NEAR(dsc)").isEmpty)
        #expect(try found("text:dsc").isEmpty)
        #expect(try found("dsc*").isEmpty)
    }

    @Test func searchStaysInsideTheScope() throws {
        let scope = PhotoFilter(folderId: egyptFolderId)
        #expect(try found("sony", in: scope) == ["DSC00042.ARW"])
        #expect(try found("-zz", in: scope) == ["DSC00042.ARW"])
        // A rule with text, as a smart collection stores it, narrowed by more text.
        let rule = PhotoFilter(within: [PhotoFilter(text: "reisen -canon")])
        #expect(try found("", in: rule) == ["DSC00042.ARW", "DSC00043.ARW"])
        #expect(try found("55mm", in: rule) == ["DSC00043.ARW"])
    }

    // MARK: Keeping the index current

    @Test func indexFollowsFilesFoldersAndCameras() throws {
        try expectIndexIsCurrent()
        let photo = try id("DSC00042.ARW")

        try catalog.dbPool.write { db in
            try db.execute(sql: "UPDATE file SET name = 'Sphinx.ARW' WHERE name = 'DSC00042.ARW'")
        }
        #expect(try found("dsc00042").isEmpty)
        #expect(try found("sphinx") == ["Sphinx.ARW"])

        try catalog.dbPool.write { db in
            try db.execute(sql: "UPDATE folder SET path = 'Archiv/Kairo' WHERE id = ?", arguments: [egyptFolderId])
        }
        #expect(try found("ägypten").isEmpty)
        #expect(try found("kairo") == ["Sphinx.ARW"])

        try catalog.dbPool.write { db in
            // The importer saves EXIF like this when it reads a changed file again.
            try ExifRecord(assetId: photo, cameraMake: "FUJIFILM", cameraModel: "X-T5", lens: nil).save(db)
        }
        #expect(try found("sony") == ["DSC00043.ARW"])
        #expect(try found("x-t5") == ["Sphinx.ARW"])
        #expect(try found("16-35").isEmpty)
        try expectIndexIsCurrent()
    }

    @Test func indexFollowsKeywords() throws {
        let photos = [try id("DSC00042.ARW"), try id("IMG_0001.CR2")]
        try catalog.dbPool.write { db in
            try Keyword.assign(db, names: ["Wüste", "Kamel"], to: photos)
        }
        #expect(try found("wüste") == ["DSC00042.ARW", "IMG_0001.CR2"])
        let desert = try #require(
            try catalog.dbPool.read { db in
                try Int64.fetchOne(db, sql: "SELECT id FROM keyword WHERE name = 'Wüste'")
            })
        let camel = try #require(
            try catalog.dbPool.read { db in
                try Int64.fetchOne(db, sql: "SELECT id FROM keyword WHERE name = 'Kamel'")
            })

        try catalog.dbPool.write { db in try Keyword.remove(db, keywordId: desert, from: [photos[1]]) }
        #expect(try found("wüste") == ["DSC00042.ARW"])

        try catalog.dbPool.write { db in _ = try Keyword.rename(db, id: desert, name: "Sahara") }
        #expect(try found("wüste").isEmpty)
        #expect(try found("sahara") == ["DSC00042.ARW"])

        // Renaming to a name that exists merges the two keywords.
        try catalog.dbPool.write { db in _ = try Keyword.rename(db, id: desert, name: "kamel") }
        #expect(try found("sahara").isEmpty)
        #expect(try found("kamel") == ["DSC00042.ARW", "IMG_0001.CR2"])
        try expectIndexIsCurrent()

        try catalog.dbPool.write { db in try Keyword.delete(db, id: camel) }
        #expect(try found("kamel").isEmpty)
        try expectIndexIsCurrent()
    }

    /// "Places" finds a photo that only carries "Athens", however the tree changes.
    @Test func keywordsAreFoundByTheOnesAboveThem() throws {
        let photo = try id("DSC00042.ARW")
        let other = try id("IMG_0001.CR2")
        try catalog.dbPool.write { db in
            try Keyword.assign(db, paths: [["Orte", "Griechenland", "Athen"], ["Tiere", "Katze"]], to: [photo])
            try Keyword.assign(db, paths: [["Tiere", "Hund"]], to: [other])
        }
        func keyword(_ name: String) throws -> Int64 {
            try #require(try catalog.dbPool.read { db in
                try Int64.fetchOne(db, sql: "SELECT id FROM keyword WHERE name = ?", arguments: [name])
            })
        }
        #expect(try found("orte") == ["DSC00042.ARW"])
        #expect(try found("griechenland katze") == ["DSC00042.ARW"])
        #expect(try found("tiere") == ["DSC00042.ARW", "IMG_0001.CR2"])
        #expect(try found("tiere -orte") == ["IMG_0001.CR2"])
        // Only upwards: a photo with "Tiere" itself is not one of a dog.
        let third = try id("IMG_0002.CR2")
        try catalog.dbPool.write { db in try Keyword.assign(db, keywordId: try keyword("Tiere"), to: [third]) }
        #expect(try found("hund") == ["IMG_0001.CR2"])
        try catalog.dbPool.write { db in try Keyword.remove(db, keywordId: try keyword("Tiere"), from: [third]) }
        try expectIndexIsCurrent()

        // Renamed at the top, two levels above the photo's own keyword.
        try catalog.dbPool.write { db in _ = try Keyword.rename(db, id: try keyword("Orte"), name: "Reiseziele") }
        #expect(try found("orte").isEmpty)
        #expect(try found("reiseziele") == ["DSC00042.ARW"])
        try expectIndexIsCurrent()

        // Moved somewhere else with what is below it, and to the top.
        try catalog.dbPool.write { db in
            let greece = try keyword("Griechenland")
            let holidays = try #require(try Keyword.findOrCreate(db, name: "Urlaub"))
            #expect(try Keyword.setParent(db, id: greece, parentId: holidays))
        }
        #expect(try found("reiseziele").isEmpty)
        #expect(try found("urlaub griechenland athen") == ["DSC00042.ARW"])
        try catalog.dbPool.write { db in _ = try Keyword.setParent(db, id: try keyword("Griechenland"), parentId: nil) }
        #expect(try found("urlaub").isEmpty)
        try expectIndexIsCurrent()

        // Two become one: what was below the one is below the other.
        try catalog.dbPool.write { db in _ = try Keyword.rename(db, id: try keyword("Tiere"), name: "Urlaub") }
        #expect(try found("tiere").isEmpty)
        #expect(try found("urlaub") == ["DSC00042.ARW", "IMG_0001.CR2"])
        try expectIndexIsCurrent()

        // Deleted in the middle, by Folio and by a tool that only knows the table.
        try catalog.dbPool.write { db in try Keyword.delete(db, id: try keyword("Griechenland")) }
        #expect(try found("griechenland").isEmpty)
        #expect(try found("athen") == ["DSC00042.ARW"])
        try catalog.dbPool.write { db in try db.execute(sql: "DELETE FROM keyword WHERE name = 'Urlaub'") }
        #expect(try found("urlaub").isEmpty)
        #expect(try found("hund") == ["IMG_0001.CR2"])
        try expectIndexIsCurrent()
    }

    @Test func deletedPhotosLeaveTheIndex() throws {
        try catalog.dbPool.write { db in
            try Keyword.assign(db, names: ["Sphinx"], to: [try id("DSC00042.ARW")])
            try db.execute(sql: "DELETE FROM folder WHERE id = ?", arguments: [egyptFolderId])
        }
        #expect(try found("dsc00042").isEmpty)
        #expect(try found("sphinx").isEmpty)
        #expect(try catalog.dbPool.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM assetSearch") } == 4)
        try expectIndexIsCurrent()

        try catalog.dbPool.write { db in try db.execute(sql: "DELETE FROM volume") }
        #expect(try catalog.dbPool.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM assetSearch") } == 0)
    }

    @Test func rebuildingGivesTheSameIndex() throws {
        try catalog.dbPool.write { db in
            try Keyword.assign(db, names: ["Wüste"], to: [try id("DSC00042.ARW")])
            // Knock the index out of step, as a tool without the triggers would.
            try db.execute(sql: "DELETE FROM assetSearch WHERE rowid = ?", arguments: [try id("DSC00042.ARW")])
        }
        #expect(try found("wüste").isEmpty)
        try catalog.dbPool.write { db in try SearchIndex.rebuild(db) }
        #expect(try found("wüste") == ["DSC00042.ARW"])
        try expectIndexIsCurrent()
    }

    @Test func existingCatalogsGetIndexed() throws {
        let url = Self.temporaryCatalogURL()
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        do {
            // A catalog as the keyword step left it, with photos in it.
            let old = try DatabaseQueue(path: url.appending(path: "catalog.sqlite").path)
            try Catalog.migrator.migrate(old, upTo: "v3-keywords")
            try old.write { db in
                let volumeId = try Volume.findOrCreate(db, uuid: "VOL-OLD", name: "Alt")
                let folder = try Folder.findOrCreate(db, volumeId: volumeId, path: "Reisen/Ägypten")
                let assetId = try Self.add(
                    db, "DSC00042.ARW", folder: folder, make: "SONY", camera: "ILCE-7M2", lens: nil)
                // As the schema of then had it: keywords had no parent yet.
                try db.execute(sql: "INSERT INTO keyword (name, foldedName) VALUES ('Pyramide', 'pyramide')")
                try db.execute(
                    sql: "INSERT INTO assetKeyword (assetId, keywordId) VALUES (?, ?)",
                    arguments: [assetId, db.lastInsertedRowID])
            }
        }

        let reopened = try Catalog(url: url)
        func found(_ text: String) throws -> [String] {
            try reopened.dbPool.read { db in try GridPhoto.fetchGrid(db, filter: PhotoFilter(text: text)) }
                .map(\.fileName)
        }
        #expect(try found("ägypten sony pyramide") == ["DSC00042.ARW"])
        #expect(try found("gibtsnicht").isEmpty)
    }

    /// A catalog from 0.12.0 finds photos by the keywords above theirs once it is opened.
    @Test func existingCatalogsLearnTheKeywordsAbove() throws {
        let url = Self.temporaryCatalogURL()
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        do {
            var configuration = Configuration()
            configuration.prepareDatabase { db in db.add(function: SearchIndex.foldFunction) }
            let old = try DatabaseQueue(
                path: url.appending(path: "catalog.sqlite").path, configuration: configuration)
            try Catalog.migrator.migrate(old, upTo: "v18-collection-groups")
            try old.write { db in
                let volumeId = try Volume.findOrCreate(db, uuid: "VOL-OLD", name: "Alt")
                let folder = try Folder.findOrCreate(db, volumeId: volumeId, path: "Fotos")
                let assetId = try Self.add(db, "DSC00042.ARW", folder: folder, make: nil, camera: nil, lens: nil)
                try Keyword.assign(db, paths: [["Orte", "Island"]], to: [assetId])
                #expect(try GridPhoto.fetchGrid(db, filter: PhotoFilter(text: "orte")).isEmpty)
            }
        }
        let reopened = try Catalog(url: url)
        let found = try reopened.dbPool.read { db in try GridPhoto.fetchGrid(db, filter: PhotoFilter(text: "orte")) }
        #expect(found.map(\.fileName) == ["DSC00042.ARW"])
    }
}
