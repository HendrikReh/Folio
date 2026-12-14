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

    /// The name of a level of the preview cache, as a plural.
    static func title(for level: PreviewLevel) -> String {
        switch level {
        case .thumbnail: L10n.text("Miniaturen", en: "Thumbnails")
        case .standard: L10n.text("Standard-Vorschauen", en: "Standard previews")
        case .full: L10n.text("1:1-Vorschauen", en: "1:1 previews")
        }
    }

    static func dayCount(_ count: Int) -> String {
        L10n.text(
            count == 1 ? "1 Tag" : "\(count) Tage",
            en: count == 1 ? "1 day" : "\(count) days"
        )
    }

    static func title(for flag: PhotoFlag) -> String {
        switch flag {
        case .picked: L10n.text("Ausgewählt", en: "Picked")
        case .rejected: L10n.text("Abgelehnt", en: "Rejected")
        case .unflagged: L10n.text("Ohne Markierung", en: "Unflagged")
        }
    }

    /// E.g. „1.204 Dateien · 812 MB“.
    static func usage(_ usage: PreviewStore.Usage) -> String {
        let count = usage.fileCount.formatted(.number.locale(L10n.locale))
        let files = L10n.text(
            usage.fileCount == 1 ? "1 Datei" : "\(count) Dateien",
            en: usage.fileCount == 1 ? "1 file" : "\(count) files"
        )
        let size = usage.bytes.formatted(.byteCount(style: .file).locale(L10n.locale))
        return "\(files) · \(size)"
    }
}
