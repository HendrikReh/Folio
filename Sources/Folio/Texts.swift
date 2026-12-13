import FolioCatalog
import FolioCore

/// Texts that are needed in more than one place.
enum Texts {
    static func photoCount(_ count: Int) -> String {
        L10n.text(
            count == 1 ? "1 Foto" : "\(count) Fotos",
            en: count == 1 ? "1 photo" : "\(count) photos"
        )
    }

    static func photoCount(_ count: Int, of total: Int) -> String {
        L10n.text("\(count) von \(total) Fotos", en: "\(count) of \(total) photos")
    }

    /// E.g. „5 Dateien in 2 Gruppen mit gleichem Inhalt“.
    static func duplicateGroups(files: Int, groups: Int) -> String {
        L10n.text(
            groups == 1
                ? "\(files) Dateien mit gleichem Inhalt"
                : "\(files) Dateien in \(groups) Gruppen mit gleichem Inhalt",
            en: groups == 1
                ? "\(files) files with the same content"
                : "\(files) files in \(groups) groups with the same content"
        )
    }

    static func starCount(_ count: Int) -> String {
        L10n.text(
            count == 1 ? "1 Stern" : "\(count) Sterne",
            en: count == 1 ? "1 star" : "\(count) stars"
        )
    }

    static func title(for flag: PhotoFlag) -> String {
        switch flag {
        case .picked: L10n.text("Ausgewählt", en: "Picked")
        case .rejected: L10n.text("Abgelehnt", en: "Rejected")
        case .unflagged: L10n.text("Ohne Markierung", en: "Unflagged")
        }
    }
}
