import FolioCore
import Foundation
import Testing

@testable import FolioImport

@Suite struct NamePatternTests {
    private func name(_ text: String, _ number: Int = 7, start: Int = 1, digits: Int = 4) -> String {
        NamePattern(text, start: start, digits: digits)
            .names(for: "IMG_1", day: "2019-09-29", time: "173205").stem(number)
    }

    @Test func placeholdersAreFilledIn() {
        #expect(name("{date}_{time} Island {name}", 1) == "2019-09-29_173205 Island IMG_1")
        #expect(name("Island_{seq}") == "Island_0007")
        #expect(name("Island_{seq}", digits: 2) == "Island_07")
        #expect(name("Island_{seq}", 12_345, digits: 2) == "Island_12345")
        #expect(name("{seq}-{date}-{seq}", digits: 1) == "7-2019-09-29-7")
        // Without a number in the pattern a second photo of the name gets one.
        #expect(name("Island", 1) == "Island" && name("Island", 2) == "Island-2")
    }

    @Test func aNameIsAlwaysOneThatAFileCanHave() {
        #expect(name("../{date}/a:b", 1) == "-2019-09-29-a-b")
        #expect(name("...", 1) == "IMG_1" && name("  ", 1) == "IMG_1")
        // The photo brings its own extension.
        #expect(name("Island {seq}.jpg") == "Island 0007" && name("{name}.CR2", 1) == "IMG_1")
        #expect(name("v1.5 {name}", 1) == "v1.5 IMG_1")
        // What is filled in is not a pattern again.
        #expect(NamePattern("{name}").names(for: "{seq}{date}", day: "d", time: "t").stem(1) == "{seq}{date}")
    }

    @Test func aNumberIsFoundInTheNameAgain() {
        func number(_ text: String, in key: String, digits: Int = 4) -> Int? {
            NamePattern(text, digits: digits).names(for: "IMG_1", day: "2019-09-29", time: "173205").number(in: key)
        }
        #expect(number("Island_{seq}", in: "island_0012") == 12)
        #expect(number("Island_{seq}", in: "island_12345") == 12_345)
        #expect(number("Island_{seq}", in: "island_12") == nil && number("Island_{seq}", in: "island_") == nil)
        #expect(number("Island_{seq}", in: "island_0012-2") == nil)
        #expect(number("Island_{seq}", in: "island_99999999999999999999") == nil)
        #expect(number("{seq}{date}", in: "00032019-09-29") == 3)
        #expect(number("{seq}_{seq}", in: "0003_0003") == 3 && number("{seq}_{seq}", in: "0003_0004") == nil)
        #expect(number("Island", in: "island") == 1 && number("Island", in: "island-3") == 3)
        #expect(number("Island", in: "island-1") == nil && number("Island", in: "islands") == nil)
    }

    @Test func theHighestNumberCountsOnEveryDay() {
        func highest(_ text: String, _ keys: [String], digits: Int = 3) -> Int? {
            NamePattern(text, digits: digits).names(for: "IMG_1", day: "2019-09-29", time: "173205").highest(in: keys)
        }
        #expect(highest("{date}_{time} a.b ({seq})", ["2018-01-02_000000 a.b (012)", "2019-09-29_173205 a.b (003)"]) == 12)
        #expect(highest("{date}_{time} a.b ({seq})", ["2018-01-02_000000 axb (012)", "a.b (012)", "x"]) == nil)
        #expect(highest("{seq}{date}", ["0122018-01-02"]) == 12)
        #expect(highest("{seq}-{seq}", ["012-012", "013-014"]) == 12)
        #expect(highest("{NAME}_{seq}", []) == nil && highest("Island {seq}", ["island 0", "island 000"]) == 0)
        #expect(highest("{name}_{seq}", ["img_1_007", "img_2_009", "img_4711"]) == 7)
        #expect(highest("Island", ["island", "island-4", "2018-01-02"]) == 4)
    }

    @Test func unknownPlaceholdersAreReported() throws {
        #expect(NamePattern("{date}_{name}_{time}_{seq}").problem == nil && NamePattern("a}b{").problem == nil)
        #expect(try #require(NamePattern("{name}_{rating}").problem).contains("{rating}"))
        #expect(try #require(NamePattern("{Name}").problem).contains("{Name}"))
        #expect(NamePattern("{{name}").problem == nil)
    }

    @Test func aStoredPatternStaysReadable() throws {
        let pattern = NamePattern("Island_{seq}", start: 20, digits: 3)
        #expect(try JSONDecoder().decode(NamePattern.self, from: JSONEncoder().encode(pattern)) == pattern)
        let old = try JSONDecoder().decode(NamePattern.self, from: Data(#"{"text":"{name}"}"#.utf8))
        #expect(old.start == 1 && old.digits == 4 && old.keepsNames)
        let odd = try JSONDecoder().decode(NamePattern.self, from: Data(#"{"start":-5,"digits":99}"#.utf8))
        #expect(odd.start == 0 && odd.digits == 6)
    }
}
