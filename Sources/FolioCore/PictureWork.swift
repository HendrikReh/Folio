import Dispatch

/// Runs picture work that blocks (decoding, rendering, encoding) on dispatch threads
/// instead of the threads of Swift's task pool.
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
/// The callers decide how much runs at once; nothing is limited here.
public enum PictureWork {
    public static func run<T: Sendable>(
        qos: DispatchQoS.QoSClass = .utility, _ work: @escaping @Sendable () -> T
    ) async -> T {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: qos).async { continuation.resume(returning: work()) }
        }
    }

    public static func run<T: Sendable>(
        qos: DispatchQoS.QoSClass = .utility, _ work: @escaping @Sendable () throws -> T
    ) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: qos).async { continuation.resume(with: Result { try work() }) }
        }
    }
}
