import Foundation
import Synchronization
import Testing

@testable import FolioCore

/// One at a time: they share the 16 places. A test that waits until it has all of them
/// would otherwise block one that holds a place and waits for another.
@Suite(.serialized) struct PictureWorkTests {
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

    @Test func forEachReportsEveryItemOnceAndKeepsToItsLimit() async throws {
        let items = Array(100..<130)
        let counter = Counter()
        var reported: [Int: Int] = [:]
        try await PictureWork.forEach(items, limit: 3) { item in
            counter.begin()
            Thread.sleep(forTimeInterval: 0.02)
            counter.end()
            return item * 2
        } finished: { index, result in
            #expect(reported[index] == nil)
            reported[index] = result
        }
        #expect(reported == Dictionary(uniqueKeysWithValues: items.enumerated().map { ($0.offset, $0.element * 2) }))
        #expect(counter.most <= 3)
    }

    /// Each of the two waits for the other, so one after another they never finish.
    @Test func forEachWorksOnSeveralItemsAtOnce() async throws {
        let arrived = [DispatchSemaphore(value: 0), DispatchSemaphore(value: 0)]
        var met: [Bool] = []
        try await PictureWork.forEach([0, 1], limit: 2) { item in
            arrived[item].signal()
            return arrived[1 - item].wait(timeout: .now() + 30) == .success
        } finished: { _, result in
            met.append(result)
        }
        #expect(met == [true, true])
    }

    @Test func forEachStartsNothingMoreOnceCancelled() async {
        let task = Task {
            var reported: [Int] = []
            await #expect(throws: CancellationError.self) {
                try await PictureWork.forEach(Array(0..<20), limit: 2) { $0 } finished: { index, _ in
                    reported.append(index)
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            }
            return reported
        }
        // The two that were under way are still reported.
        #expect(await task.value.sorted() == [0, 1])
    }

    @Test func mapKeepsTheOrderOfTheItems() async throws {
        let items = Array(0..<12)
        let results = try await PictureWork.map(items, limit: 4) { item in
            // The first ones take longest.
            Thread.sleep(forTimeInterval: Double(12 - item) * 0.003)
            return "\(item)"
        }
        #expect(results == items.map(String.init))
    }

    @Test func mapThrowsWhenItemsWereLeftOut() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await PictureWork.map([1, 2, 3]) { $0 }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test func forEachWithoutItemsDoesNothing() async throws {
        try await PictureWork.forEach([Int](), limit: 2) { $0 } finished: { _, _ in Issue.record("nothing to report") }
    }

    /// Every place is taken when the work is asked for, and it is cancelled before one
    /// is free.
    @Test func workCancelledWhileItWaitsIsNotDone() async throws {
        let running = Mutex(0)
        let release = DispatchSemaphore(value: 0)
        let blockers = (0..<PictureWork.limit).map { _ in
            Task {
                await PictureWork.run {
                    running.withLock { $0 += 1 }
                    release.wait()
                }
            }
        }
        while running.withLock({ $0 }) < PictureWork.limit { try await Task.sleep(for: .milliseconds(5)) }

        let done = Mutex(false)
        let waiting = Task { await PictureWork.runUnlessCancelled { done.withLock { $0 = true } } }
        try await Task.sleep(for: .milliseconds(20))
        waiting.cancel()
        for _ in blockers { release.signal() }

        #expect(await waiting.value == nil)
        #expect(!done.withLock { $0 })
        for blocker in blockers { await blocker.value }
        // Its place is free again, and work that is still wanted is done.
        #expect(await PictureWork.runUnlessCancelled { 7 } == 7)
    }

    @Test(.timeLimit(.minutes(1)))
    func cancelledLoupeLeavesTheQueueAndBatchGetsTheNextTurn() async throws {
        let gate = PictureWork.Gate(limit: 1)
        let order = Mutex<[Int]>([])
        await gate.enter()
        let batch = Task {
            await gate.enter()
            order.withLock { $0.append(2) }
            gate.leave()
        }
        func request(_ id: Int) -> Task<Int?, Never> {
            Task {
                await gate.runForLoupe {
                    order.withLock { $0.append(id) }
                    return id
                }
            }
        }
        func queued(_ count: Int) async throws {
            while gate.waitingCount != count { try await Task.sleep(for: .milliseconds(1)) }
        }
        try await queued(1)
        let stale = request(0)
        try await queued(2)
        stale.cancel()
        // It must finish while we still hold the only permit.
        try await queued(1)
        #expect(await stale.value == nil)
        let current = request(1)
        try await queued(2)
        let another = request(3)
        try await queued(3)
        gate.leave()
        await batch.value
        #expect(await current.value == 1)
        #expect(await another.value == 3)
        #expect(order.withLock { $0 } == [1, 2, 3])
        #expect(gate.waitingCount == 0)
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
