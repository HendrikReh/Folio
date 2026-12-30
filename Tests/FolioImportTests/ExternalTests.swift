import Foundation
import GRDB
import Testing

@testable import FolioCatalog
@testable import FolioImport

/// Handing originals to an external developer and bringing its results back. No app is
/// started: the tests play the developer themselves and write the result files.
extension ImporterTests {
    private static let sendTime = Date(timeIntervalSince1970: 1_800_000_000)

    /// Records what the sender would have opened.
    private final class Launches: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [[String]] = []
        func add(_ files: [URL]) { lock.withLock { stored.append(files.map(\.lastPathComponent)) } }
        var all: [[String]] { lock.withLock { stored } }
    }

    private func developer(
        _ kind: ExternalDeveloper.OutputKind = .subfolder, path: String = "DxO",
        types: Set<ExternalDeveloper.ResultType> = Set(ExternalDeveloper.ResultType.allCases)
    ) async throws -> Int64 {
        try await catalog.dbPool.write { db in
            var developer = ExternalDeveloper(
                name: "Entwickler", appPath: "/Applications/Entwickler.app", outputKind: kind, outputPath: path,
                types: types)
            try developer.insert(db)
            return try #require(developer.id)
        }
    }

    private func photos(collapsed: Bool = false) async throws -> [GridPhoto] {
        try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db, collapsingStacks: collapsed) }
    }

    private func ids(_ names: String...) async throws -> [Int64] {
        let all = try await photos()
        return names.compactMap { name in all.first { $0.fileName == name }?.id }
    }

    /// Imports `photos` and hands the named originals to the developer at `sendTime`.
    private func send(_ names: [String], to developerId: Int64) async throws {
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let all = try await photos()
        let targets = names.compactMap { name in all.first { $0.fileName == name }?.id }
        let result = try await ExternalSender(catalog: catalog, launch: { _, _ in })
            .send(assetIds: targets, developerId: developerId, now: Self.sendTime)
        #expect(result.sent == names.count)
    }

    /// Writes a result as a developer would, changed `seconds` after the hand-over.
    private func writeResult(_ path: String, date: String, after seconds: TimeInterval = 60) throws {
        let url = photos.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try makeJPEG(named: path, date: date, width: 800)
        try FileManager.default.setAttributes(
            [.modificationDate: Self.sendTime.addingTimeInterval(seconds)], ofItemAtPath: url.path)
    }

    private func collector(after seconds: TimeInterval = 3_600) -> ExternalCollector {
        let now = Self.sendTime.addingTimeInterval(seconds)
        return ExternalCollector(catalog: catalog, now: { now })
    }

    @Test func resultNamesExtendTheOriginalsName() {
        #expect(ResultMatcher.fold("IMG_1234.CR2") == "img_1234")
        #expect(ResultMatcher.extends("img_1234", "img_1234"))
        #expect(ResultMatcher.extends("img_1234-dxo_deepprime", "img_1234"))
        #expect(ResultMatcher.extends("img_1234 1", "img_1234"))
        #expect(!ResultMatcher.extends("img_12345", "img_1234"))
        #expect(!ResultMatcher.extends("img_1234", "img_1234-dxo"))
        #expect(ResultMatcher.candidateNames(for: "img_1234-dxo") == ["img_1234-dxo", "img_1234", "img"])
    }

    @Test func captureTimesMayDifferByATimeZone() {
        let time = Date(timeIntervalSince1970: 1_471_168_800)
        #expect(ResultMatcher.timesAgree(time, time.addingTimeInterval(1.5)))
        #expect(ResultMatcher.timesAgree(time, time.addingTimeInterval(-7_200)))
        #expect(ResultMatcher.timesAgree(time, time.addingTimeInterval(5.5 * 3_600 + 1)))
        #expect(!ResultMatcher.timesAgree(time, time.addingTimeInterval(40)))
        #expect(!ResultMatcher.timesAgree(time, time.addingTimeInterval(366 * 86_400)))
    }

    @Test func theBestFittingOriginalWinsAndATieGivesNone() {
        let time = Date(timeIntervalSince1970: 1_471_168_800)
        func original(_ id: Int64, _ name: String, _ time: Date?) -> ResultMatcher.Original {
            ResultMatcher.Original(assetId: id, baseName: name, captureTime: time, directoryKey: "")
        }
        let year = 365.0 * 86_400
        // The same picture number from two years: the capture time decides.
        let both = [original(1, "img_1234", time), original(2, "img_1234", time.addingTimeInterval(year))]
        #expect(ResultMatcher.match(resultName: "img_1234-dxo", captureTime: time, among: both) == .original(1))
        // Without a time in the result both fit equally well.
        #expect(ResultMatcher.match(resultName: "img_1234-dxo", captureTime: nil, among: both) == .ambiguous)
        // The longer name is the better fit.
        let nested = [original(1, "img_1234", time), original(3, "img_1234-2", time)]
        #expect(ResultMatcher.match(resultName: "img_1234-2-dxo", captureTime: time, among: nested) == .original(3))
        #expect(ResultMatcher.match(resultName: "img_9999", captureTime: time, among: both) == .none)

        // The RAW comes before the camera's JPEG, and a near copy before a far one.
        func copy(_ id: Int64, _ folder: String, isRaw: Bool) -> ResultMatcher.Original {
            ResultMatcher.Original(
                assetId: id, baseName: "a", captureTime: time, directoryKey: ResultMatcher.directoryKey("V", folder),
                isRaw: isRaw)
        }
        let near = ResultMatcher.nearbyFolders("V", "Shoot/DxO")
        func matched(_ originals: [ResultMatcher.Original]) -> ResultMatcher.Match {
            ResultMatcher.match(resultName: "a-dxo", captureTime: time, among: originals, near: near)
        }
        let (raw, jpeg) = (copy(1, "Shoot", isRaw: true), copy(2, "Shoot", isRaw: false))
        #expect(matched([jpeg, raw]) == .original(1))
        #expect(matched([raw, copy(3, "Backup", isRaw: true)]) == .original(1))
        #expect(matched([copy(3, "Backup", isRaw: true), copy(4, "Card", isRaw: true)]) == .ambiguous)
    }

    @Test func originalsGoToTheDeveloperAndAreNoted() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        try makeJPEG(named: "c.jpg", date: "2016:08:14 12:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let developerId = try await developer()
        try FileManager.default.removeItem(at: photos.appending(path: "c.jpg"))

        let launches = Launches()
        let sender = ExternalSender(catalog: catalog, launch: { developer, files in
            #expect(developer.name == "Entwickler")
            launches.add(files)
        })
        let result = try await sender.send(
            assetIds: try await ids("a.jpg", "b.jpg", "c.jpg"), developerId: developerId, now: Self.sendTime)

        #expect(launches.all == [["a.jpg", "b.jpg"]])
        #expect(result.sent == 2)
        #expect(result.unreachable == ["c.jpg"])
        let handoffs = try await catalog.dbPool.read { db in try ExternalHandoff.fetchAll(db) }
        #expect(handoffs.map(\.fileName) == ["a.jpg", "b.jpg"])
        #expect(handoffs.allSatisfy { $0.sentAt == Self.sendTime && $0.collectedAt == nil })

        // A volume that is not connected: nothing is started and nothing noted.
        let offline = ExternalSender(catalog: catalog, launch: { _, files in launches.add(files) }, volumeRoot: { _ in nil })
        let plan = try await offline.plan(assetIds: try await ids("a.jpg"), developerId: developerId)
        #expect(plan.available == 0 && plan.items.count == 1)
        let none = try await offline.send(assetIds: try await ids("a.jpg"), developerId: developerId)
        #expect(none.sent == 0)
        #expect(none.unreachable == ["a.jpg"])
        #expect(launches.all.count == 1)
    }

    @Test func aResultComesBackStackedOnItsOriginal() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00", keywords: ["Island"])
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        let developerId = try await developer()
        try await send(["a.jpg", "b.jpg"], to: developerId)
        let original = try #require(try await ids("a.jpg").first)
        try await catalog.dbPool.write { db in try Asset.setRating(db, assetIds: [original], rating: 4) }

        // Nothing there yet: the subfolder does not even exist.
        let empty = try await collector().collect()
        #expect(empty.collected == 0)
        #expect(empty.waiting == 2)
        #expect(try await collector().watchFolders().map(\.lastPathComponent) == ["2016-08 Island"])

        try writeResult("DxO/a-DxO_DeepPRIME.jpg", date: "2016:08:14 10:00:00")
        try Data("kein Bild".utf8).write(to: photos.appending(path: "DxO/a-notes.txt"))
        #expect(try await collector().watchFolders().map(\.lastPathComponent) == ["DxO"])
        let result = try await collector().collect()
        #expect(result.collected == 1)
        #expect(result.waiting == 1)
        #expect(result.failures.isEmpty)

        let collapsed = try await photos(collapsed: true)
        #expect(collapsed.map(\.fileName) == ["a-DxO_DeepPRIME.jpg", "b.jpg"])
        #expect(collapsed.first?.stackCount == 2)
        #expect(collapsed.first?.rating == 4)
        let detail = try await catalog.dbPool.read { db in
            try PhotoDetail.fetch(db, assetId: try #require(collapsed.first?.id))
        }
        #expect(detail?.originalName == "a.jpg")
        #expect(detail?.folderPath.hasSuffix("2016-08 Island/DxO") == true)
        #expect(detail?.keywords == ["Island"])

        // A second look finds nothing new and does not stack anything twice.
        let again = try await collector().collect()
        #expect(again.collected == 0)
        #expect(try await photos().count == 3)

        // Handing out the result sends its original.
        let launches = Launches()
        _ = try await ExternalSender(catalog: catalog, launch: { _, files in launches.add(files) })
            .send(assetIds: [try #require(collapsed.first?.id)], developerId: developerId)
        #expect(launches.all == [["a.jpg"]])
    }

    @Test func onlyFinishedFilesWrittenAfterTheHandOverCount() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        let developerId = try await developer()
        try await send(["a.jpg", "b.jpg"], to: developerId)

        // Older than the hand-over: a result of some earlier run.
        try writeResult("DxO/a-alt.jpg", date: "2016:08:14 10:00:00", after: -600)
        // Changed two seconds ago: the developer may still be writing.
        try writeResult("DxO/b-DxO.jpg", date: "2016:08:14 11:00:00", after: 58)
        // The right name, but another picture.
        try writeResult("DxO/a-DxO.jpg", date: "2017:03:01 09:00:00", after: 10)

        let early = try await collector(after: 60).collect()
        #expect(early.collected == 0)
        #expect(early.young == 1)
        #expect(early.waiting == 2)

        let later = try await collector(after: 70).collect()
        #expect(later.collected == 1)
        #expect(later.young == 0)
        #expect(try await photos(collapsed: true).map(\.fileName) == ["a.jpg", "b-DxO.jpg"])
    }

    @Test func aDngAndAJpegOfOneRunBothComeBack() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        let developerId = try await developer(.besideOriginal, path: "")
        try await send(["a.jpg"], to: developerId)

        try writeResult("a-DxO.jpg", date: "2016:08:14 10:00:00", after: 30)
        #expect(try await collector(after: 60).collect().collected == 1)
        // The entry is served but lingers, so the second file finds its original.
        try writeResult("a-DxO.tif.jpg", date: "2016:08:14 10:00:00", after: 90)
        let second = try await collector(after: 120).collect()
        #expect(second.collected == 1)
        #expect(second.waiting == 0)

        let stack = try await photos(collapsed: true)
        #expect(stack.count == 1)
        #expect(stack.first?.stackCount == 3)
        // The original beside its results was never taken for one.
        #expect(try await photos().filter { $0.fileName == "a.jpg" }.count == 1)

        // Later the entry is gone and nothing is looked for any more.
        let late = try await collector(after: 3_600).collect()
        #expect(late.collected == 0)
        #expect(try await catalog.dbPool.read { db in try HandoffSummary.fetch(db) } == HandoffSummary())
    }

    @Test func aFixedFolderServesOriginalsFromAnywhere() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        let output = root.appending(path: "Entwickelt", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let developerId = try await developer(.fixedFolder, path: output.path, types: [.jpeg])
        try await send(["a.jpg"], to: developerId)

        try makeJPEG(named: "../../Entwickelt/a-DxO.jpg", date: "2016:08:14 10:00:00", width: 800)
        try FileManager.default.setAttributes(
            [.modificationDate: Self.sendTime.addingTimeInterval(60)],
            ofItemAtPath: output.appending(path: "a-DxO.jpg").path)

        let result = try await collector().collect()
        #expect(result.collected == 1)
        let folders = try await catalog.dbPool.read(FolderSummary.fetchSummaries)
        #expect(folders.map(\.displayName).sorted() == ["2016-08 Island", "Entwickelt"])
        #expect(try await photos(collapsed: true).map(\.fileName) == ["a-DxO.jpg"])
    }

    @Test func aFileThatFitsTwoOriginalsIsLeftAlone() async throws {
        // Two copies of one picture, as after copying a card twice.
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try FileManager.default.createDirectory(at: photos.appending(path: "Kopie"), withIntermediateDirectories: true)
        try makeJPEG(named: "Kopie/a.jpg", date: "2016:08:14 10:00:00")
        let output = root.appending(path: "Entwickelt", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let developerId = try await developer(.fixedFolder, path: output.path)

        _ = try await Importer(catalog: catalog).addFolder(photos)
        let both = try await photos().map(\.id)
        _ = try await ExternalSender(catalog: catalog, launch: { _, _ in })
            .send(assetIds: both, developerId: developerId, now: Self.sendTime)
        try makeJPEG(named: "../../Entwickelt/a-DxO.jpg", date: "2016:08:14 10:00:00", width: 800)
        try FileManager.default.setAttributes(
            [.modificationDate: Self.sendTime.addingTimeInterval(60)],
            ofItemAtPath: output.appending(path: "a-DxO.jpg").path)

        let result = try await collector().collect()
        #expect(result.collected == 0)
        #expect(result.ambiguous == ["a-DxO.jpg"])
        #expect(result.waiting == 2)
        #expect(try await photos().count == 2)
    }

    @Test func resultsOnAVolumeThatIsNotConnectedWait() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        let developerId = try await developer()
        try await send(["a.jpg"], to: developerId)
        try writeResult("DxO/a-DxO.jpg", date: "2016:08:14 10:00:00")

        let now = Self.sendTime.addingTimeInterval(3_600)
        let result = try await ExternalCollector(catalog: catalog, volumeRoot: { _ in nil }, now: { now }).collect()
        #expect(result.collected == 0)
        #expect(result.offline == 1)
        #expect(result.waiting == 1)

        // After a week without a result the entry is given up.
        let lateNow = Self.sendTime.addingTimeInterval(8 * 86_400)
        let late = try await ExternalCollector(catalog: catalog, volumeRoot: { _ in nil }, now: { lateNow }).collect()
        #expect(late.expired == 1)
        #expect(late.waiting == 0)
    }

    @Test func everyUnreadableResultCountsAlsoBeyondTheMessagesKept() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        let developerId = try await developer()
        try await send(["a.jpg"], to: developerId)
        let folder = photos.appending(path: "DxO")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for number in 1...60 {
            let url = folder.appending(path: "a-\(number).jpg")
            try Data("no picture".utf8).write(to: url)
            try FileManager.default.setAttributes(
                [.modificationDate: Self.sendTime.addingTimeInterval(60)], ofItemAtPath: url.path)
        }

        let result = try await collector().collect()

        #expect(result.failures.count == 50)
        #expect(result.summary.contains("60"), "\(result.summary)")
    }

    @Test func olderResultsFindTheirOriginalsWhenTheWholeFolderIsCompared() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        try writeResult("DxO/a-DxO.jpg", date: "2016:08:14 10:00:00", after: -86_400)
        try writeResult("DxO/a-DxO-1.jpg", date: "2016:08:14 10:00:00", after: -80_000)
        try writeResult("DxO/fremd-DxO.jpg", date: "2016:08:14 10:00:00", after: -86_400)
        // The subfolder was imported with the rest, so the results are plain photos so far.
        _ = try await Importer(catalog: catalog).addFolder(photos)
        _ = try await developer()
        #expect(try await photos(collapsed: true).count == 5)

        // Nothing was handed out, so the ordinary look finds nothing.
        #expect(try await collector().collect().collected == 0)

        let result = try await collector().collectAll()
        #expect(result.collected == 2)
        #expect(result.unmatched == 1)
        let collapsed = try await photos(collapsed: true)
        // The result taken last lies on top.
        #expect(collapsed.map(\.fileName).sorted() == ["a-DxO.jpg", "b.jpg", "fremd-DxO.jpg"])
        #expect(collapsed.first { $0.fileName == "a-DxO.jpg" }?.stackCount == 3)
        let other = try #require(try await ids("a-DxO-1.jpg").first)
        let detail = try await catalog.dbPool.read { db in try PhotoDetail.fetch(db, assetId: other) }
        // Both results belong to the original, not one result to the other.
        #expect(detail?.originalName == "a.jpg")

        let again = try await collector().collectAll()
        #expect(again.collected == 0)
        #expect(again.unmatched == 1)
    }

    @Test func anExcludedResultIsNotCollectedAgainButANewOneIs() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try await send(["a.jpg"], to: try await developer())
        try writeResult("DxO/a-DxO.jpg", date: "2016:08:14 10:00:00")
        #expect(try await collector().collect().collected == 1)
        let result = try await ids("a-DxO.jpg")
        try await catalog.dbPool.write { db in try Asset.setFlag(db, assetIds: result, flag: .rejected) }
        #expect(try await catalog.excludeRejected(assetIds: result) == 1)

        #expect(try await collector().collect().collected == 0)
        #expect(try await collector().collectAll().collected == 0)
        #expect(try await photos().map(\.fileName) == ["a.jpg"])

        // The developer runs once more and writes the file anew.
        try makeJPEG(named: "DxO/a-DxO.jpg", date: "2016:08:14 10:00:00", width: 900)
        try FileManager.default.setAttributes(
            [.modificationDate: Self.sendTime.addingTimeInterval(600)],
            ofItemAtPath: photos.appending(path: "DxO/a-DxO.jpg").path)
        #expect(try await collector().collectAll().collected == 1)
        #expect(try await photos().map(\.fileName).sorted() == ["a-DxO.jpg", "a.jpg"])
    }

    @Test func pureRawIsFoundWithItsOwnOutputFolder() async throws {
        let apps = root.appending(path: "Programme", directoryHint: .isDirectory)
        for name in ["DxO PureRAW 3.app", "DxO PureRAW 4.app", "DxO PhotoLab 8.app"] {
            try FileManager.default.createDirectory(at: apps.appending(path: name), withIntermediateDirectories: true)
        }
        let fixed = PureRAW.detect(applicationFolders: [apps]) { domain in
            #expect(domain == "com.dxo.DxO PureRAW 4")
            return [
                "useCustomDestinationFolder": 1, "customDestinationFolder": "/Volumes/Fotos/DxO RAW",
                "useOutputSubfolder": 0, "destinationSubfolderName": "DxO",
            ]
        }
        #expect(fixed?.name == "DxO PureRAW 4")
        #expect(fixed?.appPath.hasSuffix("Programme/DxO PureRAW 4.app") == true)
        #expect(fixed?.outputKind == .fixedFolder)
        #expect(fixed?.outputPath == "/Volumes/Fotos/DxO RAW")

        let subfolder = PureRAW.detect(applicationFolders: [apps]) { _ in
            ["useCustomDestinationFolder": 0, "useOutputSubfolder": 1, "destinationSubfolderName": "Entwickelt"]
        }
        #expect(subfolder?.outputKind == .subfolder)
        #expect(subfolder?.outputPath == "Entwickelt")
        let beside = PureRAW.detect(applicationFolders: [apps]) { _ in
            ["useCustomDestinationFolder": 0, "useOutputSubfolder": 0]
        }
        #expect(beside?.outputKind == .besideOriginal)
        // Never started: the subfolder DxO is assumed.
        let fresh = PureRAW.detect(applicationFolders: [apps]) { _ in nil }
        #expect(fresh?.outputKind == .subfolder)
        #expect(fresh?.outputPath == "DxO")
        #expect(PureRAW.detect(applicationFolders: [root.appending(path: "leer")]) { _ in nil } == nil)

        // The catalog takes it once. Removed by the user, it does not come back.
        let entered = try await PureRAW.registerIfNeeded(in: catalog) { fixed }
        #expect(entered?.id != nil)
        try await catalog.dbPool.write { db in _ = try ExternalDeveloper.deleteAll(db) }
        #expect(try await PureRAW.registerIfNeeded(in: catalog) { fixed } == nil)
        #expect(try await catalog.dbPool.read { db in try ExternalDeveloper.fetchCount(db) } == 0)
    }
}
