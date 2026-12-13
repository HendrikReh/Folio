import AppKit
import FolioCatalog
import SwiftUI

@main
struct FolioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("Folio") {
            ContentView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 600)
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button("Ordner hinzufügen …") { model.chooseFolderToImport() }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                    .disabled(model.isImporting)
            }
            // No key equivalents here: the keys in brackets are handled by the grid
            // and the loupe, see PhotoCommand.ratingCommand.
            CommandMenu("Foto") {
                Button("Lupe (E)") { model.perform(.showLoupe) }
                    .disabled(model.items.isEmpty || model.viewMode == .loupe)
                Button("Raster (G)") { model.perform(.showGrid) }
                    .disabled(model.viewMode == .grid)
                Divider()
                Group {
                    Button("Keine Bewertung (0)") { model.perform(.rate(0)) }
                    ForEach(1...5, id: \.self) { stars in
                        Button("\(String(repeating: "★", count: stars)) (\(stars))") {
                            model.perform(.rate(stars))
                        }
                    }
                    Divider()
                    Button("Als ausgewählt markieren (P)") { model.perform(.flag(.picked)) }
                    Button("Als abgelehnt markieren (X)") { model.perform(.flag(.rejected)) }
                    Button("Markierung entfernen (U)") { model.perform(.flag(.unflagged)) }
                }
                .disabled(!model.canRate)
            }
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
