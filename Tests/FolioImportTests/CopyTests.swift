import Foundation
import FolioCore
import GRDB
import Testing

@testable import FolioCatalog
@testable import FolioImport

/// An import that copies the photos into a folder first.
extension ImporterTests {
    private var archive: URL { root.appending(path: "Archiv", directoryHint: .isDirectory) }

    private func makeArchive(_ subfolders: CopyDestination.Subfolders = .yearAndDay) throws -> CopyDestination {
        try FileManager.default.createDirectory(at: archive, withIntermediateDirectories: true)
        return CopyDestination(folder: archive, subfolders: subfolders)
    }

    /// Every file below a folder with its content, by its path from there.
    private func contents(_ folder: URL) throws -> [String: Data] {
        let base = folder.resolvingSymlinksInPath().path + "/"
        var files: [String: Data] = [:]
        for case let url as URL in try #require(FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil))
        where !url.hasDirectoryPath {
            files[String(url.resolvingSymlinksInPath().path.dropFirst(base.count))] = try Data(contentsOf: url)
        }
        return files
    }

    @discardableResult
    private func write(_ name: String, _ text: String, day: String = "2016-08-14") throws -> URL {
        let url = photos.appending(path: name)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        let noon = try #require(ExifDate.parse(day + " 12:00:00"))
        try FileManager.default.setAttributes([.modificationDate: noon], ofItemAtPath: url.path)
        return url
    }

    /// Copies photos without a catalog. The files need not be pictures.
    @discardableResult
    private func copy(_ files: [URL], to destination: CopyDestination) -> [PhotoCopier.Outcome] {
        var copier = PhotoCopier(destination: destination)
        return PhotoCopier.shots(of: files).map { copier.copy($0) }
    }

    private func count(_ table: String) async throws -> Int? {
        try await catalog.dbPool.read { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM \(table)") }
    }

    // MARK: The whole import

    @Test("IMP-12 · Copying leaves the originals intact")
    func copiesGoToTheFolderOfTheirDayAndIntoTheCatalog() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 23:59:00")
        try makeJPEG(named: "b.jpg", date: "2017:01:02 00:01:00")
        try makeJPEG(named: "none.jpg", date: "0000:00:00 00:00:00")
        let modified = try #require(ExifDate.parse("2015:03:04 12:00:00"))
        try FileManager.default.setAttributes(
            [.modificationDate: modified], ofItemAtPath: photos.appending(path: "none.jpg").path)
        let before = try contents(photos)
        var importer = Importer(catalog: catalog)
        importer.keywords = [["Reise"]]

        let result = try await importer.addCopies(ofFolder: photos, to: try makeArchive())

        #expect(result.copied == 3 && result.imported == 3 && result.failed == 0 && result.done == result.discovered)
        let copies = try contents(archive)
        #expect(copies == [
            "2016/2016-08-14/a.jpg": before["a.jpg"], "2017/2017-01-02/b.jpg": before["b.jpg"],
            "2015/2015-03-04/none.jpg": before["none.jpg"],
        ])
        #expect(try contents(photos) == before)
        let grid = try await catalog.dbPool.read { db in try GridPhoto.fetchGrid(db) }
        #expect(grid.count == 3)
        // Without a capture time a photo goes by the date of its file, which the copy keeps.
        #expect(try #require(grid.first { $0.fileName == "none.jpg" }).captureTime == modified)
        let folders = try await catalog.dbPool.read { db in try String.fetchAll(db, sql: "SELECT path FROM folder") }
        #expect(folders.count == 3 && folders.allSatisfy { $0.contains("/Archiv/") })
        #expect(try await count("assetKeyword") == 3)

        // The same card again: nothing is copied, whatever the photos are called by now.
        try FileManager.default.moveItem(at: photos.appending(path: "a.jpg"), to: photos.appending(path: "renamed.jpg"))
        let again = try await importer.addCopies(ofFolder: photos, to: try makeArchive())
        #expect(again.known == 3 && again.copied == 0 && again.imported == 0 && again.done == again.discovered)
        #expect(try contents(archive) == copies)
    }

    @Test func theSidecarComesAlongBeforeThePhotoIsRead() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try write("a.jpg.xmp", """
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
            <rdf:Description xmlns:xmp="http://ns.adobe.com/xap/1.0/" xmp:Rating="4"/></rdf:RDF></x:xmpmeta>
            """)
        _ = try await Importer(catalog: catalog).addCopies(ofFolder: photos, to: try makeArchive(.none))
        #expect(try Set(contents(archive).keys) == ["a.jpg", "a.jpg.xmp"])
        #expect(try await photo("a.jpg").rating == 4)
    }

    /// Whatever goes wrong with a copy, it neither stays in the folder nor gets into the catalog.
    @Test func aCopyThatDiffersIsDiscarded() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00", width: 800)
        let size = try #require(try contents(photos)["a.jpg"]).count
        var importer = Importer(catalog: catalog)
        // One changed byte in the middle.
        importer.copyWritten = { url in
            var data = try Data(contentsOf: url)
            guard data.count == size else { return }
            data[size / 2] ^= 1
            try data.write(to: url)
        }
        let result = try await importer.addCopies(ofFolder: photos, to: try makeArchive(.none))
        #expect(result.copied == 1 && result.imported == 1 && result.failed == 1)
        #expect(result.failures.first?.contains("a.jpg") == true)
        #expect(try Set(contents(archive).keys) == ["b.jpg"])

        let second = try await Importer(catalog: catalog).addCopies(ofFolder: photos, to: try makeArchive(.none))
        #expect(second.copied == 1 && second.known == 1 && second.imported == 1)
        #expect(try contents(archive) == contents(photos))
    }

    @Test func aCancelledCopyKeepsWhatIsDoneAndGoesOn() async throws {
        for index in 0..<10 { try makeJPEG(named: "\(index).jpg", date: "2016:08:14 10:00:0\(index)") }
        let destination = try makeArchive()
        var importer = Importer(catalog: catalog)
        importer.batchSize = 3
        let first = importer
        // As the button does it: from outside, once five photos are copied.
        let (copied, copy) = AsyncStream.makeStream(of: Int.self)
        importer.copyWritten = { [archive] _ in
            let done = try FileManager.default.subpathsOfDirectory(atPath: archive.path).count { $0.hasSuffix(".jpg") }
            guard done == 4 else { return }
            copy.yield(done)
            Thread.sleep(forTimeInterval: 0.5)
        }
        let cancelled = importer
        let run = Task { try await cancelled.addCopies(ofFolder: photos, to: destination) }
        for await _ in copied { break }
        run.cancel()
        let result = try await run.value
        #expect(result.stop == .cancelled && result.copied == 5 && result.imported == 5)
        // Every copy is in the catalog, and every photo of the catalog is there.
        #expect(try await count("asset") == 5)
        #expect(try contents(archive).count == 5)

        // As if the first run had ended before the catalog knew of its last copies.
        try await catalog.dbPool.write { db in try db.execute(sql: "DELETE FROM asset; DELETE FROM file") }
        let second = try await first.addCopies(ofFolder: photos, to: destination)
        #expect(second.stop == nil && second.copied == 5 && second.imported == 10)
        #expect(try contents(archive).count == 10)
    }

    @Test func aMissingDestinationIsNotMade() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        let importer = Importer(catalog: catalog)
        await #expect(throws: CopyError.destinationMissing(archive)) {
            try await importer.addCopies(ofFolder: photos, to: CopyDestination(folder: archive))
        }
        #expect(!FileManager.default.fileExists(atPath: archive.path))
        await #expect(throws: CopyError.destinationInCatalog) {
            try await importer.addCopies(ofFolder: photos, to: CopyDestination(folder: catalog.url))
        }

        // The drive goes away on the way: the first photo names it, the others are not tried.
        try makeJPEG(named: "b.jpg", date: "2016:08:14 11:00:00")
        var interrupted = importer
        interrupted.copyWritten = { [archive] _ in try FileManager.default.removeItem(at: archive) }
        let result = try await interrupted.addCopies(ofFolder: photos, to: try makeArchive(.none))
        #expect(result.stop == .failed(CopyError.destinationMissing(archive).localizedDescription))
        #expect(result.copied == 0 && result.failed == 0)
    }

    // MARK: Names

    @Test func filesOfOneShotStayTogether() throws {
        #expect(PhotoCopier.split("IMG_1.CR2.xmp")?.stem == "IMG_1")
        #expect(PhotoCopier.split("IMG_1.xmp")?.rest == ".xmp")
        #expect(PhotoCopier.split("IMG.1.JPG")?.stem == "IMG.1")
        #expect(PhotoCopier.split("notes.txt") == nil)

        let raw = try write("100/IMG_1.CR2", "raw")
        let jpeg = try write("100/IMG_1.JPG", "jpeg")
        try write("100/IMG_1.xmp", "sidecar")
        try write("100/IMG_1.JPG.xmp", "sidecar of the JPEG")
        try write("100/IMG_1.txt", "note")
        // The counter of the camera started again: another shot of the same name and day.
        let other = try write("101/IMG_1.CR2", "other raw")
        let otherJPEG = try write("101/IMG_1.jpg", "other jpeg")

        let destination = try makeArchive(.day)
        let outcomes = copy([raw, jpeg, other, otherJPEG], to: destination)
        #expect(outcomes.map(\.copied) == [2, 2])
        let expected = [
            "2016-08-14/IMG_1.CR2": "raw", "2016-08-14/IMG_1.JPG": "jpeg", "2016-08-14/IMG_1.xmp": "sidecar",
            "2016-08-14/IMG_1.JPG.xmp": "sidecar of the JPEG", "2016-08-14/IMG_1-2.CR2": "other raw",
            "2016-08-14/IMG_1-2.jpg": "other jpeg",
        ].mapValues { Data($0.utf8) }
        #expect(try contents(archive) == expected)

        // Once more: the files are found, also the ones with a number, and none is made anew.
        let again = copy([raw, jpeg, other, otherJPEG], to: destination)
        #expect(again.map(\.copied) == [0, 0] && again.map(\.photos) == outcomes.map(\.photos))
        #expect(try contents(archive) == expected)
    }

    @Test func aRawCopiedLaterJoinsItsJPEG() throws {
        let jpeg = try write("101/IMG_1.JPG", "jpeg")
        let raw = try write("101/IMG_1.CR2", "raw")
        try write("101/IMG_1.CR2.xmp", "sidecar of the RAW")
        let destination = try makeArchive(.none)
        try Data("somebody else's".utf8).write(to: archive.appending(path: "img_1.jpg"))

        copy([jpeg], to: destination)
        // Not the sidecar: its RAW was not wanted.
        #expect(try Set(contents(archive).keys) == ["img_1.jpg", "IMG_1-2.JPG"])
        copy([raw], to: destination)
        #expect(try Set(contents(archive).keys) == ["img_1.jpg", "IMG_1-2.JPG", "IMG_1-2.CR2", "IMG_1-2.CR2.xmp"])
        #expect(try contents(archive)["img_1.jpg"] == Data("somebody else's".utf8))
    }

    @Test func sidecarsInTheDestinationAreNeverReplaced() throws {
        let raw = try write("IMG_1.CR2", "raw")
        try write("IMG_1.xmp", "from the card")
        let destination = try makeArchive(.none)
        copy([raw], to: destination)
        // Folio wrote a rating since. The photo is the same, so its sidecar stays as it is.
        try Data("with a rating".utf8).write(to: archive.appending(path: "IMG_1.xmp"))
        copy([raw], to: destination)
        #expect(try contents(archive) == ["IMG_1.CR2": Data("raw".utf8), "IMG_1.xmp": Data("with a rating".utf8)])

        // A sidecar without its photo belongs to another one and would be read for this.
        let second = try write("IMG_2.CR2", "second")
        try Data("a stranger's".utf8).write(to: archive.appending(path: "IMG_2.xmp"))
        copy([second], to: destination)
        #expect(try contents(archive)["IMG_2-2.CR2"] == Data("second".utf8))
        #expect(try contents(archive)["IMG_2.CR2"] == nil)
    }

    @Test func aNameTakenMeanwhileIsNotReplaced() throws {
        let destination = try makeArchive(.none)
        let temporary = archive.appending(path: PhotoCopier.temporaryName())
        let target = archive.appending(path: "a.jpg")
        try Data("mine".utf8).write(to: temporary)
        try Data("theirs".utf8).write(to: target)
        #expect(throws: CopyError.nameTaken("a.jpg")) { try PhotoCopier.publish(temporary, as: target) }
        #expect(try Data(contentsOf: target) == Data("theirs".utf8))

        // A copy that was begun and never finished goes, once it cannot be another run's.
        try write("b.jpg", "b")
        PhotoCopier.removeLeftovers(in: archive)
        #expect(FileManager.default.fileExists(atPath: temporary.path))
        try Data("x".utf8).write(to: archive.appending(path: "Folio-notes.partial"))
        PhotoCopier.removeLeftovers(in: archive, now: .now.addingTimeInterval(90_000))
        #expect(try Set(contents(destination.folder).keys) == ["a.jpg", "Folio-notes.partial"])
    }

    /// Cameras lock photos on the card. The copy of one can be changed.
    @Test func aLockedPhotoIsCopiedWithoutItsLock() throws {
        let photo = try write("IMG_1.CR2", "raw")
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: photo.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: photo.path) }
        #expect(copy([photo], to: try makeArchive(.none)).first?.copied == 1)
        let copy = archive.appending(path: "IMG_1.CR2")
        #expect(try FileManager.default.attributesOfItem(atPath: copy.path)[.immutable] as? Bool == false)
        #expect(FileManager.default.isWritableFile(atPath: copy.path))
    }

    /// Copying a folder onto itself makes nothing new.
    @Test func aPhotoThatIsInTheDestinationIsLeftThere() throws {
        let photo = try write("IMG_1.CR2", "raw")
        let outcome = copy([photo], to: CopyDestination(folder: photos, subfolders: .none))
        #expect(outcome.first?.copied == 0 && outcome.first?.photos.count == 1)
        #expect(try contents(photos).count == 1)
    }

    // MARK: New names

    private func rename(_ text: String, start: Int = 1, digits: Int = 3) throws -> CopyDestination {
        var destination = try makeArchive(.none)
        destination.names = NamePattern(text, start: start, digits: digits)
        return destination
    }

    @Test func aPatternNamesAllFilesOfAShotAlike() throws {
        let raw = try write("100/IMG_1.CR2", "raw")
        let jpeg = try write("100/IMG_1.JPG", "jpeg")
        try write("100/IMG_1.xmp", "sidecar")
        try write("100/IMG_1.JPG.xmp", "sidecar of the JPEG")
        let next = try write("100/IMG_2.CR2", "next", day: "2016-08-15")
        var destination = try rename("Island_{seq}", start: 9)
        destination.subfolders = .day

        #expect(destination.example(for: [raw, jpeg]) == "2016-08-14/Island_009.CR2")
        // Looking makes no folder.
        #expect(try contents(archive).isEmpty && !FileManager.default.fileExists(atPath: archive.path + "/2016-08-14"))
        copy([raw, jpeg, next], to: destination)
        #expect(try contents(archive) == [
            "2016-08-14/Island_009.CR2": "raw", "2016-08-14/Island_009.JPG": "jpeg",
            "2016-08-14/Island_009.xmp": "sidecar", "2016-08-14/Island_009.JPG.xmp": "sidecar of the JPEG",
            // The number goes on in the next folder.
            "2016-08-15/Island_010.CR2": "next",
        ].mapValues { Data($0.utf8) })
    }

    @Test func dateAndTimeComeFromTheCamera() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 23:59:07")
        try makeJPEG(named: "none.jpg", date: "0000:00:00 00:00:00")
        let modified = try #require(ExifDate.parse("2015:03:04 12:05:06"))
        try FileManager.default.setAttributes(
            [.modificationDate: modified], ofItemAtPath: photos.appending(path: "none.jpg").path)
        let result = try await Importer(catalog: catalog)
            .addCopies(ofFolder: photos, to: try rename("{date}_{time}_{name}"))
        #expect(result.copied == 2 && result.imported == 2)
        #expect(try Set(contents(archive).keys) == ["2016-08-14_235907_a.jpg", "2015-03-04_120506_none.jpg"])
        #expect(try await photo("2016-08-14_235907_a.jpg").rating == 0)
    }

    @Test func aRunningNumberGoesOnBehindTheHighest() throws {
        let destination = try rename("Island_{seq}")
        let first = try (1...3).map { try write("A/IMG_\($0).CR2", "first \($0)") }
        copy(first, to: destination)
        // A photo taken out leaves a gap, which no other fills.
        try FileManager.default.removeItem(at: archive.appending(path: "Island_002.CR2"))
        try Data("a stranger's".utf8).write(to: archive.appending(path: "Island_7.CR2"))
        let second = try (1...2).map { try write("B/IMG_\($0).CR2", "second \($0)") }
        copy(second, to: destination)
        #expect(try contents(archive) == [
            "Island_001.CR2": "first 1", "Island_003.CR2": "first 3", "Island_004.CR2": "second 1",
            "Island_005.CR2": "second 2", "Island_7.CR2": "a stranger's",
        ].mapValues { Data($0.utf8) })
        // A higher start counts, a lower one does not.
        #expect(try rename("Island_{seq}", start: 50).example(for: [try write("C/IMG_1.CR2", "third")]) == "Island_050.CR2")
        #expect(try rename("Island_{seq}", start: 0).example(for: first) == "Island_001.CR2")
        #expect(try rename("Iceland_{seq}", start: 0).example(for: first) == "Iceland_000.CR2")
    }

    @Test func aRunningNumberGoesOnFromDayToDay() throws {
        let destination = try rename("{date}_Island_{seq}")
        copy([try write("A/IMG_1.CR2", "a"), try write("A/IMG_2.CR2", "b", day: "2016-08-16")], to: destination)
        // A later import with a day between those of the first.
        copy([try write("B/IMG_1.CR2", "c", day: "2016-08-15"), try write("B/IMG_2.CR2", "d")], to: destination)
        #expect(try Set(contents(archive).keys) == [
            "2016-08-14_Island_001.CR2", "2016-08-16_Island_002.CR2",
            "2016-08-15_Island_003.CR2", "2016-08-14_Island_004.CR2",
        ])
        // The number of the camera is none of the pattern.
        try Data("x".utf8).write(to: archive.appending(path: "IMG_4711.CR2"))
        #expect(try rename("{name}_{seq}").example(for: [try write("C/IMG_1.CR2", "e")]) == "IMG_1_001.CR2")
    }

    /// As after a power cut: the copies are there, and the catalog does not know them.
    @Test func aRenamedPhotoIsFoundAgain() throws {
        let photos = try (1...5).map { try write("IMG_\($0).CR2", "photo \($0)") }
        let destination = try rename("Island_{seq}")
        copy(Array(photos.prefix(3)), to: destination)
        let outcomes = copy(photos, to: destination)
        #expect(outcomes.map(\.copied) == [0, 0, 0, 1, 1])
        #expect(try Set(contents(archive).keys) == Set((1...5).map { "Island_00\($0).CR2" }))

        // The RAW joins the JPEG that was copied without it.
        let jpeg = try write("IMG_9.JPG", "jpeg")
        copy([jpeg], to: destination)
        let raw = try write("IMG_9.CR2", "raw")
        copy([raw], to: destination)
        #expect(try contents(archive)["Island_006.CR2"] == Data("raw".utf8))
    }

    @Test func photosOfTheSameNewNameGetANumber() throws {
        let photos = try (1...3).map { try write("IMG_\($0).CR2", "photo \($0)") }
        let destination = try rename("Island")
        copy(photos, to: destination)
        #expect(try contents(archive) == [
            "Island.CR2": "photo 1", "Island-2.CR2": "photo 2", "Island-3.CR2": "photo 3",
        ].mapValues { Data($0.utf8) })
        #expect(copy(photos, to: destination).map(\.copied) == [0, 0, 0])
    }

    /// `ResultStacker` finds the RAW of such a file by its name.
    @Test func whatWasDevelopedFromARawKeepsItsName() throws {
        let files = try ["IMG_1-DxO_DeepPRIME.dng", "IMG_1.CR2", "IMG_1-DxO_DeepPRIME-Edit.tif", "IMG_1-2.jpg", "IMG_12.CR2"]
            .map { try write($0, $0) }
        copy(files, to: try rename("Island_{seq}"))
        #expect(try contents(archive).mapValues { String(decoding: $0, as: UTF8.self) } == [
            "Island_001.CR2": "IMG_1.CR2", "Island_001-DxO_DeepPRIME.dng": "IMG_1-DxO_DeepPRIME.dng",
            "Island_001-DxO_DeepPRIME-Edit.tif": "IMG_1-DxO_DeepPRIME-Edit.tif",
            "Island_002.jpg": "IMG_1-2.jpg", "Island_003.CR2": "IMG_12.CR2",
        ])
        #expect(PhotoCopier.shots(of: files).flatMap(\.photos).count == files.count)
    }

    /// The RAW goes to the folder of another day, so its result is the first file there.
    @Test func photosBesideAResultAreFoundAgain() throws {
        var destination = try rename("Island_{seq}")
        destination.subfolders = .day
        let old = try write("A/IMG_5.CR2", "old", day: "2016-08-15")
        copy([old], to: destination)
        let raw = try write("A/IMG_1.CR2", "raw")
        let result = try write("A/IMG_1-DxO.dng", "result", day: "2016-08-15")
        #expect(copy([raw, result, old], to: destination).map(\.copied) == [1, 1, 0])
        #expect(try Set(contents(archive).keys) == [
            "2016-08-15/Island_001.CR2", "2016-08-14/Island_001.CR2", "2016-08-15/Island_001-DxO.dng",
        ])
    }

    // MARK: What the catalog knows

    @Test func photosAreKnownByTheirContent() async throws {
        for (index, name) in ["known.jpg", "excluded.jpg", "new.jpg"].enumerated() {
            try makeJPEG(named: name, date: "2016:08:14 10:00:0\(index)")
        }
        let library = root.appending(path: "Bibliothek", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        for name in ["known.jpg", "excluded.jpg"] {
            try FileManager.default.copyItem(
                at: photos.appending(path: name), to: library.appending(path: "2016-" + name))
        }
        _ = try await Importer(catalog: catalog).addFolder(library)
        let rejected = try await assetId(named: "2016-excluded.jpg")
        try await catalog.dbPool.write { db in try Asset.setFlag(db, assetIds: [rejected], flag: .rejected) }
        try await catalog.excludeRejected(assetIds: [rejected])

        // By place all three are new, by content only one is.
        let found = try await ImportCandidates.find([photos], in: catalog)
        #expect(found.files.allSatisfy { $0.state == .new })
        let states = try await found.forCopying(in: catalog, cards: []).files
        #expect(states.map(\.url.lastPathComponent) == ["excluded.jpg", "known.jpg", "new.jpg"])
        #expect(states.map(\.state) == [.excluded, .inCatalog, .new])
        #expect(states.map(\.isSuggested) == [false, false, true])

        // A photo the catalog has only from the card is not safe once the card is emptied.
        let volume = try VolumeInfo(for: photos).uuid
        let fromCard = try await found.forCopying(in: catalog, cards: [volume]).files
        #expect(fromCard.map(\.state) == [.excluded, .new, .new])

        var importer = Importer(catalog: catalog)
        let first = try await importer.addCopies(ofFolder: photos, to: try makeArchive())
        #expect(first.copied == 1 && first.known == 1 && first.excluded == 1 && first.done == 3)
        importer.includesExcluded = true
        let second = try await importer.addCopies(ofFolder: photos, to: try makeArchive())
        #expect(second.copied == 1 && second.known == 2 && second.excluded == 0)
    }

    @Test func aCatalogEntryAloneCannotStandInForACopy() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        let source = photos.appending(path: "a.jpg")
        let library = root.appending(path: "Library", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        let first = library.appending(path: "first.jpg")
        let second = library.appending(path: "second.jpg")
        for url in [first, second] { try FileManager.default.copyItem(at: source, to: url) }
        let importer = Importer(catalog: catalog)
        _ = try await importer.addFolder(library)
        let found = try await ImportCandidates.find([photos], in: catalog)

        let offline = try await found.forCopying(in: catalog, cards: [], volumeRoot: { _ in nil })
        #expect(offline.files.first?.isSuggested == true)
        #expect(offline.files.first?.copyCheck == .offline)
        // One matching file still exists. Later neither catalog path can be read.
        try FileManager.default.removeItem(at: first)
        let match = try await found.forCopying(in: catalog, cards: []).files.first
        #expect(match?.state == .inCatalog && match?.copyCheck == .verified)
        try FileManager.default.removeItem(at: second)
        #expect(try await found.forCopying(in: catalog, cards: []).files.first?.copyCheck == .missing)
        try FileManager.default.createSymbolicLink(at: second, withDestinationURL: source)
        #expect(try await found.forCopying(in: catalog, cards: []).files.first?.copyCheck == .unreadable)
        try FileManager.default.removeItem(at: second)
        #expect(try await found.forCopying(in: catalog, cards: []).files.first?.isSuggested == true)
        _ = try await importer.addFolder(photos)
        let sameFile = try await ImportCandidates.find([photos], in: catalog)
        #expect(try await sameFile.forCopying(in: catalog, cards: []).files.first?.isSuggested == true)
        let result = try await importer.addCopies(ofFolder: photos, to: try makeArchive(.none))
        #expect(result.known == 0 && result.copied == 1 && result.failed == 0)
        #expect(try Data(contentsOf: archive.appending(path: "a.jpg")) == Data(contentsOf: source))
    }

    /// The preview lets the user copy a photo the catalog has, e.g. because that one is damaged.
    @Test func aPhotoChosenByHandIsCopiedAnyway() async throws {
        try makeJPEG(named: "a.jpg", date: "2016:08:14 10:00:00")
        _ = try await Importer(catalog: catalog).addFolder(photos)
        let result = try await Importer(catalog: catalog)
            .addCopies(of: [photos.appending(path: "a.jpg")], to: try makeArchive())
        #expect(result.copied == 1 && result.imported == 1)
        #expect(try await count("asset") == 2)
    }

    @Test func progressTellsCopyingFromReading() {
        var progress = ImportProgress()
        progress.isScanning = false
        progress.discovered = 10
        progress.copied = 4
        progress.copying = 4
        #expect(progress.fraction == 0.4)
        progress.copying = nil
        progress.imported = 4
        progress.known = 6
        progress.stop = .cancelled
        #expect(progress.done == 10)
        #expect(progress.summary.contains(ImportProgress.Stop.cancelled.text))
    }
}
