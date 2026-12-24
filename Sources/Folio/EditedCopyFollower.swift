import Foundation

/// Holds App Nap off while it lives. macOS slows an app down whose windows are covered, as
/// Folio's are by the image editor: on a busy Mac, reading a saved copy took minutes
/// instead of a second. The Mac may still go to sleep.
final class AppNapPause {
    private let activity: NSObjectProtocol

    init(_ reason: String) {
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: reason)
    }

    deinit { ProcessInfo.processInfo.endActivity(activity) }
}

/// Notices when an image editor saves a TIFF Folio made for it: watches the folders these
/// lie in for as long as the catalog has any, and has them looked at.
@MainActor
final class EditedCopyFollower {
    /// Looks at the copies and returns how many were still being written.
    var look: (() async -> Int)?
    private var watcher: FolderWatcher?
    private var next: Task<Void, Never>?
    private var isLooking = false
    /// True if something changed during a look, so another follows.
    private var again = false

    /// Watches these folders from now on, and looks at once: the editor may have saved
    /// while Folio was not running or the volume was away. A watcher that was there goes,
    /// also for the same folders: it may be from before their volume was connected again.
    func watch(_ folders: [URL]) {
        watcher = folders.isEmpty
            ? nil
            : FolderWatcher(paths: folders.map(\.path)) { [weak self] in
                Task { @MainActor in self?.schedule() }
            }
        if !folders.isEmpty { schedule(after: .zero) }
    }

    /// A look that is due already is not put off: in a folder that changes for minutes,
    /// e.g. during an export, it would never come.
    func schedule(after delay: Duration = .seconds(2)) {
        if isLooking { again = true }
        guard next == nil else { return }
        let pause = AppNapPause("Reading a photo an image editor has saved")
        next = Task { [weak self] in
            defer { withExtendedLifetime(pause) {} }
            try? await Task.sleep(for: delay)
            guard let self else { return }
            self.isLooking = true
            let unfinished = await self.look?() ?? 0
            self.isLooking = false
            self.next = nil
            if unfinished > 0 || self.again {
                self.again = false
                self.schedule()
            }
        }
    }
}
