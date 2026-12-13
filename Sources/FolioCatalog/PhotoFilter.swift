import Foundation
import GRDB

/// The pick or reject mark on a photo, stored in `asset.flag`.
public enum PhotoFlag: Int, Sendable, Codable, CaseIterable, DatabaseValueConvertible {
    case rejected = -1
    case unflagged = 0
    case picked = 1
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
    /// Free text. Every whitespace-separated term must appear in the file name, the folder
    /// path, the camera make or model, the lens, or one of the photo's keywords. SQLite's
    /// LIKE ignores case for ASCII letters only; keywords are compared by their folded
    /// names, so "ägypten" finds "Ägypten".
    public var text: String
    public var cameraModel: String?
    public var lens: String?
    /// Only photos that carry this keyword.
    public var keywordId: Int64?
    /// Half-open range of capture times. Photos without a capture time never match it.
    public var captureRange: Range<Date>?
    /// Photos need at least this many stars. 0 matches every photo.
    public var minimumRating: Int
    /// Only photos with exactly this flag. `.unflagged` means photos without a flag.
    public var flag: PhotoFlag?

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
        flag: PhotoFlag? = nil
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
    }

    /// True when anything besides the scope narrows the result.
    public var narrowsWithinScope: Bool {
        !terms.isEmpty || cameraModel != nil || lens != nil || keywordId != nil
            || captureRange != nil || minimumRating > 0 || flag != nil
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

    var terms: [String] {
        text.split(whereSeparator: \.isWhitespace).map(String.init)
    }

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
        for term in terms {
            let pattern = "%" + Self.escapeLike(term) + "%"
            conditions.append(
                """
                (file.name LIKE ? ESCAPE '\\' OR folder.path LIKE ? ESCAPE '\\'
                 OR exif.cameraMake LIKE ? ESCAPE '\\' OR exif.cameraModel LIKE ? ESCAPE '\\'
                 OR exif.lens LIKE ? ESCAPE '\\'
                 OR asset.id IN (
                    SELECT assetKeyword.assetId FROM assetKeyword
                    JOIN keyword ON keyword.id = assetKeyword.keywordId
                    WHERE keyword.foldedName LIKE ? ESCAPE '\\'))
                """
            )
            let keywordPattern = "%" + Self.escapeLike(Keyword.fold(Keyword.clean(term))) + "%"
            arguments += [pattern, pattern, pattern, pattern, pattern, keywordPattern]
        }
        if let cameraModel {
            conditions.append("exif.cameraModel = ?")
            arguments += [cameraModel]
        }
        if let lens {
            conditions.append("exif.lens = ?")
            arguments += [lens]
        }
        if let keywordId {
            conditions.append("asset.id IN (SELECT assetId FROM assetKeyword WHERE keywordId = ?)")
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
        if let flag {
            conditions.append("asset.flag = ?")
            arguments += [flag.rawValue]
        }
    }

    private static func escapeLike(_ term: String) -> String {
        term
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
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
