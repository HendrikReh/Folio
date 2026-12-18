/// What Folio says about itself. The version stands here and not in an Info.plist,
/// because `swift run` starts the app without a bundle.
public enum AppInfo {
    public static let name = "Folio"
    /// The last release. A test compares it with the changelog and the README.
    public static let version = "0.10.0"
    public static let copyright = "© 2026 Hendrik Reh"

    /// The key in a bundle's Info.plist that names the commit it was built from.
    public static let commitKey = "FolioCommit"

    /// One line about what Folio is, for the About dialog.
    public static var summary: String {
        L10n.text("Native Fotoverwaltung für macOS", en: "A native photo manager for macOS")
    }
}
