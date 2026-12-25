import FolioCore
import Foundation
import GRDB

/// Each command captures only the field it changes. Read old values inside the
/// same transaction as the write, including when undo and redo run in quick succession.
public enum LibraryChange: Sendable {
    case rating([Int64: Int])
    case flag([Int64: PhotoFlag])
    case colorLabel([Int64: PhotoColor])
    case paste([Int64], DevelopSettings)
    case rotate([Int64], DevelopSettings.QuarterTurn)
    case settings([Int64], [Int64: DevelopSettings])
    /// A collection into a group, or to the top with nil.
    case collectionPlace(Int64, group: Int64?)
    /// A group of collections into another, or to the top with nil.
    case groupPlace(Int64, parent: Int64?)

    public var needsRendering: Bool {
        switch self {
        case .paste, .rotate, .settings: true
        default: false
        }
    }

    public func apply(_ db: Database) throws -> LibraryChange {
        switch self {
        case .rating(let values):
            let prior = try Self.update(db, column: "rating", values: values) { ids, rating in
                try Asset.setRating(db, assetIds: ids, rating: rating)
            }
            return .rating(prior)
        case .colorLabel(let values):
            let prior = try Self.update(db, column: "colorLabel", values: values) { ids, label in
                try Asset.update(db, assetIds: ids, Column("colorLabel").set(to: label.rawValue))
            }
            return .colorLabel(prior)
        case .flag(let values):
            let prior = try Self.update(db, column: "flag", values: values) { ids, flag in
                try Asset.setFlag(db, assetIds: ids, flag: flag)
            }
            return .flag(prior)
        case .rotate(let ids, let direction):
            let old = try Self.snapshot(db, ids)
            for id in ids {
                var settings = old[id] ?? DevelopSettings()
                settings.rotate(direction)
                try Edit.save(db, assetId: id, settings: settings)
            }
            return .settings(ids, old)
        case .paste(let ids, let settings):
            let old = try Self.snapshot(db, ids)
            try Edit.paste(db, assetIds: ids, settings: settings)
            return .settings(ids, old)
        case .settings(let ids, let values):
            let old = try Self.snapshot(db, ids)
            try Edit.reset(db, assetIds: ids.filter { values[$0] == nil })
            for (id, settings) in values {
                try Edit.save(db, assetId: id, settings: settings)
            }
            return .settings(ids, old)
        case .collectionPlace(let id, let group):
            let old = try Int64.fetchOne(db, sql: "SELECT groupId FROM collection WHERE id = ?", arguments: [id])
            try PhotoCollection.move(db, id: id, toGroup: Self.existing(db, group))
            return .collectionPlace(id, group: old)
        case .groupPlace(let id, let parent):
            let old = try Int64.fetchOne(db, sql: "SELECT parentId FROM collectionGroup WHERE id = ?", arguments: [id])
            try CollectionGroup.setParent(db, id: id, parentId: Self.existing(db, parent))
            return .groupPlace(id, parent: old)
        }
    }

    /// The group, or nil for the top if it was deleted since the change was made.
    private static func existing(_ db: Database, _ group: Int64?) throws -> Int64? {
        guard let group, try CollectionGroup.exists(db, key: group) else { return nil }
        return group
    }

    /// Read only the column the command can undo. Group by value to retain the
    /// catalog's chunked writes even for an entire library selection.
    private static func update<Value: DatabaseValueConvertible & Hashable>(
        _ db: Database, column: String, values: [Int64: Value],
        write: ([Int64], Value) throws -> Void
    ) throws -> [Int64: Value] {
        var old: [Int64: Value] = [:]
        try Array(values.keys).forEachChunk { ids in
            let rows = try Row.fetchAll(db, sql: """
                SELECT id, \(column) FROM asset WHERE id IN (\(databaseQuestionMarks(count: ids.count)))
                """, arguments: StatementArguments(ids))
            for row in rows { old[row[0]] = row[1] as Value }
        }
        for (value, rows) in Dictionary(grouping: values, by: { $0.value }) {
            try write(rows.map { $0.key }, value)
        }
        return old
    }

    /// The common case is a large selection with very few edited photos.
    private static func snapshot(_ db: Database, _ ids: [Int64]) throws -> [Int64: DevelopSettings] {
        var settings: [Int64: DevelopSettings] = [:]
        try ids.forEachChunk { chunk in
            let rows = try Row.fetchAll(db, sql: """
                SELECT assetId, settingsJSON FROM edit WHERE NOT isNeutral
                AND assetId IN (\(databaseQuestionMarks(count: chunk.count)))
                """, arguments: StatementArguments(chunk))
            for row in rows {
                guard let decoded = DevelopSettings(json: row[1]) else { throw CocoaError(.coderReadCorrupt) }
                settings[row[0]] = decoded
            }
        }
        return settings
    }
}
