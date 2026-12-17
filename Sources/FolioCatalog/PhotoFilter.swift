import Foundation
import GRDB

/// The pick or reject mark on a photo, stored in `asset.flag`.
public enum PhotoFlag: Int, Sendable, Codable, CaseIterable, DatabaseValueConvertible {
    case rejected = -1
    case unflagged = 0
    case picked = 1
}

/// Catalog labels are independent of pick flags, ratings and image edits.
public enum PhotoColor: Int, Sendable, Codable, CaseIterable, DatabaseValueConvertible {
    case unlabeled = 0, red, blue, yellow, green, cyan
}

/// What the grid shows. The scope comes from the sidebar: a folder, a collection or the
/// rule of a smart collection. The filter bar and the timeline narrow it further. All
/// parts combine with AND.
///
/// A filter is also what a smart collection stores as its rule, encoded as JSON.
public struct PhotoFilter: Sendable, Equatable, Codable {
    public var folderId: Int64?
    /// Only photos that were put into this collection by hand.
    public var collectionId: Int64?
    /// Filters that must match as well. A smart collection's rule goes here, so the
    /// filter bar can narrow it without changing it.
    public var within: [PhotoFilter]
    /// Free text, searched in the full-text index: file name, folder path, camera make
    /// and model, lens and keywords. `SearchQuery` says how it is read.
    public var text: String
    public var cameraModel: String?
    public var lens: String?
    /// Only photos that carry this keyword or one below it.
    public var keywordId: Int64?
    /// Half-open range of capture times. Photos without a capture time never match it.
    public var captureRange: Range<Date>?
    /// Photos need at least this many stars. 0 matches every photo.
    public var minimumRating: Int
    /// Only photos with exactly this flag. `.unflagged` means photos without a flag.
    public var flag: PhotoFlag?
    public var colorLabel: PhotoColor?
    /// Only photos whose file content is in the catalog more than once, see `Duplicates`.
    public var duplicatesOnly: Bool
    /// Only photos taken inside this area. Photos without a place never match it.
    public var area: GeoArea?
    /// Only these photos, e.g. the ones similar to another.
    public var assetIds: [Int64]?
    /// true: only photos on which the analysis found a face. false: only analysed
    /// photos without one. Photos that were not analysed match neither.
    public var hasFaces: Bool?
    /// Only photos on which a face was named as this person.
    public var personId: Int64?

    public init(
        folderId: Int64? = nil,
        collectionId: Int64? = nil,
        within: [PhotoFilter] = [],
        text: String = "",
        cameraModel: String? = nil,
        lens: String? = nil,
        keywordId: Int64? = nil,
        captureRange: Range<Date>? = nil,
        minimumRating: Int = 0,
        flag: PhotoFlag? = nil,
        colorLabel: PhotoColor? = nil,
        duplicatesOnly: Bool = false,
        area: GeoArea? = nil,
        assetIds: [Int64]? = nil,
        hasFaces: Bool? = nil,
        personId: Int64? = nil
    ) {
        self.folderId = folderId
        self.collectionId = collectionId
        self.within = within
        self.text = text
        self.cameraModel = cameraModel
        self.lens = lens
        self.keywordId = keywordId
        self.captureRange = captureRange
        self.minimumRating = minimumRating
        self.flag = flag
        self.colorLabel = colorLabel
        self.duplicatesOnly = duplicatesOnly
        self.area = area
        self.assetIds = assetIds
        self.hasFaces = hasFaces
        self.personId = personId
    }

    /// Stored rules must stay readable when the filter gains a part, so every key is
    /// optional when decoding.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        folderId = try container.decodeIfPresent(Int64.self, forKey: .folderId)
        collectionId = try container.decodeIfPresent(Int64.self, forKey: .collectionId)
        within = try container.decodeIfPresent([PhotoFilter].self, forKey: .within) ?? []
        text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
        cameraModel = try container.decodeIfPresent(String.self, forKey: .cameraModel)
        lens = try container.decodeIfPresent(String.self, forKey: .lens)
        keywordId = try container.decodeIfPresent(Int64.self, forKey: .keywordId)
        captureRange = try container.decodeIfPresent(Range<Date>.self, forKey: .captureRange)
        minimumRating = try container.decodeIfPresent(Int.self, forKey: .minimumRating) ?? 0
        flag = try container.decodeIfPresent(PhotoFlag.self, forKey: .flag)
        colorLabel = try container.decodeIfPresent(PhotoColor.self, forKey: .colorLabel)
        duplicatesOnly = try container.decodeIfPresent(Bool.self, forKey: .duplicatesOnly) ?? false
        area = try container.decodeIfPresent(GeoArea.self, forKey: .area)
        assetIds = try container.decodeIfPresent([Int64].self, forKey: .assetIds)
        hasFaces = try container.decodeIfPresent(Bool.self, forKey: .hasFaces)
        personId = try container.decodeIfPresent(Int64.self, forKey: .personId)
    }

    /// True when anything besides the scope narrows the result.
    public var narrowsWithinScope: Bool {
        !query.isEmpty || cameraModel != nil || lens != nil || keywordId != nil
            || captureRange != nil || minimumRating > 0 || flag != nil || colorLabel != nil || duplicatesOnly
            || area != nil || assetIds != nil || hasFaces != nil || personId != nil
    }

    /// The same filter without the area. The map uses it, so it keeps showing every
    /// place while one of them is selected.
    public var withoutArea: PhotoFilter {
        var copy = self
        copy.area = nil
        return copy
    }

    /// Only the scope: the folder, the collection and the rules, without what the filter
    /// bar and the timeline set.
    public var scope: PhotoFilter {
        PhotoFilter(folderId: folderId, collectionId: collectionId, within: within)
    }

    /// The same filter without the capture range. The timeline uses it, so the histogram
    /// keeps showing every month while one of them is selected.
    public var withoutCaptureRange: PhotoFilter {
        var copy = self
        copy.captureRange = nil
        return copy
    }

    /// The free text taken apart into terms.
    public var query: SearchQuery { SearchQuery(text) }

    /// The FROM clause every filtered query shares.
    static let source = """
        FROM asset
        JOIN file ON file.id = asset.fileId
        JOIN folder ON folder.id = file.folderId
        LEFT JOIN exif ON exif.assetId = asset.id
        """

    /// Builds the WHERE clause, or an empty string if nothing narrows the result.
    /// `extra` takes fixed SQL conditions without arguments.
    func whereClause(extra: [String] = []) -> (sql: String, arguments: StatementArguments) {
        var conditions = extra
        var arguments = StatementArguments()
        appendConditions(to: &conditions, arguments: &arguments)

        let sql = conditions.isEmpty ? "" : " WHERE " + conditions.joined(separator: " AND ")
        return (sql, arguments)
    }

    private func appendConditions(to conditions: inout [String], arguments: inout StatementArguments) {
        if let folderId {
            conditions.append("file.folderId = ?")
            arguments += [folderId]
        }
        if let collectionId {
            conditions.append("asset.id IN (SELECT assetId FROM collectionAsset WHERE collectionId = ?)")
            arguments += [collectionId]
        }
        for rule in within {
            rule.appendConditions(to: &conditions, arguments: &arguments)
        }
        query.appendConditions(to: &conditions, arguments: &arguments)
        if let cameraModel {
            conditions.append("exif.cameraModel = ?")
            arguments += [cameraModel]
        }
        if let lens {
            conditions.append("exif.lens = ?")
            arguments += [lens]
        }
        if let keywordId {
            // The keyword and every keyword below it: "Animals" shows the eagles too.
            conditions.append(
                "asset.id IN (SELECT assetId FROM assetKeyword WHERE keywordId IN (\(Keyword.subtreeSQL)))")
            arguments += [keywordId]
        }
        if let captureRange {
            conditions.append("asset.captureTime >= ? AND asset.captureTime < ?")
            arguments += [captureRange.lowerBound, captureRange.upperBound]
        }
        if minimumRating > 0 {
            conditions.append("asset.rating >= ?")
            arguments += [minimumRating]
        }
        if let colorLabel {
            conditions.append("asset.colorLabel = ?")
            arguments += [colorLabel.rawValue]
        }
        if let flag {
            conditions.append("asset.flag = ?")
            arguments += [flag.rawValue]
        }
        if duplicatesOnly {
            conditions.append(Duplicates.condition)
        }
        if let area {
            conditions.append("exif.gpsLatitude BETWEEN ? AND ? AND exif.gpsLongitude BETWEEN ? AND ?")
            arguments += [area.minLatitude, area.maxLatitude, area.minLongitude, area.maxLongitude]
        }
        if let assetIds {
            // Ids are numbers from the catalog, never user input.
            conditions.append("asset.id IN (\(assetIds.map(String.init).joined(separator: ",")))")
        }
        if let hasFaces {
            conditions.append(
                "asset.id IN (SELECT assetId FROM analysis WHERE faceCount \(hasFaces ? "> 0" : "= 0"))")
        }
        if let personId {
            conditions.append("asset.id IN (SELECT assetId FROM face WHERE personId = ?)")
            arguments += [personId]
        }
    }
}

/// One bar of the timeline: the photos captured in one month of local time.
public struct TimelineBucket: Decodable, Sendable, Hashable, Identifiable, FetchableRecord {
    public var year: Int
    public var month: Int
    public var count: Int

    public var id: Int { year * 12 + month }

    /// Gregorian calendar in the current time zone. SQLite's `localtime` modifier uses the
    /// same zone, so the buckets and the ranges built from them line up.
    public static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    /// The month as a half-open range, ready to use as `PhotoFilter.captureRange`.
    public var interval: Range<Date>? {
        let calendar = Self.calendar
        guard
            let start = calendar.date(from: DateComponents(year: year, month: month)),
            let end = calendar.date(byAdding: .month, value: 1, to: start)
        else {
            return nil
        }
        return start..<end
    }

    /// Counts photos per month for everything the filter matches. The filter's capture
    /// range is ignored, see `PhotoFilter.withoutCaptureRange`.
    public static func fetchTimeline(_ db: Database, filter: PhotoFilter) throws -> [TimelineBucket] {
        let condition = filter.withoutCaptureRange
            .whereClause(extra: ["asset.captureTime IS NOT NULL"])
        return try TimelineBucket.fetchAll(
            db,
            sql: """
                SELECT CAST(strftime('%Y', asset.captureTime, 'localtime') AS INTEGER) AS year,
                       CAST(strftime('%m', asset.captureTime, 'localtime') AS INTEGER) AS month,
                       COUNT(*) AS count
                \(PhotoFilter.source)
                \(condition.sql)
                GROUP BY year, month
                ORDER BY year, month
                """,
            arguments: condition.arguments
        )
    }
}

/// One choice in a filter menu, with the number of photos it would match.
public struct FacetValue: Decodable, Sendable, Hashable, FetchableRecord {
    public var value: String
    public var count: Int
}

/// The cameras, lenses and keywords that occur in a scope: a folder, a collection or the
/// catalog.
public struct FilterFacets: Sendable, Equatable {
    public var cameras: [FacetValue]
    public var lenses: [FacetValue]
    public var keywords: [KeywordSummary]

    public init(cameras: [FacetValue] = [], lenses: [FacetValue] = [], keywords: [KeywordSummary] = []) {
        self.cameras = cameras
        self.lenses = lenses
        self.keywords = keywords
    }

    /// Only the scope of `filter` counts. What the filter bar sets is ignored, so the
    /// menus keep offering every camera and lens of the scope.
    public static func fetch(_ db: Database, scope filter: PhotoFilter = PhotoFilter()) throws -> FilterFacets {
        FilterFacets(
            cameras: try values(db, column: "exif.cameraModel", scope: filter.scope),
            lenses: try values(db, column: "exif.lens", scope: filter.scope),
            keywords: try KeywordSummary.fetch(db, matching: filter.scope)
        )
    }

    /// `column` is one of the fixed names above, never user input.
    private static func values(_ db: Database, column: String, scope: PhotoFilter) throws -> [FacetValue] {
        let condition = scope
            .whereClause(extra: ["\(column) IS NOT NULL", "\(column) <> ''"])
        return try FacetValue.fetchAll(
            db,
            sql: """
                SELECT \(column) AS value, COUNT(*) AS count
                \(PhotoFilter.source)
                \(condition.sql)
                GROUP BY value
                ORDER BY value COLLATE NOCASE
                """,
            arguments: condition.arguments
        )
    }
}
