import Foundation
import GRDB
import Testing

@testable import FolioCatalog

@Suite struct PhotoFilterTests {
    let catalog: Catalog
    let islandFolderId: Int64
    let sportFolderId: Int64

    /// Noon on the given day in the time zone the timeline uses, so month boundaries
    /// never depend on where the tests run.
    static func day(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try #require(
            TimelineBucket.calendar.date(
                from: DateComponents(year: year, month: month, day: day, hour: 12)
            )
        )
    }

    init() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "folio-tests-\(UUID().uuidString).folio", directoryHint: .isDirectory)
        catalog = try Catalog(url: url)

        let canon = "Canon EOS-1D X Mark II"
        let sony = "ILCE-7M2"
        let tele = "EF70-200mm f/2.8L IS II USM"
        let wide = "FE 16-35mm F4 ZA OSS"

        (islandFolderId, sportFolderId) = try catalog.dbPool.write { db in
            let volumeId = try Volume.findOrCreate(db, uuid: "VOL-F", name: "Extern")
            let island = try Folder.findOrCreate(db, volumeId: volumeId, path: "Reisen/Island")
            let sport = try Folder.findOrCreate(db, volumeId: volumeId, path: "Sport")

            func add(
                _ name: String, folder: Int64, captured: Date?, camera: String?, lens: String?
            ) throws {
                var file = FileRecord(
                    folderId: folder, name: name, size: 1, mtime: .now, partialHash: name
                )
                try file.insert(db)
                var asset = Asset(
                    uuid: UUID().uuidString.lowercased(),
                    fileId: try #require(file.id),
                    captureTime: captured,
                    width: nil,
                    height: nil
                )
                try asset.insert(db)
                let make: String? = camera == nil ? nil : (camera == sony ? "SONY" : "Canon")
                try ExifRecord(
                    assetId: try #require(asset.id), cameraMake: make, cameraModel: camera, lens: lens
                ).insert(db)
            }

            try add("DSC0001.ARW", folder: island, captured: Self.day(2016, 8, 3), camera: sony, lens: wide)
            try add("DSC0002.ARW", folder: island, captured: Self.day(2016, 8, 20), camera: sony, lens: wide)
            try add("IMG_0003.CR2", folder: island, captured: Self.day(2016, 9, 1), camera: canon, lens: tele)
            try add("IMG_0004.CR2", folder: sport, captured: Self.day(2017, 1, 15), camera: canon, lens: tele)
            try add("100%_test.CR2", folder: sport, captured: Self.day(2017, 1, 16), camera: canon, lens: nil)
            try add("scan.jpg", folder: sport, captured: nil, camera: nil, lens: nil)
            return (island, sport)
        }
    }

    private func names(_ filter: PhotoFilter) throws -> [String] {
        try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db, filter: filter) }.map(\.fileName)
    }

    private func timeline(_ filter: PhotoFilter) throws -> [String] {
        try catalog.dbPool.read { db in try TimelineBucket.fetchTimeline(db, filter: filter) }
            .map { "\($0.year)-\($0.month): \($0.count)" }
    }

    @Test func emptyFilterMatchesEverything() throws {
        #expect(try names(PhotoFilter()).count == 6)
        #expect(!PhotoFilter().narrowsWithinScope)
        #expect(!PhotoFilter(folderId: islandFolderId, text: "  ").narrowsWithinScope)
    }

    @Test func filtersByCameraAndLens() throws {
        #expect(try names(PhotoFilter(cameraModel: "ILCE-7M2")) == ["DSC0001.ARW", "DSC0002.ARW"])
        #expect(
            try names(PhotoFilter(lens: "EF70-200mm f/2.8L IS II USM"))
                == ["IMG_0003.CR2", "IMG_0004.CR2"]
        )
        #expect(
            try names(PhotoFilter(folderId: sportFolderId, cameraModel: "Canon EOS-1D X Mark II"))
                == ["IMG_0004.CR2", "100%_test.CR2"]
        )
    }

    @Test func textMatchesCameraMake() throws {
        #expect(try names(PhotoFilter(text: "sony")) == ["DSC0001.ARW", "DSC0002.ARW"])
        #expect(try names(PhotoFilter(text: "island sony")) == ["DSC0001.ARW", "DSC0002.ARW"])
    }

    @Test func textMatchesNameFolderCameraAndLens() throws {
        #expect(try names(PhotoFilter(text: "dsc0002")) == ["DSC0002.ARW"])
        #expect(try names(PhotoFilter(text: "island")).count == 3)
        #expect(try names(PhotoFilter(text: "1d x")).count == 3)
        #expect(try names(PhotoFilter(text: "16-35")) == ["DSC0001.ARW", "DSC0002.ARW"])
    }

    @Test func everyTextTermMustMatch() throws {
        #expect(try names(PhotoFilter(text: "island canon")) == ["IMG_0003.CR2"])
        #expect(try names(PhotoFilter(text: "island gibtsnicht")).isEmpty)
    }

    @Test func likeWildcardsInTextAreTakenLiterally() throws {
        #expect(try names(PhotoFilter(text: "100%")) == ["100%_test.CR2"])
        #expect(try names(PhotoFilter(text: "%_t")) == ["100%_test.CR2"])
        // Unescaped, "_" would match any character and so all six photos.
        #expect(try names(PhotoFilter(text: "_")) == ["IMG_0003.CR2", "IMG_0004.CR2", "100%_test.CR2"])
    }

    @Test func captureRangeIsHalfOpenAndSkipsUndated() throws {
        let august = try Self.day(2016, 8, 1)..<Self.day(2016, 8, 20)
        #expect(try names(PhotoFilter(captureRange: august)) == ["DSC0001.ARW"])

        let everything = Date.distantPast..<Date.distantFuture
        #expect(try names(PhotoFilter(captureRange: everything)).count == 5)
    }

    @Test func timelineCountsPerMonth() throws {
        #expect(try timeline(PhotoFilter()) == ["2016-8: 2", "2016-9: 1", "2017-1: 2"])
        #expect(try timeline(PhotoFilter(folderId: islandFolderId)) == ["2016-8: 2", "2016-9: 1"])
        #expect(
            try timeline(PhotoFilter(cameraModel: "Canon EOS-1D X Mark II"))
                == ["2016-9: 1", "2017-1: 2"]
        )
    }

    @Test func timelineIgnoresCaptureRange() throws {
        let january = try Self.day(2017, 1, 1)..<Self.day(2017, 2, 1)
        #expect(try timeline(PhotoFilter(captureRange: january)).count == 3)
    }

    @Test func bucketIntervalSelectsExactlyItsPhotos() throws {
        let buckets = try catalog.dbPool.read { db in
            try TimelineBucket.fetchTimeline(db, filter: PhotoFilter())
        }
        for bucket in buckets {
            let interval = try #require(bucket.interval)
            #expect(try names(PhotoFilter(captureRange: interval)).count == bucket.count)
        }
    }

    @Test func bucketsFollowLocalMonthBoundaries() throws {
        let calendar = TimelineBucket.calendar
        let lastSecond = try #require(
            calendar.date(
                from: DateComponents(year: 2018, month: 12, day: 31, hour: 23, minute: 59, second: 59)
            )
        )
        let firstSecond = try #require(
            calendar.date(from: DateComponents(year: 2019, month: 1, day: 1, hour: 0, minute: 0, second: 1))
        )
        try catalog.dbPool.write { db in
            for (index, date) in [lastSecond, firstSecond].enumerated() {
                var file = FileRecord(
                    folderId: sportFolderId, name: "edge\(index).jpg", size: 1, mtime: .now,
                    partialHash: "edge\(index)"
                )
                try file.insert(db)
                var asset = Asset(
                    uuid: "edge-\(index)", fileId: try #require(file.id), captureTime: date,
                    width: nil, height: nil
                )
                try asset.insert(db)
            }
        }
        let edges = try timeline(PhotoFilter(text: "edge"))
        #expect(edges == ["2018-12: 1", "2019-1: 1"])
    }

    private func ids(named names: [String]) throws -> [Int64] {
        let all = try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        return all.filter { names.contains($0.fileName) }.map(\.id)
    }

    @Test func ratingIsStoredClampedAndFiltered() throws {
        let rated = try ids(named: ["DSC0001.ARW", "IMG_0003.CR2"])
        let best = try ids(named: ["IMG_0004.CR2"])
        try catalog.dbPool.write { db in
            try Asset.setRating(db, assetIds: rated, rating: 3)
            try Asset.setRating(db, assetIds: best, rating: 9)
        }
        #expect(try names(PhotoFilter(minimumRating: 3)) == ["DSC0001.ARW", "IMG_0003.CR2", "IMG_0004.CR2"])
        #expect(try names(PhotoFilter(minimumRating: 4)) == ["IMG_0004.CR2"])
        #expect(try names(PhotoFilter(folderId: islandFolderId, minimumRating: 1)).count == 2)
        #expect(PhotoFilter(minimumRating: 1).narrowsWithinScope)

        let grid = try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        #expect(grid.first { $0.fileName == "IMG_0004.CR2" }?.rating == 5)

        try catalog.dbPool.write { db in try Asset.setRating(db, assetIds: best, rating: -2) }
        #expect(try names(PhotoFilter(minimumRating: 1)) == ["DSC0001.ARW", "IMG_0003.CR2"])
    }

    @Test func flagIsStoredAndFiltered() throws {
        let picked = try ids(named: ["DSC0002.ARW"])
        let rejected = try ids(named: ["scan.jpg", "100%_test.CR2"])
        try catalog.dbPool.write { db in
            try Asset.setFlag(db, assetIds: picked, flag: .picked)
            try Asset.setFlag(db, assetIds: rejected, flag: .rejected)
        }
        #expect(try names(PhotoFilter(flag: .picked)) == ["DSC0002.ARW"])
        #expect(try names(PhotoFilter(flag: .rejected)) == ["scan.jpg", "100%_test.CR2"])
        #expect(try names(PhotoFilter(flag: .unflagged)).count == 3)
        #expect(PhotoFilter(flag: .unflagged).narrowsWithinScope)

        let grid = try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        #expect(grid.first { $0.fileName == "DSC0002.ARW" }?.flag == .picked)

        try catalog.dbPool.write { db in try Asset.setFlag(db, assetIds: picked, flag: .unflagged) }
        #expect(try names(PhotoFilter(flag: .picked)).isEmpty)
    }

    @Test func ratingManyPhotosAtOnceWorks() throws {
        let many: [Int64] = try catalog.dbPool.write { db in
            var ids: [Int64] = []
            for index in 0..<12_000 {
                var file = FileRecord(
                    folderId: sportFolderId, name: "bulk\(index).jpg", size: 1, mtime: .now,
                    partialHash: "bulk\(index)"
                )
                try file.insert(db)
                var asset = Asset(
                    uuid: "bulk-\(index)", fileId: try #require(file.id), captureTime: nil,
                    width: nil, height: nil
                )
                try asset.insert(db)
                ids.append(try #require(asset.id))
            }
            try Asset.setRating(db, assetIds: ids, rating: 2)
            return ids
        }
        let count = try catalog.dbPool.read { db in
            try Asset.filter(Column("rating") == 2).fetchCount(db)
        }
        #expect(count == many.count)
    }

    @Test func detailLocatesTheOriginal() throws {
        let id = try #require(try ids(named: ["IMG_0003.CR2"]).first)
        let detail = try #require(
            try catalog.dbPool.read { db in try PhotoDetail.fetch(db, assetId: id) }
        )
        #expect(detail.relativePath == "Reisen/Island/IMG_0003.CR2")
        #expect(detail.volumeUUID == "VOL-F")
        #expect(detail.cameraModel == "Canon EOS-1D X Mark II")
        #expect(detail.displaySize == nil)
        #expect(try catalog.dbPool.read { db in try PhotoDetail.fetch(db, assetId: -1) } == nil)
    }

    @Test func displaySizeFollowsOrientation() {
        var detail = PhotoDetail(
            id: 1, uuid: "u", fileName: "a.CR2", folderPath: "", volumeUUID: "v", volumeName: "V",
            width: 5472, height: 3648, orientation: 1
        )
        #expect(detail.displaySize?.width == 5472)
        #expect(detail.relativePath == "a.CR2")
        detail.orientation = 6
        #expect(detail.displaySize?.width == 3648)
        #expect(detail.displaySize?.height == 5472)
    }

    @Test func facetsListCamerasAndLensesWithCounts() throws {
        let (all, sport) = try catalog.dbPool.read { db in
            (
                try FilterFacets.fetch(db),
                try FilterFacets.fetch(db, scope: PhotoFilter(folderId: sportFolderId))
            )
        }
        #expect(all.cameras.map(\.value) == ["Canon EOS-1D X Mark II", "ILCE-7M2"])
        #expect(all.cameras.map(\.count) == [3, 2])
        #expect(all.lenses.map(\.count) == [2, 2])
        #expect(sport.cameras.map(\.count) == [2])
        #expect(sport.lenses.map(\.value) == ["EF70-200mm f/2.8L IS II USM"])
    }
}
