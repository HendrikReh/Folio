import FolioCatalog

/// One chain per session for saves, library commands and their inverses.
/// The main actor orders submissions. GRDB runs transactions on its writer.
@MainActor
final class CatalogWrites {
    private(set) var pending: Task<Void, Never>?

    func enqueue(
        _ write: @escaping @MainActor () async throws -> Void,
        onError: @escaping @MainActor (any Error) -> Void
    ) {
        let previous = pending
        pending = Task {
            await previous?.value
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
