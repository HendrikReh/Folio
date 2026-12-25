import FolioCore
import SwiftUI

/// Every keyboard shortcut in one place. Most of them are single keys that no menu can
/// show as a key equivalent.
struct ShortcutsSheet: View {
    @Environment(\.dismiss) private var dismiss

    private struct Shortcut: Identifiable {
        let keys: String
        let effect: String
        var id: String { keys + effect }
    }

    private struct Section: Identifiable {
        let title: String
        let shortcuts: [Shortcut]
        var id: String { title }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L10n.text("Tastaturkürzel", en: "Keyboard Shortcuts")).font(.title2.weight(.semibold))
            HStack(alignment: .top, spacing: 36) {
                column(Self.left)
                column(Self.right)
            }
            HStack {
                Text(L10n.text("Tasten ohne ⌘ wirken nicht, während du im Suchfeld schreibst.",
                               en: "Keys without ⌘ do nothing while you type in the search field."))
                    .font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button(L10n.text("Fertig", en: "Done")) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 720)
        .onExitCommand { dismiss() }
    }

    private func column(_ sections: [Section]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(sections) { section in
                VStack(alignment: .leading, spacing: 6) {
                    Text(section.title).font(.headline)
                    Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 5) {
                        ForEach(section.shortcuts) { shortcut in
                            GridRow {
                                Text(shortcut.keys)
                                    .fontWeight(.medium)
                                    .frame(width: 104, alignment: .leading)
                                Text(shortcut.effect).foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The keys as the Photo menu has them on this keyboard. Where "[" cannot be typed with
    /// ⌘ alone, macOS takes another key, on a German keyboard "Ö".
    private static func menuKeys(for turn: DevelopSettings.QuarterTurn) -> String {
        let items = NSApp.mainMenu?.items.compactMap(\.submenu).flatMap(\.items) ?? []
        let key = items.first { $0.title == turn.title }?.keyEquivalent ?? ""
        return "⌘" + (key.isEmpty ? String(turn.shortcut.character) : key.uppercased())
    }

    private static var left: [Section] {
        [
            Section(title: L10n.text("Ansichten", en: "Views"), shortcuts: [
                Shortcut(keys: L10n.text("G, Esc", en: "G, Esc"), effect: ViewMode.grid.title),
                Shortcut(keys: L10n.text("E, Return", en: "E, Return"), effect: ViewMode.loupe.title),
                Shortcut(keys: "D", effect: ViewMode.develop.title),
                Shortcut(keys: "M", effect: ViewMode.map.title),
                Shortcut(keys: "S", effect: L10n.text("Stapel aus- und einklappen", en: "Expand and collapse stacks")),
            ]),
            Section(title: L10n.text("Blättern und Zoomen", en: "Browse and zoom"), shortcuts: [
                Shortcut(keys: "← →", effect: L10n.text("Voriges, nächstes Foto", en: "Previous, next photo")),
                Shortcut(keys: L10n.text("Leertaste, Z", en: "Space, Z"),
                         effect: L10n.text("Lupe: eingepasst oder 100 %", en: "Loupe: fitted or 100 %")),
                Shortcut(keys: "+, −", effect: L10n.text("Vergrößern, verkleinern", en: "Zoom in, zoom out")),
                Shortcut(keys: "⌘0", effect: PhotoZoom.fit.title),
            ]),
            Section(title: L10n.text("Entwickeln", en: "Develop"), shortcuts: [
                Shortcut(keys: "R", effect: L10n.text("Freistellen", en: "Crop")),
                Shortcut(keys: L10n.text("M halten", en: "Hold M"), effect: L10n.text("Vorher zeigen", en: "Show Before")),
                Shortcut(keys: "[, ]", effect: L10n.text("Pinsel kleiner, größer", en: "Brush smaller, larger")),
                Shortcut(keys: "⇧⌘C, ⇧⌘V",
                         effect: L10n.text("Einstellungen kopieren, einfügen", en: "Copy, paste settings")),
            ]),
        ]
    }

    private static var right: [Section] {
        [
            Section(title: L10n.text("Bewerten und Beschriften", en: "Rate and describe"), shortcuts: [
                Shortcut(keys: "1 – 5", effect: L10n.text("Sterne", en: "Stars")),
                Shortcut(keys: "0", effect: L10n.text("Sterne entfernen", en: "Remove stars")),
                Shortcut(keys: "P", effect: Texts.title(for: .picked)),
                Shortcut(keys: "X", effect: Texts.title(for: .rejected)),
                Shortcut(keys: "U", effect: L10n.text("Markierung entfernen", en: "Remove flag")),
                Shortcut(keys: L10n.text("Feststelltaste", en: "Caps Lock"),
                         effect: L10n.text("Danach zum nächsten Foto", en: "Then on to the next photo")),
                Shortcut(keys: "K", effect: L10n.text("Stichwörter", en: "Keywords")),
                Shortcut(keys: "T", effect: L10n.text("Titel und Beschreibung", en: "Title and description")),
            ]),
            Section(title: L10n.text("Ordnen und Ausgeben", en: "Organise and output"), shortcuts: [
                Shortcut(keys: "⌘F", effect: L10n.text("Fotos suchen", en: "Find photos")),
                Shortcut(keys: DevelopSettings.QuarterTurn.allCases.map(menuKeys).joined(separator: ", "),
                         effect: L10n.text("Links, rechts drehen", en: "Rotate left, right")),
                Shortcut(keys: "⌘G, ⇧⌘G", effect: L10n.text("Stapeln, Stapel auflösen", en: "Stack, unstack")),
                Shortcut(keys: L10n.text("Entf", en: "Delete"),
                         effect: L10n.text("Aus der Sammlung nehmen", en: "Remove from the collection")),
                Shortcut(keys: "⇧⌘I", effect: L10n.text("Fotos oder Ordner hinzufügen", en: "Add photos or folders")),
                Shortcut(keys: "⇧⌘E", effect: L10n.text("Exportieren", en: "Export")),
                Shortcut(keys: "⌘Z, ⇧⌘Z", effect: L10n.text("Rückgängig, wiederholen", en: "Undo, redo")),
                Shortcut(keys: "?", effect: L10n.text("Diese Übersicht", en: "This list")),
            ]),
        ]
    }
}
