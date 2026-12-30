import FolioCatalog

/// Opt-in milestones for one measured command. Tasks inherit the callback,
/// but GRDB and detached work need an explicit capture. No catalog data or
/// clocks are collected by the app when the benchmark isn't running.
enum InteractionStage: String, Sendable {
    case enqueued, dequeued, writing, changed, committed
    case invalidated, reading, fetched, indexing, indexed, published
    case selected, detailRead, detailFetched, detailPublished
    case loading, cacheRead, cacheReady, decoding, decoded
    case requested, frame

    @TaskLocal static var record: (@Sendable (InteractionStage) -> Void)?
}

/// One chain per session for saves, library commands and their inverses.
/// The main actor orders submissions. GRDB runs transactions on its writer.
@MainActor
final class CatalogWrites {
    private(set) var pending: Task<Void, Never>?

    func enqueue(
        _ write: @escaping @MainActor () async throws -> Void,
        onError: @escaping @MainActor (any Error) -> Void
    ) {
        InteractionStage.record?(.enqueued)
        let previous = pending
        pending = Task {
            await previous?.value
            InteractionStage.record?(.dequeued)
            do { try await write() }
            catch { onError(error) }
        }
    }

    /// A completion can enqueue another save behind the one we awaited.
    func drain() async {
        while let write = pending {
            await write.value
            if pending == write { pending = nil }
        }
    }

    /// UndoManager needs a synchronous registration. Only a later queued
    /// command reads this value, after the original transaction has finished.
    @MainActor final class Inverse {
        var change: LibraryChange?
    }
}
