import Dispatch
import Foundation
import Synchronization

/// Runs picture work that blocks (decoding, rendering, encoding) on dispatch threads
/// instead of the threads of Swift's task pool, and no more than `limit` pieces at once.
///
/// The task pool has one thread per core and never grows. A RAW render blocks its
/// thread while the system's RAW decoder hands part of the job to a dispatch queue and
/// waits for it. Once every thread of the pool is held by such a render and more work
/// is waiting for the pool, macOS gives that queue no thread any more, and all of them
/// wait for good: 28 RAW renders started as plain tasks never finish. Work started
/// here suspends its task, which frees the pool's thread, and blocks a dispatch thread
/// instead, of which the system makes more as they block. `Task.detached` does not
/// help: a detached task runs on the same pool.
///
/// Dispatch has a ceiling too: past about 64 blocked threads it starts no more, and
/// the decoder's queue waits for good once again. The test suite got there with 70
/// renders running at once, so work beyond `limit` waits here, without holding a
/// thread, until a piece before it is done. The callers still decide how much they
/// start; the app's own runs stay below the limit, so the loupe does not queue behind
/// them.
public enum PictureWork {
    /// How many pieces of work run at once. Each RAW render holds one dispatch thread
    /// and the decoder one more of its own, which leaves room below dispatch's ceiling
    /// for the work they wait for; more at once would not be faster on any Mac.
    public static let limit = 16

    /// How many photos a run in the background works on at once. Each can take 200 MB
    /// and more, and the loupe needs room beside it.
    public static let backgroundLimit = min(4, max(2, ProcessInfo.processInfo.activeProcessorCount / 2))

    /// How many files an import reads at once. With most of them it is done quickly, and
    /// four cores stay free for the loupe. Pictures it has to decode go by `backgroundLimit`.
    public static let readLimit = min(10, max(backgroundLimit, ProcessInfo.processInfo.activeProcessorCount - 4))

    private static let gate = Gate(limit: limit)

    public static func run<T: Sendable>(
        qos: DispatchQoS.QoSClass = .utility, _ work: @escaping @Sendable () -> T
    ) async -> T {
        await gate.enter()
        let result = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: qos).async { continuation.resume(returning: work()) }
        }
        gate.leave()
        return result
    }

    public static func run<T: Sendable>(
        qos: DispatchQoS.QoSClass = .utility, _ work: @escaping @Sendable () throws -> T
    ) async throws -> T {
        await gate.enter()
        let result = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: qos).async { continuation.resume(returning: Result { try work() }) }
        }
        gate.leave()
        return try result.get()
    }

    /// Like `run`, for a picture that may not be wanted any more when its turn comes,
    /// such as the thumbnail of a cell that has scrolled away. Nil without doing the
    /// work if the task was cancelled before it began.
    public static func runUnlessCancelled<T: Sendable>(
        qos: DispatchQoS.QoSClass = .utility, _ work: @escaping @Sendable () -> T
    ) async -> T? {
        guard !Task.isCancelled else { return nil }
        await gate.enter()
        defer { gate.leave() }
        guard !Task.isCancelled else { return nil }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: qos).async { continuation.resume(returning: work()) }
        }
    }

    /// Runs `work` on every item, at most `limit` at once. `finished` gets each result
    /// with the index of its item as soon as it is there, one after another and not in
    /// the order of the items. Once the task is cancelled no more items are started:
    /// those under way are finished and reported, and if any were left out this throws
    /// `CancellationError`.
    public static func forEach<Item: Sendable, T: Sendable>(
        _ items: [Item], limit: Int = backgroundLimit, qos: DispatchQoS.QoSClass = .utility,
        _ work: @escaping @Sendable (Item) -> T, finished: (Int, T) -> Void
    ) async throws {
        let started = await withTaskGroup(of: (Int, T).self) { group in
            var next = 0
            func addNext() {
                guard next < items.count, !Task.isCancelled else { return }
                let (index, item) = (next, items[next])
                next += 1
                group.addTask { (index, await run(qos: qos) { work(item) }) }
            }
            for _ in 0..<max(1, limit) { addNext() }
            for await (index, result) in group {
                finished(index, result)
                addNext()
            }
            return next
        }
        if started < items.count { throw CancellationError() }
    }

    /// Like `forEach`, but gives back all results at once, in the order of the items.
    public static func map<Item: Sendable, T: Sendable>(
        _ items: [Item], limit: Int = backgroundLimit, qos: DispatchQoS.QoSClass = .utility,
        _ work: @escaping @Sendable (Item) -> T
    ) async throws -> [T] {
        var results = [T?](repeating: nil, count: items.count)
        try await forEach(items, limit: limit, qos: qos, work) { index, result in results[index] = result }
        return results.compactMap { $0 }
    }

    /// Lets `limit` callers through and the others wait in turn, suspended rather than
    /// blocked, so waiting costs no thread.
    public final class Gate: Sendable {
        private struct State {
            var running = 0
            var waiting: [CheckedContinuation<Void, Never>] = []
        }

        private let limit: Int
        private let state = Mutex(State())

        public init(limit: Int) { self.limit = limit }

        public func enter() async {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                let admitted = state.withLock { state in
                    guard state.running < limit else {
                        state.waiting.append(continuation)
                        return false
                    }
                    state.running += 1
                    return true
                }
                if admitted { continuation.resume() }
            }
        }

        /// Hands the place over to the caller that has waited longest, if there is one.
        public func leave() {
            let next = state.withLock { state -> CheckedContinuation<Void, Never>? in
                guard !state.waiting.isEmpty else {
                    state.running -= 1
                    return nil
                }
                return state.waiting.removeFirst()
            }
            next?.resume()
        }
    }
}
