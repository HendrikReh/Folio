import FolioCore
import Foundation
import GRDB

/// An app photos go to from Folio: which app it is, what it gets, and where the files
/// lie that come of it. A RAW developer such as DxO PureRAW gets the original and writes
/// a result of its own; an image editor such as Affinity gets a TIFF of the developed
/// photo and saves into it.
public struct ExternalDeveloper: Codable, Sendable, Hashable, Identifiable, FetchableRecord,
    MutablePersistableRecord
{
    public static let databaseTableName = "externalDeveloper"

    /// What the app is given to open.
    public enum Input: String, Codable, Sendable, CaseIterable, DatabaseValueConvertible {
        /// The original as it came from the camera. The app writes results of its own,
        /// which Folio collects.
        case original
        /// A 16-bit TIFF Folio writes of the photo as developed, see `EditedCopy`.
        case developed
    }

    /// Where a developer writes the result of an original, or Folio the TIFF for an
    /// image editor.
    public enum OutputKind: String, Codable, Sendable, CaseIterable, DatabaseValueConvertible {
        /// A folder inside the original's folder; `outputPath` is its name.
        case subfolder
        /// The original's own folder.
        case besideOriginal = "beside"
        /// One folder for everything; `outputPath` is its absolute path.
        case fixedFolder = "folder"
    }

    /// A file type a developer can write.
    public enum ResultType: String, Sendable, CaseIterable {
        case dng, tiff, jpeg

        public var extensions: Set<String> {
            switch self {
            case .dng: ["dng"]
            case .tiff: ["tif", "tiff"]
            case .jpeg: ["jpg", "jpeg"]
            }
        }
    }

    public var id: Int64?
    public var name: String
    /// Path of the app bundle.
    public var appPath: String
    public var input: Input
    public var outputKind: OutputKind
    public var outputPath: String
    /// The result types, by raw value and separated by commas. Without a meaning for an
    /// image editor.
    public var resultTypes: String

    public static let defaultSubfolder = "DxO"

    /// Set in the catalog once it was looked at for PureRAW, so a developer the user
    /// removed does not come back at the next launch.
    public static let seededKey = "externalDevelopersSeeded"
    /// The same for the image editor.
    public static let editorSeededKey = "externalEditorsSeeded"

    public init(
        id: Int64? = nil,
        name: String,
        appPath: String,
        input: Input = .original,
        outputKind: OutputKind = .subfolder,
        outputPath: String = ExternalDeveloper.defaultSubfolder,
        types: Set<ResultType> = Set(ResultType.allCases)
    ) {
        self.id = id
        self.name = name
        self.appPath = appPath
        self.input = input
        self.outputKind = outputKind
        self.outputPath = outputPath
        self.resultTypes = ""
        self.types = types
    }

    /// `input` may be missing: what a catalog noted at its last sync with the shared list
    /// can be from Folio 0.11.0 or earlier.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int64.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        appPath = try c.decode(String.self, forKey: .appPath)
        input = try c.decodeIfPresent(Input.self, forKey: .input) ?? .original
        outputKind = try c.decode(OutputKind.self, forKey: .outputKind)
        outputPath = try c.decode(String.self, forKey: .outputPath)
        resultTypes = try c.decode(String.self, forKey: .resultTypes)
    }

    public mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }

    public var types: Set<ResultType> {
        get { Set(resultTypes.split(separator: ",").compactMap { ResultType(rawValue: String($0)) }) }
        set { resultTypes = ResultType.allCases.filter(newValue.contains).map(\.rawValue).joined(separator: ",") }
    }

    /// True if a file with this extension can be a result of this developer.
    public func accepts(extension pathExtension: String) -> Bool {
        let lowered = pathExtension.lowercased()
        return types.contains { $0.extensions.contains(lowered) }
    }

    /// True if this app wrote a file that names `software` as its program. The version does
    /// not count: PureRAW 4 may be installed today and PureRAW 3 have written the file.
    public func wrote(_ software: String) -> Bool {
        Self.isProgram((appPath as NSString).lastPathComponent.replacingOccurrences(of: ".app", with: ""), in: software)
    }

    /// The same for DxO PureRAW, whether it is set up or not.
    public static func isPureRAW(_ software: String) -> Bool {
        isProgram("DxO PureRAW", in: software)
    }

    private static func isProgram(_ program: String, in software: String) -> Bool {
        var words = program.lowercased().split(separator: " ")
        while let last = words.last, last.allSatisfy({ $0.isNumber || $0 == "." }) { words.removeLast() }
        return !words.isEmpty && software.lowercased().split(separator: " ").starts(with: words)
    }

    /// The folder in which the result of an original in `directory` is expected, or the
    /// one for the TIFF of a photo in `directory`.
    public func outputFolder(forOriginalIn directory: URL) -> URL {
        switch outputKind {
        case .besideOriginal: directory
        case .subfolder:
            outputPath.isEmpty ? directory : directory.appending(path: outputPath, directoryHint: .isDirectory)
        case .fixedFolder: URL(filePath: outputPath, directoryHint: .isDirectory)
        }
    }

    public static func fetchAll(_ db: Database) throws -> [ExternalDeveloper] {
        try ExternalDeveloper.order(Column("name").collating(.localizedCaseInsensitiveCompare), Column("id"))
            .fetchAll(db)
    }

    /// The developer with this id, or the one whose name contains `name` if exactly
    /// one does (case does not count).
    public static func find(_ db: Database, named name: String) throws -> ExternalDeveloper? {
        let all = try fetchAll(db)
        let folded = name.lowercased()
        if let exact = all.first(where: { $0.name.lowercased() == folded }) { return exact }
        let matches = all.filter { $0.name.lowercased().contains(folded) }
        return matches.count == 1 ? matches[0] : nil
    }
}

/// An original that was handed to a developer, as far as the catalog still waits for
/// what comes back. Entries go when their time is up, see `expire`.
public struct ExternalHandoff: LocatedFile, Decodable, Sendable, Hashable, FetchableRecord {
    public var id: Int64
    public var assetId: Int64
    public var developerId: Int64
    public var sentAt: Date
    public var collectedAt: Date?
    public var volumeUUID: String
    public var folderPath: String
    public var fileName: String
    public var captureTime: Date?

    /// An entry without a result is given up after this long.
    public static let lifetime: TimeInterval = 7 * 86_400
    /// After the first result an entry stays this long, for a second file of the same
    /// run, e.g. a JPEG next to the DNG.
    public static let lingerTime: TimeInterval = 600

    /// Notes that these originals went to the developer. Sending one again starts its
    /// wait afresh.
    public static func record(_ db: Database, assetIds: [Int64], developerId: Int64, at date: Date = .now) throws {
        let statement = try db.cachedStatement(
            sql: """
                INSERT INTO externalHandoff (assetId, developerId, sentAt) VALUES (?, ?, ?)
                ON CONFLICT(assetId, developerId) DO UPDATE SET sentAt = excluded.sentAt, collectedAt = NULL
                """)
        for assetId in assetIds {
            try statement.execute(arguments: [assetId, developerId, date])
        }
    }

    /// Every entry with where its original lives.
    public static func fetchAll(_ db: Database) throws -> [ExternalHandoff] {
        try ExternalHandoff.fetchAll(
            db,
            sql: """
                SELECT externalHandoff.id, externalHandoff.assetId, externalHandoff.developerId,
                       externalHandoff.sentAt, externalHandoff.collectedAt,
                       \(FileLocation.columns),
                       asset.captureTime
                FROM externalHandoff
                JOIN asset ON asset.id = externalHandoff.assetId
                \(FileLocation.joins)
                ORDER BY externalHandoff.id
                """)
    }

    public static func markCollected(_ db: Database, ids: [Int64], at date: Date = .now) throws {
        try ids.forEachChunk { chunk in
            try db.execute(
                sql: """
                    UPDATE externalHandoff SET collectedAt = ?
                    WHERE collectedAt IS NULL AND id IN (\(databaseQuestionMarks(count: chunk.count)))
                    """,
                arguments: [date] + StatementArguments(chunk))
        }
    }

    /// Removes entries whose time is up: sent long ago without a result, or served.
    /// Returns how many were given up without a result.
    @discardableResult
    public static func expire(_ db: Database, now: Date = .now) throws -> Int {
        try db.execute(
            sql: "DELETE FROM externalHandoff WHERE collectedAt IS NOT NULL AND collectedAt < ?",
            arguments: [now.addingTimeInterval(-lingerTime)])
        try db.execute(
            sql: "DELETE FROM externalHandoff WHERE collectedAt IS NULL AND sentAt < ?",
            arguments: [now.addingTimeInterval(-lifetime)])
        return db.changesCount
    }

    /// Stops waiting for everything.
    @discardableResult
    public static func removeAll(_ db: Database) throws -> Int {
        try db.execute(sql: "DELETE FROM externalHandoff")
        return db.changesCount
    }
}

/// How many originals are out, for the status line and the folder watcher.
public struct HandoffSummary: Decodable, Sendable, Equatable, FetchableRecord {
    /// Entries without a result so far.
    public var waiting: Int
    /// All entries, including those that linger after their first result.
    public var open: Int

    public init(waiting: Int = 0, open: Int = 0) {
        self.waiting = waiting
        self.open = open
    }

    public static func fetch(_ db: Database) throws -> HandoffSummary {
        try HandoffSummary.fetchOne(
            db,
            sql: """
                SELECT COALESCE(SUM(collectedAt IS NULL), 0) AS waiting, COUNT(*) AS open FROM externalHandoff
                """) ?? HandoffSummary()
    }
}

/// A photo to hand out, resolved to the original it was developed from.
public struct HandoffOriginal: LocatedFile, Decodable, Sendable, Hashable, FetchableRecord {
    public var assetId: Int64
    public var volumeUUID: String
    public var folderPath: String
    public var fileName: String

    /// The originals behind the photos: for a photo an external developer or an image
    /// editor made, the photo at the start of the chain (RAW, DNG, TIFF), as long as the
    /// catalog still has it. Each original once.
    public static func fetch(_ db: Database, assetIds: [Int64]) throws -> [HandoffOriginal] {
        var originals: [HandoffOriginal] = []
        var seen = Set<Int64>()
        try assetIds.forEachChunk { chunk in
            let rows = try HandoffOriginal.fetchAll(
                db,
                sql: """
                    WITH RECURSIVE chain(chosen, id, depth) AS (
                        SELECT id, id, 0 FROM asset WHERE id IN (\(databaseQuestionMarks(count: chunk.count)))
                        UNION ALL
                        -- The limit is for photos that name each other.
                        SELECT chain.chosen, asset.derivedFromId, chain.depth + 1
                        FROM chain JOIN asset ON asset.id = chain.id
                        WHERE asset.derivedFromId IS NOT NULL AND chain.depth < 10
                    ),
                    -- With MAX, SQLite takes the other columns from the row that has it.
                    origin AS (SELECT id, MAX(depth) FROM chain GROUP BY chosen)
                    SELECT DISTINCT asset.id AS assetId, \(FileLocation.columns)
                    FROM origin
                    JOIN asset ON asset.id = origin.id
                    \(FileLocation.joins)
                    ORDER BY folder.path, file.name
                    """,
                arguments: StatementArguments(chunk))
            originals += rows.filter { seen.insert($0.assetId).inserted }
        }
        return originals
    }
}

/// A photo a result can belong to, or that can be a result itself.
public struct ResultOriginal: LocatedFile, Decodable, Sendable, Hashable, FetchableRecord {
    public var assetId: Int64
    public var volumeUUID: String
    public var folderPath: String
    public var fileName: String
    public var captureTime: Date?
    /// When the file was last changed.
    public var mtime: Date

    /// Every photo that was not developed from another one.
    public static func fetchAll(_ db: Database) throws -> [ResultOriginal] {
        try ResultOriginal.fetchAll(
            db,
            sql: """
                SELECT asset.id AS assetId, \(FileLocation.columns), asset.captureTime, file.mtime
                FROM asset
                \(FileLocation.joins)
                WHERE asset.derivedFromId IS NULL
                """)
    }
}

/// What the catalog knows about one file, to tell results that are in already.
public struct CatalogFile: Decodable, Sendable, Hashable, FetchableRecord {
    public var assetId: Int64
    public var name: String
    public var size: Int64
    public var mtime: Date
    public var derivedFromId: Int64?
    /// True for a TIFF an image editor saves into, see `EditedCopy`.
    public var isEditedCopy: Bool

    /// The files of one folder by name.
    public static func fetch(_ db: Database, volumeUUID: String, folderPath: String) throws -> [String: CatalogFile] {
        let files = try CatalogFile.fetchAll(
            db,
            sql: """
                SELECT asset.id AS assetId, file.name, file.size, file.mtime, asset.derivedFromId,
                       EXISTS(SELECT 1 FROM editedCopy WHERE editedCopy.assetId = asset.id) AS isEditedCopy
                FROM asset
                \(FileLocation.joins)
                WHERE volume.uuid = ? AND folder.path = ?
                """,
            arguments: [volumeUUID, folderPath])
        return Dictionary(files.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
    }
}

/// Small facts the catalog keeps about itself.
public enum CatalogSetting {
    public static func value(_ db: Database, key: String) throws -> String? {
        try String.fetchOne(db, sql: "SELECT value FROM setting WHERE key = ?", arguments: [key])
    }

    public static func set(_ db: Database, key: String, value: String) throws {
        try db.execute(
            sql: "INSERT INTO setting (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
            arguments: [key, value])
    }
}
