import Foundation
import GRDB

/// The external developers in the shared list.
///
/// A catalog works with its own `externalDeveloper` table: hand-overs refer to its rows,
/// and folio-cli reads it. `syncDevelopers` keeps that table and the list the same. The
/// catalog notes which row belongs to which entry and what both held at the last sync,
/// so the next one can tell which side changed.
extension SharedSettings {
    static let developerCopyKey = "externalDevelopers.copy"

    /// What a catalog notes at a sync.
    private struct Copy: Codable, Equatable {
        /// The list the entries are from.
        var list: String
        /// The catalog's rows by the id of their entry.
        var rows: [String: ExternalDeveloper] = [:]
    }

    /// Carries changes from the catalog to the list and back.
    ///
    /// - What only one side changed or removed, the other follows. If both changed the
    ///   same developer, both versions stay.
    /// - A row the list does not know goes with an entry that is the same, or is added.
    ///   If another entry goes by its name, the new one gets a number.
    /// - A developer removed from the list stays in a catalog as long as originals are
    ///   out there: with the row, the catalog would forget them.
    public func syncDevelopers(with catalog: Catalog) throws {
        // The list is written first. If the catalog's part then fails, the next sync
        // finds the same developers on both sides.
        try catalog.dbPool.write { db in
            try database.write { list in try sync(db, list) }
        }
    }

    /// For folio-cli: carries changes between a catalog and the list at `url`, but only if
    /// the app has brought the two together before. Any other catalog, such as one made
    /// for a trial, keeps to itself, and no list is created.
    public static func syncDevelopers(ofJoined catalog: Catalog, url: URL) throws {
        let stored = try catalog.dbPool.read { db in try CatalogSetting.value(db, key: developerCopyKey) }
        guard let copy = stored.flatMap({ try? JSONDecoder().decode(Copy.self, from: Data($0.utf8)) }),
            FileManager.default.fileExists(atPath: url.path)
        else { return }
        let shared = try SharedSettings(url: url)
        guard shared.id == copy.list else { return }
        try shared.syncDevelopers(with: catalog)
    }

    private func sync(_ db: Database, _ list: Database) throws {
        let stored = try CatalogSetting.value(db, key: Self.developerCopyKey)
        let old = stored.flatMap { try? JSONDecoder().decode(Copy.self, from: Data($0.utf8)) }
        var new = Copy(list: id)

        var entries = try Self.entries(list)
        /// Entries that no row of the catalog stands for yet.
        var open = Set(entries.keys)
        var rows = Dictionary(
            uniqueKeysWithValues: try ExternalDeveloper.fetchAll(db).compactMap { row in row.id.map { ($0, row) } })
        /// Rows without an entry.
        var strangers: [ExternalDeveloper] = []

        for (uuid, base) in (old?.list == id ? old?.rows ?? [:] : [:]).sorted(by: { $0.key < $1.key }) {
            let row = base.id.flatMap { rows.removeValue(forKey: $0) }
            switch (row, entries[uuid]) {
            case (nil, nil):
                break
            case (nil, let entry?):
                // Removed in the catalog. If the list has a newer version, that one stays.
                guard entry.isSame(as: base) else { continue }
                try list.execute(sql: "DELETE FROM developer WHERE uuid = ?", arguments: [uuid])
                entries[uuid] = nil
                open.remove(uuid)
            case (let row?, nil):
                if !row.isSame(as: base) {
                    strangers.append(row)
                } else if try Self.isAwaited(row, db) {
                    new.rows[uuid] = row
                } else {
                    try row.delete(db)
                }
            case (var row?, let entry?):
                if !row.isSame(as: entry) {
                    if row.isSame(as: base) {
                        row.takeOver(entry)
                        try row.update(db)
                    } else if entry.isSame(as: base) {
                        try Self.write(row, as: uuid, to: list)
                        entries[uuid] = row
                    } else {
                        strangers.append(row)
                        continue
                    }
                }
                new.rows[uuid] = row
                open.remove(uuid)
            }
        }

        strangers += rows.values.sorted { ($0.id ?? 0) < ($1.id ?? 0) }
        for var row in strangers {
            let name = row.name
            var number = 1
            while true {
                row.name = number == 1 ? name : "\(name) (\(number))"
                let namesakes = entries.filter { $0.value.name.lowercased() == row.name.lowercased() }
                if namesakes.isEmpty {
                    let uuid = UUID().uuidString
                    try Self.write(row, as: uuid, to: list)
                    entries[uuid] = row
                    new.rows[uuid] = row
                    break
                }
                let match = namesakes.first { open.contains($0.key) && $0.value.hasSameSettings(as: row) }
                if let (uuid, entry) = match {
                    row.name = entry.name
                    open.remove(uuid)
                    new.rows[uuid] = row
                    break
                }
                number += 1
            }
            if row.name != name { try row.update(db) }
        }

        for uuid in open.sorted() {
            guard var row = entries[uuid] else { continue }
            row.id = nil
            try row.insert(db)
            new.rows[uuid] = row
        }

        if new != old {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try CatalogSetting.set(
                db, key: Self.developerCopyKey, value: String(decoding: encoder.encode(new), as: UTF8.self))
        }
        try Self.shareSeeding(db, list)
    }

    /// Folio enters an installed PureRAW and an installed Affinity once. A new catalog must
    /// not bring back one the user has removed.
    private static func shareSeeding(_ db: Database, _ list: Database) throws {
        for key in [ExternalDeveloper.seededKey, ExternalDeveloper.editorSeededKey] {
            let (here, there) = (try CatalogSetting.value(db, key: key), try CatalogSetting.value(list, key: key))
            if here == nil, let there { try CatalogSetting.set(db, key: key, value: there) }
            if there == nil, let here { try CatalogSetting.set(list, key: key, value: here) }
        }
    }

    /// The entries of the list by their id. `ExternalDeveloper.id` is a catalog's and nil here.
    private static func entries(_ list: Database) throws -> [String: ExternalDeveloper] {
        let rows = try Row.fetchAll(list, sql: "SELECT * FROM developer")
        return Dictionary(uniqueKeysWithValues: try rows.map { ($0["uuid"], try ExternalDeveloper(row: $0)) })
    }

    private static func write(_ developer: ExternalDeveloper, as uuid: String, to list: Database) throws {
        try list.execute(
            sql: """
                INSERT OR REPLACE INTO developer (uuid, name, appPath, input, outputKind, outputPath, resultTypes)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
            arguments: [
                uuid, developer.name, developer.appPath, developer.input, developer.outputKind,
                developer.outputPath, developer.resultTypes,
            ])
    }

    private static func isAwaited(_ row: ExternalDeveloper, _ db: Database) throws -> Bool {
        try Bool.fetchOne(
            db, sql: "SELECT EXISTS (SELECT 1 FROM externalHandoff WHERE developerId = ?)", arguments: [row.id]) ?? false
    }
}

extension ExternalDeveloper {
    /// Everything but the id, which is only valid in one catalog.
    fileprivate func isSame(as other: ExternalDeveloper) -> Bool {
        name == other.name && hasSameSettings(as: other)
    }

    fileprivate func hasSameSettings(as other: ExternalDeveloper) -> Bool {
        appPath == other.appPath && input == other.input && outputKind == other.outputKind
            && outputPath == other.outputPath && types == other.types
    }

    fileprivate mutating func takeOver(_ other: ExternalDeveloper) {
        let own = id
        self = other
        id = own
    }
}
