import Foundation
import GRDB

public enum CollectionKind: String, Codable, Sendable, DatabaseValueConvertible {
    /// Holds the photos the user put into it.
    case manual
    /// Shows whatever matches its rule, so it follows the catalog as it changes.
    case smart
}

/// A collection: photos grouped under a name, independent of the folders they are in.
/// Originals are never touched, and a photo can be in any number of collections.
public struct PhotoCollection: Codable, Sendable, FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "collection"

    public var id: Int64?
    public var kind: CollectionKind
    public var name: String
    public var ruleJSON: String?
    public var createdAt: Date
    /// The group it is in, nil at the top, see `CollectionGroup`.
    public var groupId: Int64?

    public mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

extension PhotoCollection {
    /// Creates a manual collection, or a smart one if `rule` is given.
    @discardableResult
    public static func create(
        _ db: Database, name: String, rule: PhotoFilter? = nil, groupId: Int64? = nil
    ) throws -> Int64 {
        var collection = PhotoCollection(
            kind: rule == nil ? .manual : .smart,
            name: name,
            ruleJSON: try rule.map(encode),
            createdAt: .now,
            groupId: groupId
        )
        try collection.insert(db)
        guard let id = collection.id else { throw CatalogError.missingRowID("collection") }
        return id
    }

    /// Gives a smart collection another name and rule.
    public static func update(_ db: Database, id: Int64, name: String, rule: PhotoFilter) throws {
        try PhotoCollection.filter(key: id).filter(Column("kind") == CollectionKind.smart)
            .updateAll(db, Column("name").set(to: name), Column("ruleJSON").set(to: encode(rule)))
    }

    public static func rename(_ db: Database, id: Int64, name: String) throws {
        try PhotoCollection.filter(key: id).updateAll(db, Column("name").set(to: name))
    }

    /// Puts the collection into a group, or at the top with nil.
    public static func move(_ db: Database, id: Int64, toGroup groupId: Int64?) throws {
        try PhotoCollection.filter(key: id).updateAll(db, Column("groupId").set(to: groupId))
    }

    /// Deletes the collection. Its photos stay in the catalog.
    public static func delete(_ db: Database, id: Int64) throws {
        try PhotoCollection.deleteOne(db, key: id)
    }

    /// Puts photos into a manual collection. Photos that are already in it stay as they are.
    public static func add(_ db: Database, assetIds: [Int64], to collectionId: Int64) throws {
        let kind = try CollectionKind.fetchOne(
            db, sql: "SELECT kind FROM collection WHERE id = ?", arguments: [collectionId]
        )
        guard kind == .manual else { throw CatalogError.notAManualCollection(collectionId) }

        let statement = try db.cachedStatement(
            sql: "INSERT OR IGNORE INTO collectionAsset (collectionId, assetId, addedAt) VALUES (?, ?, ?)"
        )
        let now = Date.now
        for assetId in assetIds {
            try statement.execute(arguments: [collectionId, assetId, now])
        }
    }

    /// Takes photos out of a manual collection. They stay in the catalog.
    public static func remove(_ db: Database, assetIds: [Int64], from collectionId: Int64) throws {
        try assetIds.forEachChunk { chunk in
            try db.execute(
                sql: """
                    DELETE FROM collectionAsset
                    WHERE collectionId = ? AND assetId IN (\(databaseQuestionMarks(count: chunk.count)))
                    """,
                arguments: StatementArguments([collectionId] + chunk)
            )
        }
    }

    /// Around a rule with parts that an older Folio does not know. That version would skip
    /// them and show the wrong photos. `within` is a list in a rule, so a text makes it say
    /// that it cannot read this one. Folio 0.12 looks into one envelope, so what came after
    /// it needs two.
    private struct Envelope<Content: Codable>: Codable {
        var within = ""
        var rule: Content
    }

    static func encode(_ rule: PhotoFilter) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .secondsSince1970
        let data = switch rule.envelopeCount {
        case 0: try encoder.encode(rule)
        case 1: try encoder.encode(Envelope(rule: rule))
        default: try encoder.encode(Envelope(rule: Envelope(rule: rule)))
        }
        return String(decoding: data, as: UTF8.self)
    }

    static func decodeRule(_ json: String) -> PhotoFilter? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let data = Data(json.utf8)
        return (try? decoder.decode(PhotoFilter.self, from: data))
            ?? (try? decoder.decode(Envelope<PhotoFilter>.self, from: data))?.rule
            ?? (try? decoder.decode(Envelope<Envelope<PhotoFilter>>.self, from: data))?.rule.rule
    }
}

/// One row in the sidebar's list of collections.
public struct CollectionSummary: Sendable, Equatable, Identifiable {
    public var id: Int64
    public var name: String
    public var kind: CollectionKind
    /// The group it is in, nil at the top.
    public var groupId: Int64?
    /// The rule of a smart collection. Nil for manual ones, and for a rule this version
    /// of Folio cannot read.
    public var rule: PhotoFilter?
    public var photoCount: Int

    /// The filter scope that shows this collection's photos in the grid.
    public var scope: PhotoFilter {
        switch (kind, rule) {
        case (.smart, let rule?): PhotoFilter(within: [rule])
        // A manual collection, or a smart one without a readable rule: that one has no
        // members, so it shows nothing rather than everything.
        default: PhotoFilter(collectionId: id)
        }
    }

    /// All collections, sorted by name the way Finder sorts.
    public static func fetchSummaries(_ db: Database) throws -> [CollectionSummary] {
        let rows = try Row.fetchAll(
            db,
            sql: """
                SELECT collection.id, collection.name, collection.kind, collection.groupId, collection.ruleJSON,
                       (SELECT COUNT(*) FROM collectionAsset
                        WHERE collectionAsset.collectionId = collection.id) AS memberCount
                FROM collection
                """
        )
        let summaries = try rows.map { row -> CollectionSummary in
            let ruleJSON: String? = row["ruleJSON"]
            var summary = CollectionSummary(
                id: row["id"], name: row["name"], kind: row["kind"], groupId: row["groupId"],
                rule: ruleJSON.flatMap(PhotoCollection.decodeRule), photoCount: row["memberCount"]
            )
            if summary.kind == .smart {
                summary.photoCount = try summary.scope.count(db)
            }
            return summary
        }
        return summaries.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
