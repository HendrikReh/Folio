import FolioCatalog
import FolioCore

/// Texts that are needed in more than one place.
enum Texts {
    /// E.g. „2.081“ or “2,081”: grouped as in Folio's language, not as in the Mac's region.
    static func number(_ number: Int) -> String {
        number.formatted(.number.locale(L10n.locale))
    }

    static func photoCount(_ count: Int) -> String {
        L10n.text(
            count == 1 ? "1 Foto" : "\(number(count)) Fotos",
            en: count == 1 ? "1 photo" : "\(number(count)) photos"
        )
    }

    static var addExcluded: String {
        L10n.text("Ausgeschlossene wieder hinzufügen …", en: "Add Excluded Photos Again …")
    }

    static var damagedFiles: String { L10n.text("Beschädigte Dateien", en: "Damaged Files") }

    /// Where a new collection or group of collections goes.
    static func goesInto(group: String) -> String {
        L10n.text("Sie kommt in die Gruppe „\(group)“.", en: "It goes into the group “\(group)”.")
    }

    static func photoCount(_ count: Int, of total: Int) -> String {
        L10n.text("\(position(count, of: total)) Fotos", en: "\(position(count, of: total)) photos")
    }

    /// E.g. „3 von 2.081“.
    static func position(_ position: Int, of total: Int) -> String {
        L10n.text("\(number(position)) von \(number(total))", en: "\(number(position)) of \(number(total))")
    }

    /// E.g. „5 mögliche Duplikate in 2 Gruppen“. Only possible ones: the groups go by the
    /// partial hash, and two files that share it can still differ in the middle.
    static func duplicateGroups(files: Int, groups: Int) -> String {
        L10n.text(
            groups == 1
                ? "\(number(files)) mögliche Duplikate"
                : "\(number(files)) mögliche Duplikate in \(number(groups)) Gruppen",
            en: groups == 1
                ? "\(number(files)) possible duplicates"
                : "\(number(files)) possible duplicates in \(number(groups)) groups"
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

    static func title(forFaces hasFaces: Bool) -> String {
        hasFaces ? L10n.text("Mit Gesichtern", en: "With Faces") : L10n.text("Ohne Gesichter", en: "Without Faces")
    }

    /// E.g. „1.204 Dateien · 812 MB“.
    static func usage(_ usage: PreviewStore.Usage) -> String {
        let count = number(usage.fileCount)
        let files = L10n.text(
            usage.fileCount == 1 ? "1 Datei" : "\(count) Dateien",
            en: usage.fileCount == 1 ? "1 file" : "\(count) files"
        )
        return "\(files) · \(bytes(usage.bytes))"
    }

    /// E.g. „812 MB“.
    static func bytes(_ count: Int64) -> String {
        count.formatted(.byteCount(style: .file).locale(L10n.locale))
    }
}
