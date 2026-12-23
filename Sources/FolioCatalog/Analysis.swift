import Accelerate
import FolioCore
import Foundation
import GRDB

/// A rectangle on the globe, in degrees. It does not reach across the date line.
public struct GeoArea: Codable, Sendable, Hashable {
    public var minLatitude: Double
    public var maxLatitude: Double
    public var minLongitude: Double
    public var maxLongitude: Double

    public init(minLatitude: Double, maxLatitude: Double, minLongitude: Double, maxLongitude: Double) {
        self.minLatitude = minLatitude
        self.maxLatitude = maxLatitude
        self.minLongitude = minLongitude
        self.maxLongitude = maxLongitude
    }
}

/// Where a photo was taken, for the map.
public struct GeoPoint: Decodable, Sendable, Hashable, FetchableRecord {
    public var assetId: Int64
    public var latitude: Double
    public var longitude: Double

    public init(assetId: Int64, latitude: Double, longitude: Double) {
        self.assetId = assetId
        self.latitude = latitude
        self.longitude = longitude
    }

    /// The place of every photo the filter matches that has one. The filter's area
    /// is ignored, see `PhotoFilter.withoutArea`.
    public static func fetch(_ db: Database, filter: PhotoFilter) throws -> [GeoPoint] {
        let condition = filter.withoutArea
            .whereClause(extra: ["exif.gpsLatitude IS NOT NULL", "exif.gpsLongitude IS NOT NULL"])
        return try GeoPoint.fetchAll(
            db,
            sql: """
                SELECT asset.id AS assetId, exif.gpsLatitude AS latitude, exif.gpsLongitude AS longitude
                \(PhotoFilter.source)
                \(condition.sql)
                """,
            arguments: condition.arguments)
    }
}

/// Photos that lie close together on the map, shown as one mark.
public struct GeoCluster: Sendable, Hashable, Identifiable {
    public var id: String
    public var count: Int
    /// The middle of its photos.
    public var latitude: Double
    public var longitude: Double
    /// The smallest rectangle that holds its photos, ready to use as `PhotoFilter.area`.
    public var area: GeoArea

    /// Sorts the points into the cells of a grid. `cellSize` is the edge of a cell in
    /// degrees; points in the same cell become one cluster.
    public static func make(_ points: [GeoPoint], cellSize: Double) -> [GeoCluster] {
        struct Cell: Hashable {
            var row: Int
            var column: Int
        }
        struct Sum {
            var count = 0
            var latitude = 0.0
            var longitude = 0.0
            var area: GeoArea
        }
        let size = max(cellSize, 0.000_001)
        var cells: [Cell: Sum] = [:]
        for point in points {
            let cell = Cell(
                row: Int((point.latitude / size).rounded(.down)), column: Int((point.longitude / size).rounded(.down)))
            var sum =
                cells[cell]
                ?? Sum(
                    area: GeoArea(
                        minLatitude: point.latitude, maxLatitude: point.latitude,
                        minLongitude: point.longitude, maxLongitude: point.longitude))
            sum.count += 1
            sum.latitude += point.latitude
            sum.longitude += point.longitude
            sum.area.minLatitude = min(sum.area.minLatitude, point.latitude)
            sum.area.maxLatitude = max(sum.area.maxLatitude, point.latitude)
            sum.area.minLongitude = min(sum.area.minLongitude, point.longitude)
            sum.area.maxLongitude = max(sum.area.maxLongitude, point.longitude)
            cells[cell] = sum
        }
        return cells.map { cell, sum in
            GeoCluster(
                id: "\(size)|\(cell.row)|\(cell.column)",
                count: sum.count,
                latitude: sum.latitude / Double(sum.count),
                longitude: sum.longitude / Double(sum.count),
                area: sum.area)
        }
        .sorted { $0.id < $1.id }
    }
}

/// What looking at a photo's thumbnail found: a feature print to compare pictures by,
/// and the number of faces. `PhotoAnalyzer` fills the table in the background once
/// the user has asked for it; the catalog works without it.
public enum PhotoAnalysis {
    static let enabledKey = "analysis.enabled"

    public struct Pending: Decodable, Sendable, Hashable, FetchableRecord {
        public var assetId: Int64
        public var uuid: String
    }

    public static func isEnabled(_ db: Database) throws -> Bool {
        try CatalogSetting.value(db, key: enabledKey) == "1"
    }

    public static func setEnabled(_ db: Database, _ enabled: Bool) throws {
        try CatalogSetting.set(db, key: enabledKey, value: enabled ? "1" : "0")
    }

    /// Photos that were not looked at yet.
    public static func pending(_ db: Database, limit: Int) throws -> [Pending] {
        try Pending.fetchAll(
            db,
            sql: """
                SELECT asset.id AS assetId, asset.uuid FROM asset
                WHERE NOT EXISTS (SELECT 1 FROM analysis WHERE analysis.assetId = asset.id)
                ORDER BY asset.id LIMIT ?
                """,
            arguments: [limit])
    }

    public static func pendingCount(_ db: Database) throws -> Int {
        try Int.fetchOne(
            db,
            sql: "SELECT COUNT(*) FROM asset WHERE NOT EXISTS (SELECT 1 FROM analysis WHERE analysis.assetId = asset.id)"
        ) ?? 0
    }

    public static func analysedCount(_ db: Database) throws -> Int {
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM analysis") ?? 0
    }

    /// How many photos show at least one face.
    public static func withFacesCount(_ db: Database) throws -> Int {
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM analysis WHERE faceCount > 0") ?? 0
    }

    /// `featurePrint` is nil for a photo whose thumbnail could not be read: it counts
    /// as looked at and is never similar to anything.
    public static func save(_ db: Database, assetId: Int64, featurePrint: Data?, faceCount: Int) throws {
        try db.execute(
            sql: """
                INSERT INTO analysis (assetId, featurePrint, faceCount) VALUES (?, ?, ?)
                ON CONFLICT(assetId) DO UPDATE SET featurePrint = excluded.featurePrint, faceCount = excluded.faceCount
                """,
            arguments: [assetId, featurePrint, faceCount])
    }

    /// Photos whose picture changed are looked at again.
    public static func forget(_ db: Database, assetIds: [Int64]) throws {
        try assetIds.forEachChunk { chunk in
            try db.execute(
                sql: "DELETE FROM analysis WHERE assetId IN (\(databaseQuestionMarks(count: chunk.count)))",
                arguments: StatementArguments(chunk))
        }
    }

    public static func faceCount(_ db: Database, assetId: Int64) throws -> Int? {
        try Int.fetchOne(db, sql: "SELECT faceCount FROM analysis WHERE assetId = ?", arguments: [assetId])
    }

    /// Forgets everything, e.g. to look at all photos again.
    public static func removeAll(_ db: Database) throws {
        try db.execute(sql: "DELETE FROM analysis")
    }

    // MARK: Feature prints

    /// Packs a feature vector into one byte per element. Only its direction counts
    /// for the comparison, so each vector is scaled to use the whole range.
    public static func pack(_ vector: [Float]) -> Data {
        let peak = vector.reduce(Float(0)) { max($0, abs($1)) }
        guard peak > 0 else { return Data(count: vector.count) }
        return Data(vector.map { UInt8(bitPattern: Int8(($0 / peak * 127).rounded())) })
    }

    /// The cosine of the angle between two packed vectors: 1 for the same direction.
    static func similarity(_ a: Data, _ b: Data) -> Double {
        guard a.count == b.count, !a.isEmpty else { return -1 }
        var dot = 0
        var lengthA = 0
        var lengthB = 0
        a.withUnsafeBytes { (rawA: UnsafeRawBufferPointer) in
            b.withUnsafeBytes { (rawB: UnsafeRawBufferPointer) in
                let x = rawA.bindMemory(to: Int8.self)
                let y = rawB.bindMemory(to: Int8.self)
                for index in 0..<x.count {
                    let p = Int(x[index])
                    let q = Int(y[index])
                    dot += p * q
                    lengthA += p * p
                    lengthB += q * q
                }
            }
        }
        guard lengthA > 0, lengthB > 0 else { return -1 }
        return Double(dot) / (Double(lengthA).squareRoot() * Double(lengthB).squareRoot())
    }

    /// How alike two pictures must be to count as similar. Measured on a few dozen
    /// photographs: different subjects come to 0.2 … 0.6, the same kind of subject
    /// (two flowers, two birds) to 0.7 … 0.8, and near-identical shots lie above 0.9.
    /// The value has not been tuned against a large library yet.
    public static let defaultMinimumSimilarity = 0.7

    /// The photos that look most like `assetId`, the most similar first, without the
    /// photo itself. Empty if the photo has no feature print.
    public static func similar(
        _ db: Database, to assetId: Int64, limit: Int = 60,
        minimumSimilarity: Double = PhotoAnalysis.defaultMinimumSimilarity
    ) throws -> [(assetId: Int64, similarity: Double)] {
        guard
            let reference = try Data.fetchOne(
                db, sql: "SELECT featurePrint FROM analysis WHERE assetId = ?", arguments: [assetId])
        else { return [] }
        // One pair at a time: with a single reference that is faster than `PrintMatrix`
        // (57 against 97 ms for 100,000 photos, release build).
        var found: [(assetId: Int64, similarity: Double)] = []
        let rows = try Row.fetchCursor(
            db, sql: "SELECT assetId, featurePrint FROM analysis WHERE featurePrint IS NOT NULL AND assetId <> ?",
            arguments: [assetId])
        while let row = try rows.next() {
            let other: Data = row[1]
            let value = similarity(reference, other)
            if value >= minimumSimilarity { found.append((row[0], value)) }
        }
        found.sort { $0.similarity > $1.similarity }
        return Array(found.prefix(limit))
    }
}

/// Feature prints as rows of unit length, so that one matrix product gives the cosine of
/// every pair: for comparing many prints with many, as the suggestions for a person do.
/// In a made-up library of 100,000 photos with 60,000 faces, the suggestions for a
/// person named on 50 faces took 0.94 s pair by pair and 0.08 s this way (release
/// build); the time grows with every face named. With a single reference, comparing
/// pair by pair is faster.
struct PrintMatrix {
    let length: Int
    private(set) var rows = 0
    private(set) var values: [Float] = []

    init(length: Int) {
        self.length = length
    }

    /// Adds a print. False, and nothing added, for a print of another length or one
    /// without a direction.
    @discardableResult
    mutating func append(_ print: Data) -> Bool {
        guard print.count == length, length > 0 else { return false }
        let start = values.count
        print.withUnsafeBytes { raw in
            values.append(contentsOf: raw.bindMemory(to: Int8.self).lazy.map(Float.init))
        }
        var sum: Float = 0
        values.withUnsafeMutableBufferPointer { buffer in
            let row = buffer.baseAddress! + start
            vDSP_svesq(row, 1, &sum, vDSP_Length(length))
            if sum > 0 {
                var scale = 1 / sum.squareRoot()
                vDSP_vsmul(row, 1, &scale, row, 1, vDSP_Length(length))
            }
        }
        guard sum > 0 else {
            values.removeLast(length)
            return false
        }
        rows += 1
        return true
    }

    mutating func removeAll() {
        rows = 0
        values.removeAll(keepingCapacity: true)
    }

    /// For each row, the highest cosine with a row of `self`.
    func best(of others: PrintMatrix) -> [Float] {
        guard rows > 0, others.rows > 0, others.length == length else { return [] }
        // others (n × length) × selfᵀ (length × rows) = n × rows.
        var transposed = [Float](repeating: 0, count: values.count)
        vDSP_mtrans(values, 1, &transposed, 1, vDSP_Length(length), vDSP_Length(rows))
        var products = [Float](repeating: 0, count: others.rows * rows)
        vDSP_mmul(
            others.values, 1, transposed, 1, &products, 1,
            vDSP_Length(others.rows), vDSP_Length(rows), vDSP_Length(length))
        return (0..<others.rows).map { row in
            var maximum: Float = 0
            products.withUnsafeBufferPointer { buffer in
                vDSP_maxv(buffer.baseAddress! + row * rows, 1, &maximum, vDSP_Length(rows))
            }
            return maximum
        }
    }

    /// Reads rows of an id and a print and returns the ids whose print comes to at least
    /// `minimum` with one of the rows of `self`, with that cosine. Prints of another
    /// length or without a direction are left out.
    func bestMatches(_ cursor: RowCursor, minimum: Double, chunk: Int = 2048) throws
        -> [(id: Int64, similarity: Double)]
    {
        var found: [(id: Int64, similarity: Double)] = []
        var batch = PrintMatrix(length: length)
        var ids: [Int64] = []
        func compare() {
            for (id, value) in zip(ids, best(of: batch)) where Double(value) >= minimum {
                found.append((id, Double(value)))
            }
            batch.removeAll()
            ids.removeAll(keepingCapacity: true)
        }
        while let row = try cursor.next() {
            if batch.append(row[1]) { ids.append(row[0]) }
            if batch.rows == chunk { compare() }
        }
        compare()
        return found
    }
}
