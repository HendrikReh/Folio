import Foundation
import FolioCore
import GRDB
import Testing

@testable import FolioCatalog

/// Measures what the app asks of the catalog with a library of the size Folio is built
/// for. Runs only with `FOLIO_SCALE` set to the number of photos (100000 for the
/// library Folio was planned for); `FOLIO_SCALE_CATALOG` keeps the catalog at that path
/// and uses it again on the next run. Prints the time of every step and fails only where
/// a step the app runs on every change takes longer than `FOLIO_SCALE_LIMIT` ms (default
/// 1000).
enum Scale {
    static let size = Int(ProcessInfo.processInfo.environment["FOLIO_SCALE"] ?? "") ?? 0
    static let limit = Double(ProcessInfo.processInfo.environment["FOLIO_SCALE_LIMIT"] ?? "") ?? 1000
}

@Suite(.enabled(if: Scale.size > 0, "FOLIO_SCALE is not set"), .serialized)
struct ScaleTests {
    static let size = Scale.size
    static let limit = Scale.limit

    let catalog: Catalog

    init() throws {
        let environment = ProcessInfo.processInfo.environment
        let url =
            environment["FOLIO_SCALE_CATALOG"].map { URL(filePath: $0, directoryHint: .isDirectory) }
            ?? FileManager.default.temporaryDirectory.appending(
                path: "folio-scale-\(Self.size).folio", directoryHint: .isDirectory)
        catalog = try Catalog(url: url)
        let count = try catalog.dbPool.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM asset") ?? 0 }
        if count != Self.size {
            precondition(count == 0, "\(url.path) holds \(count) photos, not \(Self.size)")
            let start = ContinuousClock.now
            var library = ScaleLibrary(size: Self.size)
            try library.fill(catalog)
            print("scale: made \(Self.size) photos in \(Self.format(ContinuousClock.now - start))")
        }
    }

    static func format(_ duration: Duration) -> String {
        let ms = Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15
        return ms < 10 ? String(format: "%.1f ms", ms) : String(format: "%.0f ms", ms)
    }

    /// The median of three runs, in milliseconds. `everyChange` marks what the app runs
    /// again after every write to the tables it reads.
    @discardableResult
    func measure<T>(_ name: String, everyChange: Bool = false, runs: Int = 3, _ work: (Database) throws -> T) throws
        -> T
    {
        var times: [Duration] = []
        var result: T?
        for _ in 0..<runs {
            let start = ContinuousClock.now
            result = try catalog.dbPool.read(work)
            times.append(ContinuousClock.now - start)
        }
        let median = times.sorted()[times.count / 2]
        let ms = Double(median.components.seconds) * 1000 + Double(median.components.attoseconds) / 1e15
        print("scale: \(name): \(Self.format(median))\(everyChange ? " (every change)" : "")")
        if everyChange {
            #expect(ms <= Self.limit, "\(name) took \(Self.format(median))")
        }
        return result!
    }

    func write<T>(_ name: String, _ work: (Database) throws -> T) throws -> T {
        let start = ContinuousClock.now
        let result = try catalog.dbPool.write(work)
        print("scale: \(name): \(Self.format(ContinuousClock.now - start))")
        return result
    }

    @Test func whatTheGridAndTheSidebarRead() throws {
        let all = try measure("grid, everything, stacks collapsed", everyChange: true) { db in
            try GridPhoto.fetchGrid(db, filter: PhotoFilter(), collapsingStacks: true)
        }
        #expect(all.count > Self.size * 9 / 10)
        try measure("grid, everything, stacks open", everyChange: true) { db in
            try GridPhoto.fetchGrid(db, filter: PhotoFilter(), collapsingStacks: false)
        }
        try measure("timeline", everyChange: true) { db in try TimelineBucket.fetchTimeline(db, filter: PhotoFilter()) }
        try measure("filter menus", everyChange: true) { db in try FilterFacets.fetch(db, scope: PhotoFilter()) }
        try measure("folders", everyChange: true) { db in try FolderSummary.fetchSummaries(db) }
        try measure("collections", everyChange: true) { db in try CollectionSummary.fetchSummaries(db) }
        try measure("collections and their groups", everyChange: true) { db in try CollectionList.fetch(db) }
        try measure("keywords", everyChange: true) { db in try KeywordSummary.fetchSummaries(db) }
        try measure("clean-up counts", everyChange: true) { db in try CleanupSummary.fetch(db) }
        try measure("people", everyChange: true) { db in try PersonSummary.fetchAll(db) }
        try measure("hand-overs", everyChange: true) { db in try HandoffSummary.fetch(db) }
        try measure("sidecars to write", everyChange: true) { db in try SidecarQueue.pendingCount(db) }
        let selection = all.prefix(1000).map(\.id)
        try measure("keywords of 1000 selected", everyChange: true) { db in
            try KeywordSummary.fetch(db, assetIds: Array(selection))
        }
        try measure("statistics") { db in try CatalogStats.fetch(db) }
    }

    @Test func filters() throws {
        let ids = try catalog.dbPool.read { db in
            (
                keyword: try Int64.fetchOne(db, sql: "SELECT id FROM keyword WHERE parentId IS NULL ORDER BY id")!,
                folder: try Int64.fetchOne(db, sql: "SELECT id FROM folder ORDER BY id LIMIT 1 OFFSET (SELECT COUNT(*) / 3 FROM folder)")!,
                collection: try Int64.fetchOne(db, sql: "SELECT id FROM collection WHERE kind = 'manual'")!,
                smart: try Int64.fetchOne(db, sql: "SELECT id FROM collection WHERE kind = 'smart'")!,
                person: try Int64.fetchOne(db, sql: "SELECT id FROM person ORDER BY id")!
            )
        }
        let smartRule = try catalog.dbPool.read { db in
            try String.fetchOne(db, sql: "SELECT ruleJSON FROM collection WHERE id = ?", arguments: [ids.smart])!
        }
        let rule = try JSONDecoder().decode(PhotoFilter.self, from: Data(smartRule.utf8))
        // What the rule editor joins: these cannot all be answered from one index.
        let parts = [
            PhotoFilter(keywordId: ids.keyword), PhotoFilter(personId: ids.person), PhotoFilter(text: "island"),
            PhotoFilter(cameraModel: "ILCE-7M2"), PhotoFilter(minimumRating: 3, maximumRating: 3),
        ]
        let cases: [(String, PhotoFilter)] = [
            ("folder", PhotoFilter(folderId: ids.folder)),
            ("manual collection", PhotoFilter(collectionId: ids.collection)),
            ("smart collection", PhotoFilter(within: [rule])),
            ("group of 25 collections", try catalog.dbPool.read(CollectionList.fetch).groups.first { $0.parentId == nil }!.scope),
            ("keyword with its subtree", PhotoFilter(within: [PhotoFilter(keywordId: ids.keyword)])),
            ("person", PhotoFilter(within: [PhotoFilter(personId: ids.person)])),
            ("camera", PhotoFilter(cameraModel: "ILCE-7M2")),
            ("three stars", PhotoFilter(minimumRating: 3)),
            ("picked", PhotoFilter(flag: .picked)),
            ("rejected (clean-up)", PhotoFilter(within: [PhotoFilter(flag: .rejected)])),
            ("duplicates (clean-up)", PhotoFilter(within: [PhotoFilter(duplicatesOnly: true)])),
            ("damaged (clean-up)", PhotoFilter(within: [PhotoFilter(damagedOnly: true)])),
            ("with faces", PhotoFilter(hasFaces: true)),
            ("search, long term", PhotoFilter(text: "island")),
            ("search, two terms", PhotoFilter(text: "canon 70-200")),
            ("search, short term", PhotoFilter(text: "ab")),
            ("search, file name", PhotoFilter(text: "_88O4711")),
            ("rule, any of five", PhotoFilter(within: [PhotoFilter(within: parts, match: .any)])),
            ("rule, none of five", PhotoFilter(within: [PhotoFilter(within: parts, match: .noneOf)])),
            ("map area", PhotoFilter(area: GeoArea(minLatitude: 63, maxLatitude: 67, minLongitude: -25, maxLongitude: -13))),
        ]
        for (name, filter) in cases {
            let found = try measure("grid, \(name)", everyChange: true) { db in
                try GridPhoto.fetchGrid(db, filter: filter, collapsingStacks: true)
            }
            try measure("timeline, \(name)", everyChange: true) { db in
                try TimelineBucket.fetchTimeline(db, filter: filter.withoutCaptureRange)
            }
            try measure("filter menus, \(name)", everyChange: true) { db in try FilterFacets.fetch(db, scope: filter.scope) }
            print("scale:   \(name): \(found.count) photos")
        }
    }

    @Test func mapSimilarAndPeople() throws {
        let points = try measure("map points") { db in try GeoPoint.fetch(db, filter: PhotoFilter()) }
        let start = ContinuousClock.now
        let clusters = GeoCluster.make(points, cellSize: 1)
        print("scale: map clusters of \(points.count) points: \(Self.format(ContinuousClock.now - start)), \(clusters.count)")
        let assetId = try catalog.dbPool.read { db in try Int64.fetchOne(db, sql: "SELECT assetId FROM analysis LIMIT 1 OFFSET 500")! }
        let similar = try measure("similar photos") { db in try PhotoAnalysis.similar(db, to: assetId) }
        print("scale:   similar: \(similar.count)")
        let person = try catalog.dbPool.read { db in try Int64.fetchOne(db, sql: "SELECT id FROM person ORDER BY id")! }
        try measure("suggestions for a person") { db in try People.suggestions(db, for: person) }
        let face = try catalog.dbPool.read { db in
            try Int64.fetchOne(db, sql: "SELECT id FROM face WHERE personId IS NULL LIMIT 1 OFFSET 777")!
        }
        try measure("guess for one face (loupe)") { db in try People.guess(db, faceId: face) }
    }

    @Test func changes() throws {
        let ids = try catalog.dbPool.read { db in
            try Int64.fetchAll(
                db, sql: "SELECT id FROM asset ORDER BY id LIMIT ? OFFSET ?", arguments: [min(5000, Self.size / 4), Self.size / 5])
        }
        try write("rating, one photo") { db in try Asset.setRating(db, assetIds: [ids[0]], rating: 4) }
        try write("rating, 5000 photos") { db in try Asset.setRating(db, assetIds: ids, rating: 2) }
        try write("flag, 5000 photos") { db in try Asset.setFlag(db, assetIds: ids, flag: .picked) }
        let keyword = try catalog.dbPool.read { db in try Int64.fetchOne(db, sql: "SELECT id FROM keyword ORDER BY id DESC")! }
        try write("keyword onto 5000 photos") { db in try Keyword.assign(db, keywordId: keyword, to: ids) }
        try write("keyword renamed") { db in _ = try Keyword.rename(db, id: keyword, name: "Umbenannt \(UUID().uuidString.prefix(4))") }
        // The search finds every photo below by it.
        let topic = try catalog.dbPool.read { db in
            try Int64.fetchOne(db, sql: "SELECT id FROM keyword WHERE name = ?", arguments: [ScaleLibrary.topics[0]])!
        }
        try write("keyword at the top of a tree renamed") { db in _ = try Keyword.rename(db, id: topic, name: "Umbenannt") }
        try catalog.dbPool.write { db in _ = try Keyword.rename(db, id: topic, name: ScaleLibrary.topics[0]) }
        try write("search index built again, as in a migration") { db in try SearchIndex.rebuild(db) }
        let collection = try catalog.dbPool.read { db in try Int64.fetchOne(db, sql: "SELECT id FROM collection WHERE kind = 'manual'")! }
        try write("5000 photos into a collection") { db in try PhotoCollection.add(db, assetIds: ids, to: collection) }
        try write("stack of 3") { db in _ = try PhotoStack.group(db, assetIds: Array(ids[10..<13])) }
        try write("5000 photos rejected and excluded") { db in
            try db.inSavepoint {
                try Asset.setFlag(db, assetIds: ids, flag: .rejected)
                #expect(try Asset.excludeRejected(db, assetIds: ids).count == ids.count)
                return .rollback
            }
        }
        var settings = DevelopSettings()
        settings.tone.exposure = 0.3
        try write("settings pasted onto 500 photos") { db in _ = try Edit.paste(db, assetIds: Array(ids.prefix(500)), settings: settings) }
        // Leave the catalog as it was for the next run.
        try catalog.dbPool.write { db in
            try Asset.setRating(db, assetIds: ids, rating: 0)
            try Asset.setFlag(db, assetIds: ids, flag: .unflagged)
            try Keyword.remove(db, keywordId: keyword, from: ids)
            try PhotoCollection.remove(db, assetIds: ids, from: collection)
            try PhotoStack.ungroup(db, assetIds: Array(ids[10..<13]))
            _ = try Edit.reset(db, assetIds: Array(ids.prefix(500)))
        }
    }

    @Test func backupAndCheck() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "folio-scale-backups-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let start = ContinuousClock.now
        let backup = try CatalogBackup.write(catalog.dbPool, to: folder)
        let size = (try? backup.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        print("scale: backup: \(Self.format(ContinuousClock.now - start)), \(size / 1_000_000) MB")
        let check = ContinuousClock.now
        let problems = try CatalogBackup.problems(of: catalog)
        print("scale: check catalog: \(Self.format(ContinuousClock.now - check))")
        #expect(problems.isEmpty)
        let reopen = ContinuousClock.now
        _ = try Catalog(url: catalog.url)
        print("scale: open catalog: \(Self.format(ContinuousClock.now - reopen))")
    }
}

/// A made-up library: ten years, shooting days of a few dozen to a few hundred photos,
/// three cameras, a keyword tree, collections, stacks, edits, places, analysis and faces.
/// The same size always gives the same library.
struct ScaleLibrary {
    let size: Int
    var random = SplitMix(seed: 1)

    init(size: Int) {
        self.size = size
    }

    static let cameras: [(make: String, model: String, lenses: [String])] = [
        (
            "Canon", "Canon EOS-1D X Mark II",
            ["EF70-200mm f/2.8L IS II USM", "EF24-70mm f/2.8L II USM", "EF16-35mm f/4L IS USM", "EF100mm f/2.8L Macro IS USM"]
        ),
        ("SONY", "ILCE-7M2", ["FE 16-35mm F4 ZA OSS", "FE 55mm F1.8 ZA"]),
        ("Canon", "Canon EOS 5D Mark III", ["EF50mm f/1.4 USM", "EF24-105mm f/4L IS USM"]),
    ]
    static let places: [(latitude: Double, longitude: Double)] = [
        (64.1, -21.9), (65.7, -18.1), (52.5, 13.4), (48.1, 11.6), (43.7, 7.3), (40.4, -3.7), (35.7, 139.7),
    ]
    static let topics = ["Familie", "Reisen", "Sport", "Natur", "Tiere", "Architektur", "Feste", "Garten", "Freunde", "Arbeit"]

    mutating func fill(_ catalog: Catalog) throws {
        let calendar = Calendar(identifier: .gregorian)
        let first = calendar.date(from: DateComponents(year: 2014, month: 1, day: 1, hour: 9))!
        let keywordIds = try catalog.dbPool.write { db in try makeKeywords(db) }
        let volumeId = try catalog.dbPool.write { db in try Volume.findOrCreate(db, uuid: "SCALE-VOLUME", name: "Fotos") }

        var made = 0
        var day = 0
        var number = 0
        while made < size {
            // A shooting day every two or three days, with a few dozen to a few hundred photos.
            day += 1 + random.next(3)
            let count = min(size - made, 10 + random.next(random.next(10) == 0 ? 400 : 80))
            let date = calendar.date(byAdding: .day, value: day % 3650, to: first)!
            let components = calendar.dateComponents([.year, .month, .day], from: date)
            let path = String(format: "%04d/%04d-%02d-%02d", components.year!, components.year!, components.month!, components.day!)
                + (day >= 3650 ? "-b" : "")
            let camera = Self.cameras[random.next(10) < 8 ? 0 : (random.next(3) == 0 ? 2 : 1)]
            let place = random.next(10) < 3 ? Self.places[random.next(Self.places.count)] : nil
            let topic = keywordIds[random.next(keywordIds.count)]
            try catalog.dbPool.write { db in
                let folderId = try Folder.findOrCreate(db, volumeId: volumeId, path: path)
                for index in 0..<count {
                    number += 1
                    let name = String(format: "_88O%04d.CR2", number % 10000)
                    let time = date.addingTimeInterval(Double(index) * 7 + Double(random.next(5)))
                    // One photo in a hundred is a copy of the one before.
                    let hash = random.next(100) == 0 ? String(format: "%032x", made + index - 1) : String(format: "%032x", made + index)
                    var file = FileRecord(
                        folderId: folderId, name: name, size: Int64(20_000_000 + random.next(10_000_000)), mtime: time,
                        partialHash: hash)
                    try file.insert(db)
                    let roll = random.next(100)
                    var asset = Asset(
                        uuid: UUID().uuidString.lowercased(), fileId: file.id!, captureTime: time,
                        width: 5472, height: 3648, orientation: random.next(4) == 0 ? 8 : 1,
                        rating: roll < 70 ? 0 : roll < 80 ? 1 : roll < 88 ? 2 : roll < 94 ? 3 : roll < 98 ? 4 : 5,
                        flag: roll % 20 == 0 ? 1 : roll % 33 == 0 ? -1 : 0)
                    try asset.insert(db)
                    let assetId = asset.id!
                    let jitter = Double(random.next(1000)) / 10000
                    try ExifRecord(
                        assetId: assetId, cameraMake: camera.make, cameraModel: camera.model,
                        lens: camera.lenses[random.next(camera.lenses.count)], iso: 100 << random.next(6),
                        exposureTime: 1 / Double(60 << random.next(5)), fNumber: 2.8, focalLength: 70,
                        gpsLatitude: place.map { $0.latitude + jitter }, gpsLongitude: place.map { $0.longitude + jitter }
                    ).insert(db)
                    // About one keyword and a half per photo, most from the day's topic.
                    for _ in 0..<random.next(4) {
                        let keyword = random.next(3) == 0 ? keywordIds[random.next(keywordIds.count)] : topic
                        try db.execute(
                            sql: "INSERT OR IGNORE INTO assetKeyword (assetId, keywordId) VALUES (?, ?)",
                            arguments: [assetId, keyword])
                    }
                    try analyse(db, assetId: assetId)
                }
            }
            made += count
        }
        try catalog.dbPool.write { db in try arrange(db) }
    }

    /// Ten topics with ten places or kinds below each and a few below those.
    mutating func makeKeywords(_ db: Database) throws -> [Int64] {
        var ids: [Int64] = []
        for topic in Self.topics {
            for child in 1...10 {
                ids.append(try Keyword.findOrCreate(db, path: [topic, "\(topic) \(child)"])!)
                if child <= 3 {
                    for grandchild in 1...3 {
                        ids.append(try Keyword.findOrCreate(db, path: [topic, "\(topic) \(child)", "\(topic) \(child).\(grandchild)"])!)
                    }
                }
            }
        }
        _ = try Keyword.findOrCreate(db, name: "Island")
        return ids
    }

    /// A feature print for every photo, from one of a few hundred subjects, and faces on
    /// two photos in five.
    mutating func analyse(_ db: Database, assetId: Int64) throws {
        let subject = random.next(300)
        try db.execute(
            sql: "INSERT INTO analysis (assetId, featurePrint, faceCount, facesKept) VALUES (?, ?, ?, 1)",
            arguments: [assetId, print(subject: subject), 0])
        guard random.next(5) < 2 else { return }
        let faces = 1 + random.next(2)
        for face in 0..<faces {
            try db.execute(
                sql: "INSERT INTO face (assetId, x, y, w, h, featurePrint) VALUES (?, ?, ?, 0.1, 0.15, ?)",
                arguments: [assetId, 0.2 + Double(face) * 0.3, 0.3, print(subject: 1000 + random.next(40))])
        }
        try db.execute(sql: "UPDATE analysis SET faceCount = ? WHERE assetId = ?", arguments: [faces, assetId])
    }

    /// 768 values like Vision's, near the subject's own.
    mutating func print(subject: Int) -> Data {
        var base = SplitMix(seed: UInt64(subject) + 7)
        return PhotoAnalysis.pack((0..<768).map { _ in Float(base.next(200)) - 100 + Float(random.next(60)) - 30 })
    }

    /// Collections, stacks, edits and names, once all photos are in.
    mutating func arrange(_ db: Database) throws {
        let count = try Int.fetchOne(db, sql: "SELECT MAX(id) FROM asset")!
        func someIds(_ n: Int) -> [Int64] { (0..<n).map { _ in Int64(1 + random.next(count)) } }
        // One group with everything in it: five groups of five collections.
        let all = try CollectionGroup.create(db, name: "Alles")
        let groups = try (1...5).map { try CollectionGroup.create(db, name: "Gruppe \($0)", parentId: all) }
        for index in 1...20 {
            let id = try PhotoCollection.create(db, name: "Sammlung \(index)", groupId: groups[(index - 1) / 5])
            try PhotoCollection.add(db, assetIds: someIds(500), to: id)
        }
        for index in 1...5 {
            _ = try PhotoCollection.create(db, name: "Smart \(index)", rule: PhotoFilter(cameraModel: "ILCE-7M2", minimumRating: index), groupId: groups[4])
        }
        // Three photos in a hundred in stacks of two.
        for first in stride(from: 1, to: count, by: 67) {
            _ = try PhotoStack.group(db, assetIds: [Int64(first), Int64(first + 1)])
        }
        // One photo in ten developed.
        var settings = DevelopSettings()
        settings.tone.exposure = 0.5
        let now = Date.now
        for id in stride(from: 3, through: count, by: 10) {
            try Edit.save(db, assetId: Int64(id), settings: settings, now: now)
            try Edit.markRendered(db, assetId: Int64(id), updatedAt: now)
        }
        // Twenty people with fifty named faces each.
        let faceCount = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM face")!
        for person in 1...20 {
            let faces = try Int64.fetchAll(
                db, sql: "SELECT id FROM face ORDER BY id LIMIT 50 OFFSET ?", arguments: [person * faceCount / 21])
            _ = try People.name(db, faceId: faces[0], as: "Person \(person)")
            let personId = try Int64.fetchOne(db, sql: "SELECT personId FROM face WHERE id = ?", arguments: [faces[0]])!
            try People.name(db, faceIds: Array(faces.dropFirst()), personId: personId)
        }
        try db.execute(sql: "DELETE FROM sidecarPending")
    }
}

/// A small random generator that gives the same numbers for the same seed.
struct SplitMix {
    var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next(_ bound: Int) -> Int {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return Int(z % UInt64(max(bound, 1)))
    }
}
