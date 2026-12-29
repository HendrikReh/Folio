import Foundation
import Testing

@testable import FolioCore

@Suite struct ExifDateTests {
    @Test func parsesLocalTimeWithFallbackZone() throws {
        let zone = try #require(TimeZone(identifier: "Europe/Berlin"))
        let date = try #require(ExifDate.parse("2016:08:14 17:32:05", fallbackZone: zone))

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        #expect(parts.year == 2016)
        #expect(parts.month == 8)
        #expect(parts.hour == 17)
        #expect(parts.second == 5)
    }

    @Test func appliesOffsetWhenPresent() throws {
        let date = try #require(ExifDate.parse("2016:08:14 17:32:05", offset: "+02:00"))
        #expect(date == ISO8601DateFormatter().date(from: "2016-08-14T15:32:05Z"))
    }

    @Test(arguments: ["", "0000:00:00 00:00:00", "kaputt"])
    func rejectsInvalidInput(_ text: String) {
        #expect(ExifDate.parse(text) == nil)
    }

    @Test func previewPathsAreFannedOut() {
        let store = PreviewStore(root: URL(filePath: "/tmp/previews"))
        let url = store.thumbnailURL(for: "ABCDEF12-0000-0000-0000-000000000000")
        #expect(url.path == "/tmp/previews/thumb/ab/cd/abcdef12-0000-0000-0000-000000000000.heic")
    }

    @Test func recognisesCameraFormats() {
        #expect(SupportedFormats.isRaw(URL(filePath: "/x/IMG_0001.CR2")))
        #expect(SupportedFormats.isRaw(URL(filePath: "/x/DSC01234.ARW")))
        #expect(SupportedFormats.isSupported(URL(filePath: "/x/a.jpg")))
        #expect(!SupportedFormats.isSupported(URL(filePath: "/x/notes.txt")))
    }

    @Test func theDayIsTheOneOfTheCamera() {
        #expect(ExifDate.day("2016:08:14 23:59:59") == "2016-08-14")
        #expect(ExifDate.day("2016-08-14T00:00:01+09:00") == "2016-08-14")
        #expect(ExifDate.day("0000:00:00 00:00:00") == nil)
        #expect(ExifDate.day("2016:13:01 10:00:00") == nil)
        #expect(ExifDate.day("    :  :     :  :  ") == nil)
    }

    @Test func theTimeIsTheOneOfTheCamera() {
        #expect(ExifDate.time("2016:08:14 07:05:09") == "070509")
        #expect(ExifDate.time("2016-08-14T23:59:59.123+09:00") == "235959")
        #expect(ExifDate.time("2016:08:14") == nil && ExifDate.time("2016:08:14 25:00:00") == nil)
    }
}
