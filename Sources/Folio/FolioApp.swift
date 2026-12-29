import AppKit
import FolioCore
import FolioImport
import SwiftUI

@main
struct FolioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        // Texts are read when a view is built. A new language gives the menus and the
        // window's views a new id, so that they are built again.
        let language = model.language

        Window("Folio", id: "library") {
            ContentView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 600)
                .id(language)
        }
        .windowToolbarStyle(.unified)
        .commands { MenuCommands(model: model, language: language) }

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

/// Makes the app a regular foreground app when started via `swift run` or Xcode.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        Task.detached(priority: .background) { LibraryOriginals.removeLeftovers() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    /// Quitting waits for the backup that is due, if the settings ask for one, and for the
    /// new Folio when switching to another catalog.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model = AppModel.current else { return .terminateNow }
        guard !model.isPreparingRestore else { return .terminateCancel }
        model.develop.commit()
        guard model.pendingWrite != nil || model.isBackupDue || model.nextCatalog != nil else { return .terminateNow }
        Task { @MainActor in
            await model.pendingWrite?.value
            if model.isBackupDue { await model.backUpBeforeQuitting() }
            NSApp.reply(toApplicationShouldTerminate: await model.relaunchForNextCatalog())
        }
        return .terminateLater
    }

    /// A catalog or photos opened in the Finder or by another app. At launch this may come
    /// before the window.
    func application(_ application: NSApplication, open urls: [URL]) {
        AppModel.current?.open(urls)
    }
}
