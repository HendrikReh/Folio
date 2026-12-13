import Foundation
import GRDB

/// The pick or reject mark on a photo, stored in `asset.flag`.
public enum PhotoFlag: Int, Sendable, Codable, CaseIterable, DatabaseValueConvertible {
    case rejected = -1
    case unflagged = 0
    case picked = 1
}

/// What the filter bar and the timeline narrow the grid to. All parts combine with AND.
public struct PhotoFilter: Sendable, Equatable {
    public var folderId: Int64?
    /// Free text. Every whitespace-separated term must appear in the file name, the folder
    /// path, the camera make or model, or the lens. SQLite's LIKE ignores case for ASCII
    /// letters only.
    public var text: String
    public var cameraModel: String?
    public var lens: String?
    /// Half-open range of capture times. Photos without a capture time never match it.
    public var captureRange: Range<Date>?
    /// Photos need at least this many stars. 0 matches every photo.
    public var minimumRating: Int
    /// Only photos with exactly this flag. `.unflagged` means photos without a flag.
    public var flag: PhotoFlag?

    public init(
        folderId: Int64? = nil,
        text: String = "",
        cameraModel: String? = nil,
        lens: String? = nil,
        captureRange: Range<Date>? = nil,
        minimumRating: Int = 0,
        flag: PhotoFlag? = nil
    ) {
        self.folderId = folderId
        self.text = text
        self.cameraModel = cameraModel
        self.lens = lens
        self.captureRange = captureRange
        self.minimumRating = minimumRating
        self.flag = flag
    }

    /// True when anything besides the folder narrows the result.
    public var narrowsWithinFolder: Bool {
        !terms.isEmpty || cameraModel != nil || lens != nil || captureRange != nil
            || minimumRating > 0 || flag != nil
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

        if let folderId {
            conditions.append("file.folderId = ?")
            arguments += [folderId]
        }
        for term in terms {
            let pattern = "%" + Self.escapeLike(term) + "%"
            conditions.append(
                """
                (file.name LIKE ? ESCAPE '\\' OR folder.path LIKE ? ESCAPE '\\'
                 OR exif.cameraMake LIKE ? ESCAPE '\\' OR exif.cameraModel LIKE ? ESCAPE '\\'
                 OR exif.lens LIKE ? ESCAPE '\\')
                """
            )
            arguments += [pattern, pattern, pattern, pattern, pattern]
        }
        if let cameraModel {
            conditions.append("exif.cameraModel = ?")
            arguments += [cameraModel]
        }
        if let lens {
            conditions.append("exif.lens = ?")
            arguments += [lens]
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

        let sql = conditions.isEmpty ? "" : " WHERE " + conditions.joined(separator: " AND ")
        return (sql, arguments)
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

/// The cameras and lenses that occur in a folder, or in the whole catalog.
public struct FilterFacets: Sendable, Equatable {
    public var cameras: [FacetValue]
    public var lenses: [FacetValue]

    public init(cameras: [FacetValue] = [], lenses: [FacetValue] = []) {
        self.cameras = cameras
        self.lenses = lenses
    }

    public static func fetch(_ db: Database, folderId: Int64?) throws -> FilterFacets {
        FilterFacets(
            cameras: try values(db, column: "exif.cameraModel", folderId: folderId),
            lenses: try values(db, column: "exif.lens", folderId: folderId)
        )
    }

    /// `column` is one of the fixed names above, never user input.
    private static func values(_ db: Database, column: String, folderId: Int64?) throws -> [FacetValue] {
        let condition = PhotoFilter(folderId: folderId)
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
