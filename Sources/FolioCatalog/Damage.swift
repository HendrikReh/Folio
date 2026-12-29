import FolioCore
import GRDB

extension FileDamage: DatabaseValueConvertible {}

/// Damaged originals: what `OriginalCheck` found stands in `file.damage`, NULL for a file
/// that is intact or was never checked.
enum DamagedFiles {
    /// The condition `PhotoFilter.damagedOnly` adds.
    static let condition = "file.damage IS NOT NULL"

    /// Hardly any file is damaged, so the index only holds those that are.
    static func addColumn(_ db: Database) throws {
        try db.alter(table: "file") { t in t.add(column: "damage", .text) }
        try db.execute(sql: "CREATE INDEX file_on_damage ON file(damage) WHERE damage IS NOT NULL")
    }
}

extension Asset {
    /// Notes what a check of the photo's original found, nil if it is intact.
    public static func setDamage(_ db: Database, assetId: Int64, damage: FileDamage?) throws {
        try db.execute(
            sql: "UPDATE file SET damage = ? WHERE id = (SELECT fileId FROM asset WHERE id = ?)",
            arguments: [damage, assetId])
    }
}
