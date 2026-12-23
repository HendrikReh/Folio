import FolioCore
import Foundation
import Testing

@testable import FolioRender

/// When the pipeline builds a colour table and when it takes one it still has.
@Suite struct ColorTableTests {
    /// A table that was kept lies at the same place in memory, a new one does not.
    private func place(_ table: Data) -> UnsafeRawPointer? { table.withUnsafeBytes { $0.baseAddress } }

    /// A photo with its own contrast and eight masks, each with a contrast of its own.
    @Test func aPhotoWithEightMasksKeepsAllItsTables() {
        let cache = CubeCache()
        let grades = (1...9).map { ColorGrade(contrast: Double($0), saturation: 0) }
        let first = grades.map { cache.data(for: $0, dimension: 64) }
        let second = grades.map { cache.data(for: $0, dimension: 64) }
        #expect(first.map(place) == second.map(place))
    }

    /// Every step of a slider makes a new table. The other masks' tables are used in every
    /// step too, so they stay, although there is room for only five.
    @Test func draggingASliderKeepsTheTablesOfTheOtherMasks() {
        let cache = TableCache<Int>(byteLimit: 50)
        var built: [Int] = []
        func use(_ key: Int) {
            let table = cache.table(for: key) {
                built.append(key)
                return Data(repeating: UInt8(key), count: 10)
            }
            #expect(table == Data(repeating: UInt8(key), count: 10))
        }
        for step in 100..<200 { for key in [1, 2, 3, step] { use(key) } }
        #expect(built == [1, 2, 3] + Array(100..<200))
        // The steps used last are still there, the older ones have made room.
        use(198)
        #expect(built.last == 199)
        use(197)
        #expect(built.last == 197)
    }

    /// A single table over the limit is kept, or every render would build it again.
    @Test func aTableOverTheLimitIsKeptUntilTheNextOne() {
        let cache = TableCache<Int>(byteLimit: 5)
        var built: [Int] = []
        for key in [1, 1, 2, 2, 1] {
            _ = cache.table(for: key) {
                built.append(key)
                return Data(count: 10)
            }
        }
        #expect(built == [1, 2, 1])
    }
}
