import AppKit
import FolioCore
import SwiftUI

/// The About dialog. The system's own panel has no room for a button that copies the
/// details, so this is a panel of Folio's own.
@MainActor
enum AboutPanel {
    private static var panel: NSPanel?

    static func show() {
        let panel = panel ?? makePanel()
        self.panel = panel
        // Made again each time: the language may have changed.
        panel.title = L10n.text("Über Folio", en: "About Folio")
        let content = NSHostingController(rootView: AboutView(info: .current))
        panel.contentViewController = content
        // Without its size the panel would be centred as an empty one.
        panel.setContentSize(content.view.fittingSize)
        if !panel.isVisible { panel.center() }
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private static func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isReleasedWhenClosed = false
        // Stays while a bug report is written in another app.
        panel.hidesOnDeactivate = false
        return panel
    }
}

struct AboutView: View {
    let info: AboutInfo

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 80, height: 80)
                    .accessibilityHidden(true)
                Text(AppInfo.name).font(.title.weight(.semibold))
                Text(AppInfo.summary).foregroundStyle(.secondary)
            }
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 5) {
                ForEach(info.details) { detail in
                    GridRow {
                        Text(detail.title).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                        Text(detail.value).textSelection(.enabled)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Button(L10n.text("Angaben kopieren", en: "Copy Details")) { info.copy(to: .general) }
                .help(L10n.text("Für eine Fehlermeldung", en: "For a bug report"))
            VStack(spacing: 2) {
                Text(AppInfo.copyright)
                Text(AppInfo.license)
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 24)
        .fixedSize()
    }
}
