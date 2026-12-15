import AppKit
import FolioCore

/// The About dialog: the system's own panel with the version, the copyright and, in an
/// app bundle that names it, the commit it was built from.
@MainActor
enum AboutPanel {
    static func show() {
        let commit = Bundle.main.object(forInfoDictionaryKey: AppInfo.commitKey) as? String
        let centred = NSMutableParagraphStyle()
        centred.alignment = .center
        let credits = NSAttributedString(
            string: AppInfo.summary,
            attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: centred,
            ])
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: AppInfo.name,
            .applicationVersion: AppInfo.version,
            // Stands in brackets behind the version; empty, there are no brackets.
            .version: commit ?? "",
            .credits: credits,
            // AppKit has no constant for this key.
            NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): AppInfo.copyright,
        ])
        NSApp.activate()
    }
}
