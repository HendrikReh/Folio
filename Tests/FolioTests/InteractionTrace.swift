import Synchronization
import Testing
@testable import Folio

/// One recorder per invocation, never shared between samples. A subscription
/// can outlive the trial, so only its first delivery supplies milestones.
final class InteractionTrace: Sendable {
    private let marks = Mutex<[InteractionStage: ContinuousClock.Instant]>([:])

    var published: Bool { marks.withLock { $0[.published] != nil } }

    func mark(_ stage: InteractionStage) {
        let now = ContinuousClock.now
        marks.withLock { times in
            if times[stage] == nil { times[stage] = now }
        }
    }

    func measure(_ action: () -> Void) {
        InteractionStage.$record.withValue(mark, operation: action)
    }

    static let detail: [InteractionStage] = [.detailRead, .detailFetched, .detailPublished]
    static let hit = detail + [.loading, .cacheRead, .cacheReady]
    static let miss = hit + [.decoding, .decoded]
    static let grid: [InteractionStage] = [.invalidated, .reading, .fetched, .indexing, .indexed, .published]
    static let write: [InteractionStage] = [.enqueued, .dequeued, .writing, .changed]
    static let rating = write + [.committed] + grid

    /// Keep a whole row for each response, including the first use. Never
    /// estimate the slowest response by adding independent percentiles.
    func durations(from start: ContinuousClock.Instant, to end: ContinuousClock.Instant,
                   through stages: [InteractionStage]) throws -> [Duration] {
        let captured = marks.withLock { $0 }
        let instants = try stages.map { stage in try #require(captured[stage], "Missing milestone \(stage)") }
        let boundaries = [start] + instants + [end]
        return try zip(boundaries, boundaries.dropFirst()).map { earlier, later in
            try #require(earlier <= later, "Out-of-order milestones")
            return later - earlier
        }
    }

    func report(_ name: String, trial: Int, from start: ContinuousClock.Instant, to end: ContinuousClock.Instant,
                through stages: [InteractionStage]) throws {
        // A running import observation can display the committed rating before
        // the writer resumes. Never wait for or splice in its later refresh.
        let observed = stages == Self.rating && !published
        let path = observed ? Self.write : stages
        let values = try durations(from: start, to: end, through: path)
        let labels = path.map(\.rawValue) + [observed ? "observed" : "visible"]
        let fields = zip(labels, values).map { label, duration in
            "\(label)=\(duration / .milliseconds(1))"
        }
        print("trace \(name) \(trial) ms \(fields.joined(separator: " "))")
    }
}
