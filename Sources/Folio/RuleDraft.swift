import FolioCatalog
import FolioCore
import Foundation

/// A smart collection in the rule editor, until it is saved.
struct RuleDraft: Identifiable {
    /// One condition. `criterion` is kept apart from the filter, which says nothing as long
    /// as no value is chosen.
    struct Row: Identifiable {
        let id = UUID()
        /// Nil for a condition the editor can only show and remove, such as a place on the
        /// map or a rule within the rule.
        private(set) var criterion: RuleCriterion?
        var filter: PhotoFilter

        init(_ filter: PhotoFilter) {
            criterion = RuleCriterion(of: filter)
            self.filter = filter
        }

        init(_ criterion: RuleCriterion) {
            self.criterion = criterion
            filter = criterion.start
        }

        mutating func change(to criterion: RuleCriterion) {
            guard criterion != self.criterion else { return }
            self.criterion = criterion
            filter = criterion.start
        }
    }

    let id = UUID()
    /// Nil for a smart collection that does not exist yet.
    let collectionId: Int64?
    /// The group a new one goes into.
    let groupId: Int64?
    var name: String
    var match: RuleMatch
    var rows: [Row]

    init(collectionId: Int64? = nil, name: String = "", rule: PhotoFilter? = nil, groupId: Int64? = nil) {
        let taken = rule?.takenApart ?? (.all, [])
        // One that says nothing changes nothing either.
        let conditions = taken.conditions.filter { !$0.matchesEverything }
        self.collectionId = collectionId
        self.groupId = groupId
        self.name = name
        match = taken.match
        rows = conditions.isEmpty ? [Row(.rating)] : conditions.map(Row.init)
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var rule: PhotoFilter { PhotoFilter(within: rows.map(\.filter), match: match) }

    /// A condition without a value would let every photo through.
    var isComplete: Bool { !rows.isEmpty && !rows.contains { $0.filter.matchesEverything } }

    var canSave: Bool { isComplete && !trimmedName.isEmpty }

    mutating func addRow(after id: Row.ID) {
        let index = rows.firstIndex { $0.id == id } ?? rows.count - 1
        rows.insert(Row(rows[index].criterion ?? .rating), at: index + 1)
    }

    /// The folders by name, with the path where two share one.
    static func folderTitles(_ folders: [FolderSummary]) -> [(Int64, String)] {
        let count = Dictionary(grouping: folders, by: \.displayName).mapValues(\.count)
        return folders.map { folder in
            let name = folder.displayName
            return (folder.id, count[name] == 1 ? name : "\(name) – \(folder.volumeName)/\(folder.path)")
        }
    }

    /// The last condition stays: a rule without any would show the whole catalog.
    mutating func removeRow(_ id: Row.ID) {
        if rows.count > 1 { rows.removeAll { $0.id == id } }
    }
}

/// What a condition in the rule editor looks at.
enum RuleCriterion: CaseIterable {
    case rating, flag, color, keyword, person, faces, captureDate, camera, lens, folder, collection, text, duplicates,
        damaged

    var title: String {
        switch self {
        case .rating: L10n.text("Bewertung", en: "Rating")
        case .flag: L10n.text("Markierung", en: "Flag")
        case .color: PhotoColor.menuTitle
        case .keyword: L10n.text("Stichwort", en: "Keyword")
        case .person: L10n.text("Person", en: "Person")
        case .faces: L10n.text("Gesichter", en: "Faces")
        case .captureDate: L10n.text("Aufnahmedatum", en: "Capture Date")
        case .camera: L10n.text("Kamera", en: "Camera")
        case .lens: L10n.text("Objektiv", en: "Lens")
        case .folder: L10n.text("Ordner", en: "Folder")
        case .collection: L10n.text("Sammlung", en: "Collection")
        case .text: L10n.text("Suchtext", en: "Search Text")
        case .duplicates: L10n.text("Duplikate", en: "Duplicates")
        case .damaged: Texts.damagedFiles
        }
    }

    /// The condition as it is when it has just been chosen. Without a sensible value it
    /// stays empty until the user picks one.
    var start: PhotoFilter {
        switch self {
        case .rating: PhotoFilter(minimumRating: 1)
        case .flag: PhotoFilter(flag: .picked)
        case .faces: PhotoFilter(hasFaces: true)
        case .captureDate: PhotoFilter(captureRange: CaptureDays.thisYear)
        case .duplicates: PhotoFilter(duplicatesOnly: true)
        case .damaged: PhotoFilter(damagedOnly: true)
        case .color, .keyword, .person, .camera, .lens, .folder, .collection, .text: PhotoFilter()
        }
    }

    /// The criterion of a filter with a single part, or nil if the editor has none for it.
    init?(of filter: PhotoFilter) {
        guard filter.within.isEmpty, filter.takenApart.conditions.count == 1 else { return nil }
        if RatingRule(filter) != nil {
            self = .rating
        } else if filter.flag != nil {
            self = .flag
        } else if !filter.labels.isEmpty {
            self = .color
        } else if filter.keywordId != nil {
            self = .keyword
        } else if filter.personId != nil {
            self = .person
        } else if filter.hasFaces != nil {
            self = .faces
        } else if filter.captureRange != nil {
            self = .captureDate
        } else if filter.cameraModel != nil {
            self = .camera
        } else if filter.lens != nil {
            self = .lens
        } else if filter.folderId != nil {
            self = .folder
        } else if filter.collectionId != nil {
            self = .collection
        } else if !filter.query.isEmpty {
            self = .text
        } else if filter.duplicatesOnly {
            self = .duplicates
        } else if filter.damagedOnly {
            self = .damaged
        } else {
            return nil
        }
    }
}

/// How a condition compares the stars.
struct RatingRule: Equatable {
    enum Comparison: CaseIterable {
        case atLeast, exactly, atMost

        var title: String {
            switch self {
            case .atLeast: L10n.text("mindestens", en: "at least")
            case .exactly: L10n.text("genau", en: "exactly")
            case .atMost: L10n.text("höchstens", en: "at most")
            }
        }

        /// “At least none” and “at most five” would let every photo through.
        var stars: ClosedRange<Int> {
            switch self {
            case .atLeast: 1...5
            case .exactly: 0...5
            case .atMost: 0...4
            }
        }
    }

    var comparison: Comparison {
        didSet { stars = min(max(stars, comparison.stars.lowerBound), comparison.stars.upperBound) }
    }
    var stars: Int

    /// Nil if the filter does not look at the stars, or in a way the editor does not offer.
    init?(_ filter: PhotoFilter) {
        switch (filter.minimumRating, filter.maximumRating) {
        case (0, nil): return nil
        case (let stars, nil): (comparison, self.stars) = (.atLeast, stars)
        case (let low, let high?) where low == high: (comparison, stars) = (.exactly, low)
        case (0, let high?): (comparison, stars) = (.atMost, high)
        default: return nil
        }
    }

    var filter: PhotoFilter {
        switch comparison {
        case .atLeast: PhotoFilter(minimumRating: stars)
        case .exactly: PhotoFilter(minimumRating: stars, maximumRating: stars)
        case .atMost: PhotoFilter(maximumRating: stars)
        }
    }
}

extension PhotoFilter {
    /// The color labels a condition lets through. A single one is stored as before, so an
    /// older Folio can read the rule.
    var labels: Set<PhotoColor> {
        get { Set(colors).union(colorLabel.map { [$0] } ?? []) }
        set {
            colorLabel = newValue.count == 1 ? newValue.first : nil
            colors = newValue.count > 1 ? PhotoColor.allCases.filter(newValue.contains) : []
        }
    }
}

/// Whole days for a condition on the capture date: the editor shows the first and the last
/// day, the filter ends where the day after begins.
enum CaptureDays {
    static var thisYear: Range<Date> {
        let year = TimelineBucket.calendar.dateInterval(of: .year, for: .now)
        return year.map { $0.start..<$0.end } ?? range(from: .now, through: .now)
    }

    static func range(from first: Date, through last: Date) -> Range<Date> {
        let calendar = TimelineBucket.calendar
        let start = calendar.startOfDay(for: min(first, last))
        let lastDay = calendar.startOfDay(for: max(first, last))
        return start..<(calendar.date(byAdding: .day, value: 1, to: lastDay) ?? lastDay.addingTimeInterval(86400))
    }

    static func lastDay(of range: Range<Date>) -> Date { range.upperBound.addingTimeInterval(-1) }
}
