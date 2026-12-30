import Foundation
import GRDB
import Testing

@testable import FolioCatalog
@testable import FolioCore
@testable import FolioImport
@testable import FolioRender

/// Originals that are cut off or overwritten: they open and show a preview all the same.
extension ImporterTests {
    /// A TIFF with a small picture at its beginning and, like a RAW, a large one after it as
    /// lossless JPEG. ImageIO only looks at the first. `padding` surrounds the large one: with
    /// 1 MB, `PartialHash` does not see it.
    private func rawLike(padding: Int = 0) -> Data {
        let (width, height, second, pixels) = (48, 32, 512, 1_024)
        let small = Data((0..<(width * height * 3)).map { UInt8($0 * 5 % 251) })
        // Noise like a sensor's: differences of many sizes.
        let samples = (0..<(256 * 128)).map { (index: Int) -> UInt16 in
            let noise = index * index % 8_191 % 97
            return UInt16(2_000 + noise)
        }
        let large = samples.withUnsafeBufferPointer { LosslessJPEG.encode($0, width: 256, height: 128, components: 1) }
        var data = Data([0x49, 0x49, 42, 0, 8, 0, 0, 0])
        data += TIFFDirectory([
            .long(256, [width]), .long(257, [height]), .short(258, [8, 8, 8]), .short(259, [1]), .short(262, [2]),
            .long(273, [pixels]), .short(277, [3]), .long(278, [height]), .long(279, [small.count]),
            .long(330, [second]),
        ]).data(at: 8)
        data.count = second
        data += TIFFDirectory([
            .long(256, [256]), .long(257, [128]), .short(258, [16]), .short(259, [7]), .short(262, [32_803]),
            .long(273, [pixels + small.count + padding]), .long(279, [large.count]),
        ]).data(at: second)
        data.count = pixels
        return data + small + Data(count: padding) + large + Data(count: padding)
    }

    private func write(_ data: Data, _ name: String, age: TimeInterval = 0) throws {
        let url = photos.appending(path: name)
        try data.write(to: url)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1_600_000_000 - age)], ofItemAtPath: url.path)
    }

    private var overwritten: Data { overwritten() }

    private func overwritten(padding: Int = 0) -> Data {
        var data = rawLike(padding: padding)
        let start = data.count - padding - 9_000
        data.replaceSubrange(start..<(start + 4_096), with: Data(count: 4_096))
        return data
    }

    private func damagedNames(in catalog: Catalog? = nil) async throws -> [String] {
        try await (catalog ?? self.catalog).dbPool.read { db in
            let names = try GridPhoto.fetchGrid(db, filter: PhotoFilter(damagedOnly: true)).map(\.fileName).sorted()
            #expect(try CleanupSummary.fetch(db).damagedCount == names.count)
            return names
        }
    }

    private func check(
        _ depth: OriginalCheck.Depth = .everything, volumeRoot: @escaping @Sendable (String) -> URL? = {
            VolumeLocator.rootURL(forVolumeUUID: $0)
        }
    ) async throws -> OriginalCheckResult {
        let ids = try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db).map(\.id) }
        var checker = OriginalChecker(catalog: catalog, volumeRoot: volumeRoot)
        checker.depth = depth
        return try await checker.run(assetIds: ids)
    }

    @Test func importNamesFilesThatAreCutOff() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let whole = rawLike()
        try write(whole, "a.tif")
        try write(whole.prefix(whole.count - 9_000), "b.tif")
        try makeJPEG(named: "c.jpg", date: "2016:08:14 10:00:00")

        let result = try await Importer(catalog: catalog).addFolder(photos)
        // It comes in: what is left may be all there is.
        #expect(result.imported == 3 && result.failed == 0)
        #expect(result.damaged.count == 1)
        #expect(result.damaged.messages.first?.hasPrefix("b.tif: \(FileDamage.truncated.title)") == true)
        #expect(result.summary.contains(L10n.text("1 beschädigt", en: "1 damaged")))
        #expect(try await damagedNames() == ["b.tif"])
        let id = try await assetId(named: "b.tif")
        #expect(try await catalog.dbPool.read { db in try PhotoDetail.fetch(db, assetId: id)?.damage } == .truncated)

        // Unchanged files are left alone, and the mark stays.
        let again = try await Importer(catalog: catalog).addFolder(photos)
        #expect(again.skipped == 3 && again.damaged.count == 0)
        #expect(try await damagedNames() == ["b.tif"])

        // The file comes back from a backup.
        try write(whole, "b.tif", age: 60)
        let repaired = try await Importer(catalog: catalog).addFolder(photos)
        #expect(repaired.updated == 1 && repaired.damaged.count == 0)
        #expect(try await damagedNames() == [])
    }

    /// The copy is as damaged as the file on the card, and says so before that is emptied.
    @Test func importNamesCopiesOfFilesThatAreCutOff() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write(rawLike(), "a.tif")
        try write(rawLike().dropLast(9_000), "b.tif")
        let archive = root.appending(path: "Archive")
        try FileManager.default.createDirectory(at: archive, withIntermediateDirectories: true)

        let result = try await Importer(catalog: catalog).addCopies(
            ofFolder: photos, to: CopyDestination(folder: archive, subfolders: .none))
        #expect(result.copied == 2 && result.imported == 2 && result.failed == 0)
        #expect(result.damaged.messages.map { String($0.prefix(5)) } == ["b.tif"])
        #expect(try await damagedNames() == ["b.tif"])
    }

    /// The card has a photo intact whose file in the library is overwritten in the middle,
    /// where the partial hash does not look. It must not be passed over: the card is emptied.
    @Test func anIntactPhotoIsCopiedBesideItsDamagedOne() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let megabyte = PartialHash.chunkSize
        let (whole, damaged) = (rawLike(padding: megabyte), overwritten(padding: megabyte))
        try write(whole, "a.tif")
        // This one is as damaged on the card, so copying it again would gain nothing.
        try write(damaged + Data([0]), "b.tif")
        let library = root.appending(path: "Library", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        try damaged.write(to: library.appending(path: "a.tif"))
        try (damaged + Data([0])).write(to: library.appending(path: "b.tif"))
        _ = try await Importer(catalog: catalog).addFolder(library)
        func states() async throws -> [ImportCandidates.State] {
            try await ImportCandidates.find([photos], in: catalog).forCopying(in: catalog, cards: []).files.map(\.state)
        }

        // Byte comparison finds the difference even before a damage check.
        #expect(try await states() == [.new, .inCatalog])
        #expect(try await check().damaged.count == 2)
        #expect(try await states() == [.new, .inCatalog])

        let destination = CopyDestination(folder: library, subfolders: .none)
        let result = try await Importer(catalog: catalog).addCopies(ofFolder: photos, to: destination)
        #expect(result.copied == 1 && result.imported == 1 && result.known == 1 && result.damaged.count == 0)
        #expect(try Data(contentsOf: library.appending(path: "a-2.tif")) == whole)
        // The damaged file stays as it is, and the next look at the card finds the good one.
        #expect(try Data(contentsOf: library.appending(path: "a.tif")) == damaged)
        #expect(try await damagedNames() == ["a.tif", "b.tif"])
        #expect(try await states() == [.inCatalog, .inCatalog])
    }

    @Test func checkingFindsWhatTheImportCannotSee() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let whole = rawLike()
        try write(whole, "a.tif")
        try write(overwritten, "b.tif")
        try makeJPEG(named: "c.jpg", date: "2016:08:14 10:00:00")
        #expect(try await Importer(catalog: catalog).addFolder(photos).damaged.count == 0)
        // This one is cut off after the import.
        try write(whole.dropLast(5_000), "a.tif")

        let quick = try await check(.structure)
        #expect(quick.checked == 2 && quick.unsupported == 1 && quick.damaged.count == 1)
        #expect(try await damagedNames() == ["a.tif"])

        let full = try await check()
        #expect(full.damaged.messages.map { String($0.prefix(5)) }.sorted() == ["a.tif", "b.tif"])
        #expect(full.isFinished && full.done == full.total && full.failed == 0)
        #expect(try await damagedNames() == ["a.tif", "b.tif"])

        // Looking at the length does not acquit a file with foreign blocks.
        #expect(try await check(.structure).damaged.count == 2)
        #expect(try await damagedNames() == ["a.tif", "b.tif"])
        // Neither does an import because the file has a new date.
        try write(overwritten, "b.tif", age: 60)
        #expect(try await Importer(catalog: catalog).addFolder(photos).damaged.count == 2)
        #expect(try await damagedNames() == ["a.tif", "b.tif"])

        try write(whole, "a.tif")
        try write(whole, "b.tif", age: 60)
        let repaired = try await check()
        #expect(repaired.recovered == 2 && repaired.damaged.count == 0)
        #expect(try await damagedNames() == [])
    }

    /// Without the file there is nothing to say about it: what is known stays.
    @Test func checkingKeepsWhatItCannotReach() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try write(rawLike().dropLast(5_000), "a.tif")
        _ = try await Importer(catalog: catalog).addFolder(photos)

        let offline = try await check(volumeRoot: { _ in nil })
        #expect(offline.offline == 1 && offline.checked == 0 && offline.recovered == 0)
        #expect(try await damagedNames() == ["a.tif"])

        try FileManager.default.removeItem(at: photos.appending(path: "a.tif"))
        let missing = try await check()
        #expect(missing.failed == 1 && missing.failures.first?.hasPrefix("a.tif: ") == true)
        #expect(try await damagedNames() == ["a.tif"])
    }

    @Test func checkingOnlyReadsTheOriginals() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        for (name, data) in [("a.tif", rawLike()), ("b.tif", overwritten)] { try write(data, name) }
        _ = try await Importer(catalog: catalog).addFolder(photos)
        func state() throws -> [String] {
            try FileManager.default.contentsOfDirectory(atPath: photos.path).sorted().map { name in
                let url = photos.appending(path: name)
                let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
                return "\(name) \(attributes[.modificationDate] ?? "") \(try Data(contentsOf: url).hashValue)"
            }
        }
        let before = try state()
        _ = try await check()
        #expect(try state() == before)
    }
}

extension RawSampleImportTests {
    /// Copies of the real files, cut off and overwritten the way two photos of a real
    /// library were found.
    @Test func damageInRealFilesIsFound() async throws {
        let copy = root.appending(path: "copy")
        // Reading the data of the large files takes long in a debug build, so only two do.
        var overwritten = 0
        for original in Self.samples {
            let url = copy.appendingPathExtension(original.pathExtension)
            defer { try? FileManager.default.removeItem(at: url) }
            let data = try Data(contentsOf: original)
            #expect(try OriginalCheck.run(original, depth: .structure) == .intact, "\(original.lastPathComponent)")

            try data.prefix(2 << 20).write(to: url)
            #expect(try OriginalCheck.run(url, depth: .structure).finding?.damage == .truncated)

            // Only CR2s hold their RAW data as lossless JPEG, and at their end.
            guard original.pathExtension.lowercased() == "cr2", overwritten < 2 else { continue }
            overwritten += 1
            #expect(try OriginalCheck.run(original, depth: .everything) == .intact, "\(original.lastPathComponent)")
            for block in [data[4_096..<8_192], Data(count: 4_096), data[(1 << 20)..<((1 << 20) + 4_096)]] {
                var damaged = data
                let start = (data.count - (6 << 20)) & ~4_095
                damaged.replaceSubrange(start..<(start + 4_096), with: block)
                try damaged.write(to: url)
                #expect(try OriginalCheck.run(url, depth: .structure) == .intact)
                #expect(try OriginalCheck.run(url, depth: .everything).finding?.damage == .corrupt)
            }
        }
    }
}
