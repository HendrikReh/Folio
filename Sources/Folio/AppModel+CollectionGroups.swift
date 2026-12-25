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

    /// Whether a collection or a group can go into a group, or to the top with nil: not
    /// where it is already, and a group not into itself or into one inside it.
    func canMove(_ item: SidebarSelection, toGroup group: Int64?) -> Bool {
        switch item {
        case .collection(let id):
            collections.first { $0.id == id }.map { $0.groupId != group } ?? false
        case .collectionGroup(let id):
            collectionGroups[id].map { moved in
                moved.parentId != group && !(group.map(collectionGroups.subtree(of: id).contains) ?? false)
            } ?? false
        default: false
        }
    }

    /// Puts a collection or a group into a group, or to the top with nil. Can be undone.
    func move(_ item: SidebarSelection, toGroup group: Int64?) {
        guard canMove(item, toGroup: group) else { return }
        switch item {
        case .collection(let id):
            performChange(.collectionPlace(id, group: group),
                          name: L10n.text("Sammlung verschieben", en: "Move Collection"))
        case .collectionGroup(let id):
            performChange(.groupPlace(id, parent: group),
                          name: L10n.text("Sammlungsgruppe verschieben", en: "Move Collection Group"))
        default: break
        }
    }
}
