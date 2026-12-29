import FolioCatalog
import FolioCore
import Foundation

/// Smart collections: the rule editor and rules in words.
extension AppModel {
    /// Opens the editor for a new smart collection. If the filter bar is set, the whole
    /// view as it is now is where the rule starts: the scope and the filter bar.
    func editNewSmartCollection(in group: Int64? = nil) {
        guard catalog != nil else { return }
        ruleDraft = RuleDraft(rule: filter.narrowsWithinScope ? filter : nil, groupId: group)
    }

    /// Opens the editor for a smart collection. Not for one whose rule comes from a newer
    /// Folio: saving would lose what this version cannot read.
    func editRule(of collection: CollectionSummary) {
        guard collection.kind == .smart, let rule = collection.rule else { return }
        ruleDraft = RuleDraft(collectionId: collection.id, name: collection.name, rule: rule)
    }

    func save(_ draft: RuleDraft) {
        guard draft.canSave else { return }
        let (id, name, rule, group) = (draft.collectionId, draft.trimmedName, draft.rule, draft.groupId)
        writeCatalog { db in
            if let id {
                try PhotoCollection.update(db, id: id, name: name, rule: rule)
            } else {
                try PhotoCollection.create(db, name: name, rule: rule, groupId: group)
            }
        }
    }

    /// How many photos a rule finds right now.
    func photoCount(matching rule: PhotoFilter) async -> Int? {
        guard let catalog else { return nil }
        return try? await catalog.dbPool.read { db in try rule.count(db) }
    }

    /// The cameras and lenses of the whole catalog. `facets` holds those of the scope.
    func catalogFacets() async -> FilterFacets? {
        guard let catalog else { return nil }
        return try? await catalog.dbPool.read { db in try FilterFacets.fetch(db) }
    }

    /// Describes a rule in words, for the sidebar's tooltip, the filter bar and the editor.
    func ruleSummary(_ rule: PhotoFilter) -> String {
        var parts: [String] = []
        if let folderId = rule.folderId {
            let name = folders.first { $0.id == folderId }?.displayName ?? "?"
            parts.append(L10n.text("Ordner „\(name)“", en: "folder “\(name)”"))
        }
        if let collectionId = rule.collectionId {
            let name = collections.first { $0.id == collectionId }.map(pathText) ?? "?"
            parts.append(L10n.text("Sammlung „\(name)“", en: "collection “\(name)”"))
        }
        parts += rulesInWords(rule)
        if !rule.text.trimmingCharacters(in: .whitespaces).isEmpty {
            parts.append(L10n.text("Text „\(rule.text)“", en: "text “\(rule.text)”"))
        }
        if let camera = rule.cameraModel { parts.append(camera) }
        if let lens = rule.lens { parts.append(lens) }
        if let keywordId = rule.keywordId {
            let name = keywordTree.path(of: keywordId).isEmpty ? "?" : keywordTree.pathText(of: keywordId)
            parts.append(L10n.text("Stichwort „\(name)“", en: "keyword “\(name)”"))
        }
        if let personId = rule.personId {
            let name = people.first { $0.id == personId }?.name ?? "?"
            parts.append(L10n.text("Person „\(name)“", en: "person “\(name)”"))
        }
        if let range = rule.captureRange { parts.append(CaptureRangeFormat.string(for: range)) }
        if let stars = Self.starsInWords(rule) { parts.append(stars) }
        if !rule.labels.isEmpty {
            parts.append(
                PhotoColor.allCases.filter(rule.labels.contains).map(\.title)
                    .joined(separator: L10n.text(" oder ", en: " or ")))
        }
        if let flag = rule.flag { parts.append(Texts.title(for: flag)) }
        if rule.duplicatesOnly { parts.append(L10n.text("Duplikate", en: "duplicates")) }
        if rule.damagedOnly { parts.append(L10n.text("beschädigte Dateien", en: "damaged files")) }
        if let faces = rule.hasFaces { parts.append(Texts.title(forFaces: faces)) }
        if rule.assetIds != nil { parts.append(L10n.text("Ähnliche Fotos", en: "Similar Photos")) }
        if rule.area != nil { parts.append(L10n.text("Ort", en: "Place")) }
        return parts.joined(separator: Self.and)
    }

    private static let and = " · "

    private func rulesInWords(_ rule: PhotoFilter) -> [String] {
        let rules = rule.within.map(ruleSummary).filter { !$0.isEmpty }
        if rule.match == .all || rules.isEmpty { return rules }
        // Brackets keep apart what belongs together.
        let single = rules.map { $0.contains(Self.and) ? "(\($0))" : $0 }
        if rule.match == .noneOf {
            return [L10n.text("keines von: ", en: "none of: ") + "(\(single.joined(separator: ", ")))"]
        }
        return single.count == 1
            ? rules : ["(" + single.joined(separator: L10n.text(" oder ", en: " or ")) + ")"]
    }

    private static func starsInWords(_ rule: PhotoFilter) -> String? {
        let (low, high) = (rule.minimumRating, rule.maximumRating)
        guard let high else { return low > 0 ? "≥ " + RatingText.stars(low) : nil }
        if high == 0 { return L10n.text("ohne Sterne", en: "no stars") }
        if low == high { return "= " + RatingText.stars(high) }
        return low == 0 ? "≤ " + RatingText.stars(high) : "\(RatingText.stars(low)) – \(RatingText.stars(high))"
    }
}
