import FolioCore
import Foundation
import GRDB

extension Asset {
    /// Resolve within the same transaction as the command that reads or edits
    /// the photo. A name on its own is safe only while it is unique.
    public static func resolve(_ db: Database, nameOrUUID value: String) throws -> Int64 {
        let ids: [Int64]
        if UUID(uuidString: value) != nil {
            ids = try Int64.fetchAll(db, sql: "SELECT id FROM asset WHERE uuid = ? COLLATE NOCASE", arguments: [value])
        } else {
            ids = try Int64.fetchAll(
                db, sql: "SELECT asset.id FROM asset JOIN file ON file.id = asset.fileId WHERE file.name = ? ORDER BY asset.id",
                arguments: [value])
        }
        guard let id = ids.first else { throw LookupError.missing(value) }
        guard ids.count == 1 else {
            let candidates = try AssetFile.fetch(db, assetIds: ids).map {
                "  \($0.uuid)  \($0.volumeUUID)/\($0.relativePath)"
            }
            throw LookupError.ambiguous(value, candidates)
        }
        return id
    }

    private enum LookupError: LocalizedError {
        case missing(String)
        case ambiguous(String, [String])

        var errorDescription: String? {
            switch self {
            case .missing(let value):
                L10n.text("Kein Foto für „\(value)“ gefunden.", en: "No photo found for “\(value)”.")
            case .ambiguous(let value, let candidates):
                L10n.text(
                    "Mehrere Fotos heißen „\(value)“. Bitte die Foto-UUID aus der ersten Spalte angeben.",
                    en: "Several photos are named “\(value)”. Use the asset UUID from the first column.")
                    + "\n" + candidates.joined(separator: "\n")
            }
        }
    }
}
