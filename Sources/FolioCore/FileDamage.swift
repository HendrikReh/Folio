/// What `OriginalCheck` found wrong with an original. The catalog keeps it with the file,
/// because such a photo looks intact: Folio shows the preview embedded in the RAW, and that
/// often survives.
public enum FileDamage: String, Codable, Sendable, CaseIterable {
    /// The file ends before the data its directories point to.
    case truncated
    /// The file has its full length, but something else stands in the middle of the RAW data.
    case corrupt

    public var title: String {
        switch self {
        case .truncated: L10n.text("Datei unvollständig", en: "File incomplete")
        case .corrupt: L10n.text("RAW-Daten beschädigt", en: "RAW data damaged")
        }
    }
}
