import FolioCatalog
import FolioCore

/// Groups of collections, and where a collection stands among them.
extension AppModel {
    var selectedCollectionGroup: CollectionGroupSummary? {
        guard case .collectionGroup(let id) = selection else { return nil }
        return collectionGroups[id]
    }

    /// Where the menu bar puts something new: into the selected group, or next to the
    /// selected collection.
    var groupForNewCollection: Int64? {
        selectedCollectionGroup?.id ?? selectedCollection?.groupId
    }

    /// The collections right inside a group, or outside of any with nil.
    func collections(in group: Int64?) -> [CollectionSummary] {
        collections.filter { $0.groupId == group }
    }

    /// "Travel › Iceland › Best". Two groups can each have a collection of the same name.
    func pathText(of collection: CollectionSummary) -> String {
        guard let group = collection.groupId else { return collection.name }
        return "\(collectionGroups.pathText(of: group)) › \(collection.name)"
    }

    /// The collections that take photos by hand, with their paths, to choose one from.
    var collectionChoices: [(id: Int64, title: String)] {
        manualCollections.map { ($0.id, pathText(of: $0)) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    func promptForNewCollectionGroup(in parent: Int64?) {
        nameDraft = ""
        namePrompt = .newCollectionGroup(in: parent)
    }

    func promptToRename(_ group: CollectionGroupSummary) {
        nameDraft = group.name
        namePrompt = .renameCollectionGroup(group.id)
    }

    func createCollectionGroup(named name: String, in parent: Int64?) {
        writeCatalog { db in try CollectionGroup.create(db, name: name, parentId: parent) }
    }

    func renameCollectionGroup(_ id: Int64, to name: String) {
        writeCatalog { db in try CollectionGroup.rename(db, id: id, name: name) }
    }

    /// The collections and groups inside move up into its place.
    func deleteCollectionGroup(_ id: Int64) {
        writeCatalog { db in try CollectionGroup.delete(db, id: id) }
    }

    func moveCollection(_ id: Int64, toGroup group: Int64?) {
        writeCatalog { db in try PhotoCollection.move(db, id: id, toGroup: group) }
    }

    func moveCollectionGroup(_ id: Int64, under parent: Int64?) {
        writeCatalog { db in try CollectionGroup.setParent(db, id: id, parentId: parent) }
    }
}
