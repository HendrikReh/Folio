import FolioCore
import Foundation
import GRDB

/// People and their faces. The analysis keeps every face it finds (`face`: where on the
/// picture, a feature print of it), and the user names them; a name becomes a
/// `person`. Folio suggests which faces might show a person, by how alike their feature
/// prints are, but never names a face by itself.
public enum People {
    static func create(_ db: Database) throws {
        try db.create(table: "person") { t in
            t.autoIncrementedPrimaryKey("id")
            t.column("name", .text).notNull()
            // The name folded for comparison, see `Keyword.fold`.
            t.column("foldedName", .text).notNull().unique()
        }
        try db.create(table: "face") { t in
            t.autoIncrementedPrimaryKey("id")
            t.column("assetId", .integer).notNull().references("asset", onDelete: .cascade)
            // In shares of the picture as grid and loupe show it, from the top left.
            t.column("x", .double).notNull()
            t.column("y", .double).notNull()
            t.column("w", .double).notNull()
            t.column("h", .double).notNull()
            t.column("featurePrint", .blob)
            t.column("personId", .integer).references("person", onDelete: .setNull)
        }
        try db.create(index: "face_on_assetId", on: "face", columns: ["assetId"])
        try db.create(index: "face_on_personId", on: "face", columns: ["personId"])
        // "This is not that person": never suggested again.
        try db.create(table: "faceRejection") { t in
            t.column("faceId", .integer).notNull().references("face", onDelete: .cascade)
            t.column("personId", .integer).notNull().references("person", onDelete: .cascade)
            t.primaryKey(["faceId", "personId"])
        }
        // Whether the analysis has kept the faces of the photo, not only counted them.
        try db.alter(table: "analysis") { t in
            t.add(column: "facesKept", .boolean).notNull().defaults(to: false)
        }
        try SearchIndex.addPeople(db)
    }

    /// How alike a face must be to a person's named faces to be offered as that person
    /// in the loupe. Feature prints describe pictures in general, not faces in
    /// particular; the value was set from a few dozen faces of one family, not tuned.
    public static let defaultMinimumSimilarity = 0.8

    public static func count(_ db: Database) throws -> Int {
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM person") ?? 0
    }

    public static func faceCount(_ db: Database) throws -> Int {
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM face") ?? 0
    }

    public static func unnamedFaceCount(_ db: Database) throws -> Int {
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM face WHERE personId IS NULL") ?? 0
    }
}

/// Someone whose face was named.
public struct PersonSummary: Decodable, Sendable, Hashable, Identifiable, FetchableRecord {
    public var id: Int64
    public var name: String
    /// The photos with a face named as this person.
    public var photoCount: Int

    public init(id: Int64, name: String, photoCount: Int) {
        self.id = id
        self.name = name
        self.photoCount = photoCount
    }

    /// Everyone, by name, also people no face is named as any more.
    public static func fetchAll(_ db: Database) throws -> [PersonSummary] {
        try PersonSummary.fetchAll(
            db,
            sql: """
                SELECT person.id, person.name,
                    (SELECT COUNT(DISTINCT face.assetId) FROM face WHERE face.personId = person.id) AS photoCount
                FROM person
                """
        )
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

/// A face on a photo, where it is, and whom it shows if it was named.
public struct FaceInfo: Decodable, Sendable, Hashable, Identifiable, FetchableRecord {
    public var id: Int64
    public var assetId: Int64
    public var x: Double
    public var y: Double
    public var w: Double
    public var h: Double
    public var personId: Int64?
    public var personName: String?
    /// The photo's, to find its previews by.
    public var assetUUID: String

    /// In shares of the picture, from the top left.
    public var rect: CGRect { CGRect(x: x, y: y, width: w, height: h) }

    static let selection = """
        SELECT face.id, face.assetId, face.x, face.y, face.w, face.h, face.personId, person.name AS personName,
            asset.uuid AS assetUUID
        FROM face JOIN asset ON asset.id = face.assetId LEFT JOIN person ON person.id = face.personId
        """

    /// The faces of one photo, from left to right.
    public static func fetch(_ db: Database, assetId: Int64) throws -> [FaceInfo] {
        try FaceInfo.fetchAll(db, sql: selection + " WHERE face.assetId = ? ORDER BY face.x", arguments: [assetId])
    }
}

/// A named face: whom it shows and where, in shares of the picture as grid and loupe
/// show it, from the top left. What a sidecar or an export says about people, and what
/// a file brings along on import (`People.adopt`).
public struct NamedFace: Sendable, Hashable {
    public var name: String
    public var rect: CGRect

    public init(name: String, rect: CGRect) {
        self.name = name
        self.rect = rect
    }

    /// The named faces of one photo, from left to right.
    public static func fetch(_ db: Database, assetId: Int64) throws -> [NamedFace] {
        try Row.fetchAll(
            db,
            sql: """
                SELECT person.name, face.x, face.y, face.w, face.h FROM face
                JOIN person ON person.id = face.personId
                WHERE face.assetId = ? ORDER BY face.x, face.id
                """,
            arguments: [assetId]
        ).map { row in
            NamedFace(name: row[0], rect: CGRect(x: row[1] as Double, y: row[2], width: row[3] as Double, height: row[4]))
        }
    }
}

/// A face that might show a person, and how alike it is to that person's named faces.
public struct FaceSuggestion: Sendable, Hashable, Identifiable {
    public var face: FaceInfo
    public var personId: Int64
    public var personName: String
    public var similarity: Double

    public var id: Int64 { face.id }
}

extension People {
    // MARK: Faces from the analysis

    /// A face as the analysis found it.
    public struct FoundFace: Sendable, Equatable {
        public var rect: CGRect
        public var featurePrint: Data?

        public init(rect: CGRect, featurePrint: Data?) {
            self.rect = rect
            self.featurePrint = featurePrint
        }
    }

    /// Keeps the faces the analysis found on a photo. Named faces stay as they are; a
    /// found face that lies mostly on one of them is the same face and is left out, but
    /// gives its feature print to a named face that came from a file without one
    /// (`adopt`). Unnamed faces from before are replaced.
    public static func keep(_ db: Database, assetId: Int64, faces: [FoundFace]) throws {
        try db.execute(sql: "DELETE FROM face WHERE assetId = ? AND personId IS NULL", arguments: [assetId])
        let named = try FaceInfo.fetch(db, assetId: assetId)
        for face in faces {
            if let same = named.first(where: { overlap($0.rect, face.rect) > 0.4 }) {
                if let print = face.featurePrint {
                    try db.execute(
                        sql: "UPDATE face SET featurePrint = ? WHERE id = ? AND featurePrint IS NULL",
                        arguments: [print, same.id])
                }
                continue
            }
            let r = face.rect
            try db.execute(
                sql: "INSERT INTO face (assetId, x, y, w, h, featurePrint) VALUES (?, ?, ?, ?, ?, ?)",
                arguments: [assetId, r.minX, r.minY, r.width, r.height, face.featurePrint])
        }
        try db.execute(
            sql: "UPDATE analysis SET facesKept = 1, faceCount = ? WHERE assetId = ?",
            arguments: [max(faces.count, named.count), assetId])
    }

    public static func fileName(_ db: Database, assetId: Int64) throws -> String? {
        try String.fetchOne(
            db, sql: "SELECT file.name FROM asset JOIN file ON file.id = asset.fileId WHERE asset.id = ?",
            arguments: [assetId])
    }

    /// Notes that the faces of a photo need not be looked for again, without changing them.
    public static func markFacesKept(_ db: Database, assetId: Int64) throws {
        try db.execute(sql: "UPDATE analysis SET facesKept = 1 WHERE assetId = ?", arguments: [assetId])
    }

    /// Intersection over union.
    static func overlap(_ a: CGRect, _ b: CGRect) -> Double {
        let common = a.intersection(b)
        guard !common.isNull else { return 0 }
        let shared = common.width * common.height
        let union = a.width * a.height + b.width * b.height - shared
        return union > 0 ? shared / union : 0
    }

    /// Analysed photos with faces whose faces were only counted: catalogs analysed
    /// before faces were kept. Their faces are looked for again.
    public static func pendingFaces(_ db: Database, limit: Int) throws -> [PhotoAnalysis.Pending] {
        try PhotoAnalysis.Pending.fetchAll(
            db,
            sql: """
                SELECT asset.id AS assetId, asset.uuid FROM asset
                JOIN analysis ON analysis.assetId = asset.id
                WHERE analysis.faceCount > 0 AND NOT analysis.facesKept
                ORDER BY asset.id LIMIT ?
                """,
            arguments: [limit])
    }

    public static func pendingFacesCount(_ db: Database) throws -> Int {
        try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM analysis WHERE faceCount > 0 AND NOT facesKept") ?? 0
    }

    // MARK: Naming

    /// Names a face, creating the person if there is none of that name (case does not
    /// count). Returns the person's id, nil for an empty name.
    @discardableResult
    public static func name(_ db: Database, faceId: Int64, as typed: String) throws -> Int64? {
        guard let personId = try person(db, named: typed) else { return nil }
        try name(db, faceIds: [faceId], personId: personId)
        return personId
    }

    /// The id of the person of that name (case does not count), created if there is
    /// none. Nil for an empty name.
    static func person(_ db: Database, named typed: String) throws -> Int64? {
        let clean = Keyword.clean(typed)
        guard !clean.isEmpty else { return nil }
        let folded = Keyword.fold(clean)
        if let existing = try Int64.fetchOne(db, sql: "SELECT id FROM person WHERE foldedName = ?", arguments: [folded]) {
            return existing
        }
        try db.execute(sql: "INSERT INTO person (name, foldedName) VALUES (?, ?)", arguments: [clean, folded])
        return db.lastInsertedRowID
    }

    /// Takes over the named faces a file or its sidecar brings along, as the import
    /// does with ratings: they fill what Folio has not named. A person named on the
    /// photo already stays as they are; an unnamed face that lies mostly on the region
    /// gets the name; otherwise the face is added, without a feature print until the
    /// analysis finds it there (`keep`). Nothing is ever unnamed or removed.
    public static func adopt(_ db: Database, assetId: Int64, faces: [NamedFace]) throws {
        guard !faces.isEmpty else { return }
        var present = Set(
            try String.fetchAll(
                db,
                sql: "SELECT person.foldedName FROM face JOIN person ON person.id = face.personId WHERE face.assetId = ?",
                arguments: [assetId]))
        let picture = CGRect(x: 0, y: 0, width: 1, height: 1)
        for face in faces {
            let rect = face.rect.intersection(picture)
            let folded = Keyword.fold(Keyword.clean(face.name))
            guard !rect.isNull, rect.width > 0, rect.height > 0, !folded.isEmpty, !present.contains(folded),
                let personId = try person(db, named: face.name)
            else { continue }
            present.insert(folded)
            let unnamed = try FaceInfo.fetch(db, assetId: assetId).filter { $0.personId == nil }
            if let match = unnamed.max(by: { overlap($0.rect, rect) < overlap($1.rect, rect) }),
                overlap(match.rect, rect) > 0.4
            {
                try name(db, faceIds: [match.id], personId: personId)
            } else {
                try db.execute(
                    sql: "INSERT INTO face (assetId, x, y, w, h, personId) VALUES (?, ?, ?, ?, ?, ?)",
                    arguments: [assetId, rect.minX, rect.minY, rect.width, rect.height, personId])
            }
        }
    }

    /// Names faces as a person who exists.
    public static func name(_ db: Database, faceIds: [Int64], personId: Int64) throws {
        let update = try db.cachedStatement(sql: "UPDATE face SET personId = ? WHERE id = ?")
        let forgive = try db.cachedStatement(sql: "DELETE FROM faceRejection WHERE faceId = ? AND personId = ?")
        for faceId in faceIds {
            try update.execute(arguments: [personId, faceId])
            try forgive.execute(arguments: [faceId, personId])
        }
    }

    /// Takes the name off a face. The person stays.
    public static func unname(_ db: Database, faceId: Int64) throws {
        try db.execute(sql: "UPDATE face SET personId = NULL WHERE id = ?", arguments: [faceId])
    }

    /// "This is not that person": the face loses the name if it had it, and is not
    /// suggested as that person again.
    public static func reject(_ db: Database, faceIds: [Int64], personId: Int64) throws {
        let unname = try db.cachedStatement(sql: "UPDATE face SET personId = NULL WHERE id = ? AND personId = ?")
        let remember = try db.cachedStatement(sql: "INSERT OR IGNORE INTO faceRejection (faceId, personId) VALUES (?, ?)")
        for faceId in faceIds {
            try unname.execute(arguments: [faceId, personId])
            try remember.execute(arguments: [faceId, personId])
        }
    }

    /// Renames a person. If another person has the new name already, the two become
    /// one. Returns the id the faces carry afterwards.
    @discardableResult
    public static func rename(_ db: Database, personId: Int64, to name: String) throws -> Int64 {
        let clean = Keyword.clean(name)
        guard !clean.isEmpty else { return personId }
        let folded = Keyword.fold(clean)
        guard
            let other = try Int64.fetchOne(
                db, sql: "SELECT id FROM person WHERE foldedName = ? AND id <> ?", arguments: [folded, personId])
        else {
            try db.execute(
                sql: "UPDATE person SET name = ?, foldedName = ? WHERE id = ?", arguments: [clean, folded, personId])
            return personId
        }
        try db.execute(sql: "UPDATE face SET personId = ? WHERE personId = ?", arguments: [other, personId])
        try db.execute(sql: "DELETE FROM person WHERE id = ?", arguments: [personId])
        return other
    }

    /// Forgets a person. The faces stay, without a name.
    public static func delete(_ db: Database, personId: Int64) throws {
        // Spelled out rather than left to the foreign key, so the search index's
        // trigger sees the change.
        try db.execute(sql: "UPDATE face SET personId = NULL WHERE personId = ?", arguments: [personId])
        try db.execute(sql: "DELETE FROM person WHERE id = ?", arguments: [personId])
    }

    // MARK: Suggestions

    /// Unnamed faces ranked by how alike they are to the person's named faces, the most
    /// alike first: the face's best match among them counts. Faces said not to be the
    /// person are left out.
    public static func suggestions(
        _ db: Database, for personId: Int64, limit: Int = 60, minimumSimilarity: Double = 0
    ) throws -> [FaceSuggestion] {
        let references = try Data.fetchAll(
            db, sql: "SELECT featurePrint FROM face WHERE personId = ? AND featurePrint IS NOT NULL",
            arguments: [personId])
        guard !references.isEmpty,
            let name = try String.fetchOne(db, sql: "SELECT name FROM person WHERE id = ?", arguments: [personId])
        else { return [] }
        var matrix = PrintMatrix(length: references[0].count)
        for reference in references { matrix.append(reference) }
        let rows = try Row.fetchCursor(
            db,
            sql: """
                SELECT id, featurePrint FROM face
                WHERE personId IS NULL AND featurePrint IS NOT NULL
                AND NOT EXISTS (SELECT 1 FROM faceRejection WHERE faceId = face.id AND personId = ?1)
                -- Nobody is twice in one photo.
                AND assetId NOT IN (SELECT assetId FROM face WHERE personId = ?1)
                """,
            arguments: [personId])
        let ranked = try matrix.bestMatches(rows, minimum: minimumSimilarity)
            .map { (faceId: $0.id, similarity: $0.similarity) }
            .sorted { $0.similarity > $1.similarity }
        let chosen = Array(ranked.prefix(limit))
        var faces: [Int64: FaceInfo] = [:]
        try chosen.map(\.faceId).forEachChunk { chunk in
            for face in try FaceInfo.fetchAll(
                db, sql: FaceInfo.selection + " WHERE face.id IN (\(databaseQuestionMarks(count: chunk.count)))",
                arguments: StatementArguments(chunk))
            {
                faces[face.id] = face
            }
        }
        return chosen.compactMap { entry in
            faces[entry.faceId].map {
                FaceSuggestion(face: $0, personId: personId, personName: name, similarity: entry.similarity)
            }
        }
    }

    /// The person an unnamed face looks most like, if it is alike enough and was not
    /// said not to be them.
    public static func guess(
        _ db: Database, faceId: Int64, minimumSimilarity: Double = defaultMinimumSimilarity
    ) throws -> FaceSuggestion? {
        guard
            let face = try FaceInfo.fetchOne(db, sql: FaceInfo.selection + " WHERE face.id = ?", arguments: [faceId]),
            face.personId == nil,
            let print = try Data.fetchOne(db, sql: "SELECT featurePrint FROM face WHERE id = ?", arguments: [faceId])
        else { return nil }
        var best: (personId: Int64, similarity: Double)?
        let rows = try Row.fetchCursor(
            db,
            sql: """
                SELECT personId, featurePrint FROM face
                WHERE personId IS NOT NULL AND featurePrint IS NOT NULL
                AND personId NOT IN (SELECT personId FROM faceRejection WHERE faceId = ?1)
                -- Nobody is twice in one photo.
                AND personId NOT IN (SELECT personId FROM face WHERE assetId = ?2 AND personId IS NOT NULL)
                """,
            arguments: [faceId, face.assetId])
        while let row = try rows.next() {
            let other: Data = row[1]
            let value = PhotoAnalysis.similarity(print, other)
            if value >= minimumSimilarity, value > (best?.similarity ?? -1) { best = (row[0], value) }
        }
        guard let best,
            let name = try String.fetchOne(db, sql: "SELECT name FROM person WHERE id = ?", arguments: [best.personId])
        else { return nil }
        return FaceSuggestion(face: face, personId: best.personId, personName: name, similarity: best.similarity)
    }
}
