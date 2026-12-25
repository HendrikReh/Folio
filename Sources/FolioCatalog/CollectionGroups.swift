import Foundation
import GRDB

/// A group of collections in the sidebar. A group can sit in another one. Groups have a
/// table of their own and are no `CollectionKind`: a Folio before 0.12 cannot read a kind
/// it does not know, while it passes over a table and shows the collections in one list.
public struct CollectionGroup: Codable, Sendable, FetchableRecord, MutablePersistableRecord {
    public static let databaseTableName = "collectionGroup"

    public var id: Int64?
    public var name: String
    /// The group this one sits in, nil at the top. Never one inside it, see `setParent`.
    public var parentId: Int64?

    public mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

extension CollectionGroup {
    static func createTable(_ db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.autoIncrementedPrimaryKey("id")
            t.column("name", .text).notNull()
            t.column("parentId", .integer).indexed().references(databaseTableName, onDelete: .setNull)
        }
        try db.alter(table: "collection") { t in
            t.add(column: "groupId", .integer).references(databaseTableName, onDelete: .setNull)
        }
        try db.create(index: "collection_on_groupId", on: "collection", columns: ["groupId"])
    }

    @discardableResult
    public static func create(_ db: Database, name: String, parentId: Int64? = nil) throws -> Int64 {
        var group = CollectionGroup(name: name, parentId: parentId)
        try group.insert(db)
        guard let id = group.id else { throw CatalogError.missingRowID(databaseTableName) }
        return id
    }

    public static func rename(_ db: Database, id: Int64, name: String) throws {
        try CollectionGroup.filter(key: id).updateAll(db, Column("name").set(to: name))
    }

    /// Puts a group with everything in it into another, or at the top with nil. Returns
    /// false and changes nothing if `parentId` is the group itself or one inside it, which
    /// would close a circle.
    @discardableResult
    public static func setParent(_ db: Database, id: Int64, parentId: Int64?) throws -> Bool {
        var above = parentId
        while let current = above {
            if current == id { return false }
            above = try Int64.fetchOne(
                db, sql: "SELECT parentId FROM collectionGroup WHERE id = ?", arguments: [current])
        }
        try CollectionGroup.filter(key: id).updateAll(db, Column("parentId").set(to: parentId))
        return true
    }

    /// Deletes the group only. The collections and groups in it move up into its place.
    public static func delete(_ db: Database, id: Int64) throws {
        let place = "(SELECT parentId FROM collectionGroup WHERE id = :id)"
        try db.execute(sql: "UPDATE collection SET groupId = \(place) WHERE groupId = :id", arguments: ["id": id])
        try db.execute(sql: "UPDATE collectionGroup SET parentId = \(place) WHERE parentId = :id", arguments: ["id": id])
        try CollectionGroup.deleteOne(db, key: id)
    }
}

/// A group in the sidebar's list of collections.
public struct CollectionGroupSummary: Sendable, Equatable, Identifiable, TreeItem {
    public var id: Int64
    public var name: String
    public var parentId: Int64?
    /// The filter scope that shows the photos of every collection in the group and in the
    /// groups inside it.
    public var scope: PhotoFilter
    /// How many photos those are. One that is in several of the collections counts once.
    public var photoCount: Int
}

/// The collections and their groups, read together so that they fit each other.
public struct CollectionList: Sendable, Equatable {
    public var collections: [CollectionSummary]
    public var groups: [CollectionGroupSummary]

    /// Both sorted by name the way Finder sorts.
    public static func fetch(_ db: Database) throws -> CollectionList {
        let collections = try CollectionSummary.fetchSummaries(db)
        var groups = try CollectionGroup.fetchAll(db).compactMap { group in
            group.id.map {
                CollectionGroupSummary(
                    id: $0, name: group.name, parentId: group.parentId, scope: PhotoFilter(), photoCount: 0)
            }
        }
        groups.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let tree = NameTree(groups)
        for index in groups.indices {
            let inside = tree.subtree(of: groups[index].id)
            groups[index].scope = scope(of: collections.filter { $0.groupId.map(inside.contains) ?? false })
            groups[index].photoCount = try groups[index].scope.count(db)
        }
        return CollectionList(collections: collections, groups: groups)
    }

    /// The photos of all these collections together.
    private static func scope(of collections: [CollectionSummary]) -> PhotoFilter {
        let scopes = collections.map(\.scope)
        // No collection has the number 0, so a group without any shows nothing. An empty
        // `within` would show the whole catalog.
        guard !scopes.isEmpty else { return PhotoFilter(collectionId: 0) }
        // A rule that lets every photo through would drop out of `any`.
        guard !scopes.contains(where: \.matchesEverything) else { return PhotoFilter() }
        return PhotoFilter(within: [PhotoFilter(within: scopes, match: .any)])
    }
}
