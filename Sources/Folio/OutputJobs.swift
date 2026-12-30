import FolioCore
import FolioImport
import Foundation
import Observation

/// Export, smart previews and thumbnails: one of them at a time, with a note that
/// follows it.
@MainActor @Observable
final class OutputJob {
    var note: OutputNote?
    private(set) var running = false
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var paused = false
    @ObservationIgnored private var generation = 0

    /// Runs `work` and shows what it returns. While it runs, the note says `text`, then
    /// what `work` reports. An error becomes the note, a cancelled job leaves `cancelled`.
    /// `finished` is called after each of these ends. Does nothing while a job runs.
    func start(
        _ text: String, cancelled: OutputNote, finished: @escaping @MainActor () -> Void = {},
        work: @escaping @Sendable (_ report: @escaping @Sendable (String) -> Void) async throws -> OutputNote
    ) {
        guard !paused, !running else { return }
        generation += 1
        let id = generation
        running = true
        note = OutputNote(text: text, isRunning: true)
        task = Task { [weak self] in
            let end: OutputNote
            do {
                end = try await work { text in
                    Task { @MainActor in
                        guard let self, self.running, self.generation == id else { return }
                        self.note = OutputNote(text: text, isRunning: true)
                    }
                }
            } catch is CancellationError {
                end = cancelled
            } catch {
                end = OutputNote(text: error.localizedDescription, isProblem: true)
            }
            self?.running = false
            self?.note = end
            finished()
        }
    }

    func pause() {
        paused = true
        cancel()
    }

    func resume() { paused = false }

    func cancel() {
        task?.cancel()
    }
}

/// An enqueue during a write requests one follow-up pass. Finishing a batch
/// never restarts the writer. Errors get one retry, then wait for user action,
/// a new change or a volume mount.
@MainActor @Observable
final class SidecarJob {
    private(set) var enabled = false
    private(set) var pending = 0
    private(set) var note: OutputNote?
    @ObservationIgnored private var revision: Int64?
    @ObservationIgnored private var debounce: Task<Void, Never>?
    private var writer: Task<Void, Never>?
    private var paused = false
    var writing: Bool { writer != nil }

    /// The catalog queue is durable. Finish the current batch, then make one
    /// last pass for writes whose observation or debounce has not fired yet.
    func finish() async {
        paused = true
        debounce?.cancel()
        await writer?.value
        do { _ = try await run?() }
        catch { report(error) }
    }

    func resume() {
        paused = false
        schedule()
    }
    @ObservationIgnored private var again = false
    @ObservationIgnored var run: (@Sendable () async throws -> SidecarWriteResult)?

    func update(enabled: Bool, pending: Int, revision: Int64) {
        let changed = self.enabled != enabled || self.revision != revision
        self.enabled = enabled
        self.pending = pending
        self.revision = revision
        if !enabled || pending == 0 {
            debounce?.cancel()
            again = false
            note = nil
        } else if changed {
            schedule()
        }
    }

    func report(_ error: Error) {
        note = OutputNote(text: error.localizedDescription, isProblem: true)
    }

    func schedule(after delay: Duration = .seconds(2), retry: Bool = true) {
        guard !paused, enabled, pending > 0 else { return }
        guard writer == nil else { again = true; return }
        debounce?.cancel()
        debounce = Task { [weak self] in
            do { try await Task.sleep(for: delay) } catch { return }
            guard !Task.isCancelled else { return }
            self?.start(retry: retry)
        }
    }

    private func start(retry: Bool) {
        guard let run, enabled, pending > 0 else { return }
        note = OutputNote(text: L10n.text("Schreibe Sidecars …", en: "Writing sidecars …"), isRunning: true)
        writer = Task { [weak self] in
            var failure: OutputNote?
            var shouldRetry = false
            do {
                let result = try await run()
                if result.failed + result.offline > 0 {
                    failure = OutputNote(text: result.summary, isProblem: true, details: result.failures)
                    shouldRetry = result.failed > 0
                }
            } catch {
                failure = OutputNote(text: error.localizedDescription, isProblem: true)
                shouldRetry = true
            }
            guard let self else { return }
            self.writer = nil
            self.note = self.enabled && self.pending > 0 ? failure : nil
            if self.again {
                self.again = false
                self.schedule()
            } else if retry && shouldRetry {
                self.schedule(after: .seconds(5), retry: false)
            }
        }
    }
}
