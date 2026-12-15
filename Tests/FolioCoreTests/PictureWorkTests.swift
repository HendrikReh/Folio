import Foundation
import Synchronization
import Testing

@testable import FolioCore

@Suite struct PictureWorkTests {
    /// Counts the pieces of work running at the same time.
    private final class Counter: Sendable {
        private let state = Mutex((now: 0, most: 0))

        func begin() { state.withLock { $0.now += 1; $0.most = max($0.most, $0.now) } }
        func end() { state.withLock { $0.now -= 1 } }
        var most: Int { state.withLock { $0.most } }
    }

    /// Three times as much work as may run at once all finishes, and never more than
    /// the limit runs at the same time. Without the limit, 70 RAW renders at once
    /// waited for dispatch threads that macOS no longer started.
    @Test func runsEverythingButNoMoreThanTheLimitAtOnce() async {
        let count = PictureWork.limit * 3
        let counter = Counter()
        let finished = await withTaskGroup(of: Int.self) { group in
            for index in 0..<count {
                group.addTask {
                    await PictureWork.run {
                        counter.begin()
                        Thread.sleep(forTimeInterval: 0.02)
                        counter.end()
                        return index
                    }
                }
            }
            var finished: [Int] = []
            for await index in group { finished.append(index) }
            return finished
        }
        #expect(finished.sorted() == Array(0..<count))
        #expect(counter.most <= PictureWork.limit)
    }

    @Test func passesAnErrorOnAndFreesItsPlace() async throws {
        struct Failure: Error {}
        for _ in 0...PictureWork.limit {
            await #expect(throws: Failure.self) {
                try await PictureWork.run { () throws -> Int in throw Failure() }
            }
        }
        #expect(await PictureWork.run { 7 } == 7)
    }
}
