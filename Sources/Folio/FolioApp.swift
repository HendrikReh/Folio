import AppKit
import FolioCatalog
import FolioCore
import SwiftUI

@main
struct FolioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        // Texts are read when a view is built. Reading the language here rebuilds the
        // menus when it changes, and the id below does the same for the window's views.
        let language = model.language

        WindowGroup("Folio") {
            ContentView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 600)
                .id(language)
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button(L10n.text("Ordner hinzufügen …", en: "Add Folder …")) { model.chooseFolderToImport() }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                    .disabled(model.isImporting)
            }
            // No key equivalents here: the keys in brackets are handled by the grid
            // and the loupe, see PhotoCommand.ratingCommand.
            CommandMenu(L10n.text("Foto", en: "Photo")) {
                Button(L10n.text("Lupe (E)", en: "Loupe (E)")) { model.perform(.showLoupe) }
                    .disabled(model.items.isEmpty || model.viewMode == .loupe)
                Button(L10n.text("Raster (G)", en: "Grid (G)")) { model.perform(.showGrid) }
                    .disabled(model.viewMode == .grid)
                Divider()
                Group {
                    Button(L10n.text("Keine Bewertung (0)", en: "No Rating (0)")) { model.perform(.rate(0)) }
                    ForEach(1...5, id: \.self) { stars in
                        Button("\(String(repeating: "★", count: stars)) (\(stars))") {
                            model.perform(.rate(stars))
                        }
                    }
                    Divider()
                    Button(L10n.text("Als ausgewählt markieren (P)", en: "Flag as Picked (P)")) { model.perform(.flag(.picked)) }
                    Button(L10n.text("Als abgelehnt markieren (X)", en: "Flag as Rejected (X)")) { model.perform(.flag(.rejected)) }
                    Button(L10n.text("Markierung entfernen (U)", en: "Remove Flag (U)")) { model.perform(.flag(.unflagged)) }
                }
                .disabled(!model.canRate)
            }
        }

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
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
