import Foundation
import GRDB

/// The full-text index: table `assetSearch` (FTS5, trigram tokenizer) with one row per
/// asset, whose rowid is the asset id. The row's text is what the search looks at: file
/// name, folder path, camera make and model, lens, the names of the keywords and of
/// those above them, the names of the people on the photo, its title and its
/// description, one per line and folded with `SearchText.fold`.
///
/// Triggers keep the index current whenever one of those values changes, so no code
/// that writes to the catalog has to think of it. The triggers call the SQL function
/// `folio_fold`, which `Catalog` registers on every connection.
enum SearchIndex {
    static let foldFunction = DatabaseFunction("folio_fold", argumentCount: 1, pure: true) { values in
        guard let text = String.fromDatabaseValue(values[0]) else { return nil }
        return SearchText.fold(text)
    }

    /// Creates the index, the view it is filled from and the triggers, then indexes
    /// what the catalog already holds.
    static func create(_ db: Database) throws {
        // The text is folded before it is stored, so the tokenizer need not fold again.
        try db.execute(sql: """
            CREATE VIRTUAL TABLE assetSearch USING fts5(text, tokenize = 'trigram case_sensitive 1')
            """)
        // Fields are separated by line breaks. A search term never contains one, so a
        // phrase cannot match across two fields.
        try db.execute(sql: """
            CREATE VIEW assetSearchSource AS
            SELECT asset.id AS assetId,
                   folio_fold(
                       file.name || char(10) || folder.path
                       || char(10) || COALESCE(exif.cameraMake, '')
                       || char(10) || COALESCE(exif.cameraModel, '')
                       || char(10) || COALESCE(exif.lens, '')
                       || char(10) || COALESCE((
                           SELECT GROUP_CONCAT(name, char(10)) FROM (
                               SELECT keyword.name AS name FROM assetKeyword
                               JOIN keyword ON keyword.id = assetKeyword.keywordId
                               WHERE assetKeyword.assetId = asset.id
                               ORDER BY keyword.foldedName)), '')
                   ) AS text
            FROM asset
            JOIN file ON file.id = asset.fileId
            JOIN folder ON folder.id = file.folderId
            LEFT JOIN exif ON exif.assetId = asset.id
            """)

        // What changed, and which assets it touches.
        let triggers: [(name: String, event: String, assets: String)] = [
            ("assetInsert", "AFTER INSERT ON asset", "SELECT NEW.id"),
            ("assetFile", "AFTER UPDATE OF fileId ON asset", "SELECT NEW.id"),
            ("assetDelete", "AFTER DELETE ON asset", "SELECT OLD.id"),
            ("fileUpdate", "AFTER UPDATE OF name, folderId ON file",
             "SELECT id FROM asset WHERE fileId = NEW.id"),
            ("folderUpdate", "AFTER UPDATE OF path ON folder",
             "SELECT asset.id FROM asset JOIN file ON file.id = asset.fileId WHERE file.folderId = NEW.id"),
            ("exifInsert", "AFTER INSERT ON exif", "SELECT NEW.assetId"),
            ("exifUpdate", "AFTER UPDATE OF cameraMake, cameraModel, lens ON exif", "SELECT NEW.assetId"),
            ("exifDelete", "AFTER DELETE ON exif", "SELECT OLD.assetId"),
            ("keywordAssign", "AFTER INSERT ON assetKeyword", "SELECT NEW.assetId"),
            ("keywordRemove", "AFTER DELETE ON assetKeyword", "SELECT OLD.assetId"),
            ("keywordMove", "AFTER UPDATE ON assetKeyword", "SELECT NEW.assetId UNION SELECT OLD.assetId"),
            ("keywordRename", "AFTER UPDATE OF name ON keyword",
             "SELECT assetId FROM assetKeyword WHERE keywordId = NEW.id"),
        ]
        for trigger in triggers {
            // An asset that is gone has no row in the view, so its index row just goes.
            try db.execute(sql: """
                CREATE TRIGGER assetSearch_\(trigger.name) \(trigger.event) BEGIN
                    DELETE FROM assetSearch WHERE rowid IN (\(trigger.assets));
                    INSERT INTO assetSearch(rowid, text)
                    SELECT assetId, text FROM assetSearchSource WHERE assetId IN (\(trigger.assets));
                END
                """)
        }

        try rebuild(db)
    }

    /// Puts the names of the people on a photo into its text, after the keywords, and
    /// keeps them current: migration `v12-people`. The view is replaced; the triggers
    /// from before read it by name and so take the new one.
    static func addPeople(_ db: Database) throws {
        try db.execute(sql: "DROP VIEW assetSearchSource")
        try db.execute(sql: """
            CREATE VIEW assetSearchSource AS
            SELECT asset.id AS assetId,
                   folio_fold(
                       file.name || char(10) || folder.path
                       || char(10) || COALESCE(exif.cameraMake, '')
                       || char(10) || COALESCE(exif.cameraModel, '')
                       || char(10) || COALESCE(exif.lens, '')
                       || char(10) || COALESCE((
                           SELECT GROUP_CONCAT(name, char(10)) FROM (
                               SELECT keyword.name AS name FROM assetKeyword
                               JOIN keyword ON keyword.id = assetKeyword.keywordId
                               WHERE assetKeyword.assetId = asset.id
                               ORDER BY keyword.foldedName)), '')
                       || char(10) || COALESCE((
                           SELECT GROUP_CONCAT(name, char(10)) FROM (
                               SELECT DISTINCT person.name AS name FROM face
                               JOIN person ON person.id = face.personId
                               WHERE face.assetId = asset.id
                               ORDER BY person.foldedName)), '')
                   ) AS text
            FROM asset
            JOIN file ON file.id = asset.fileId
            JOIN folder ON folder.id = file.folderId
            LEFT JOIN exif ON exif.assetId = asset.id
            """)
        let triggers: [(name: String, event: String, assets: String)] = [
            ("faceInsert", "AFTER INSERT ON face", "SELECT NEW.assetId"),
            ("faceName", "AFTER UPDATE OF personId ON face", "SELECT NEW.assetId"),
            ("faceDelete", "AFTER DELETE ON face", "SELECT OLD.assetId"),
            ("personRename", "AFTER UPDATE OF name ON person",
             "SELECT assetId FROM face WHERE personId = NEW.id"),
        ]
        for trigger in triggers {
            try db.execute(sql: """
                CREATE TRIGGER assetSearch_\(trigger.name) \(trigger.event) BEGIN
                    DELETE FROM assetSearch WHERE rowid IN (\(trigger.assets));
                    INSERT INTO assetSearch(rowid, text)
                    SELECT assetId, text FROM assetSearchSource WHERE assetId IN (\(trigger.assets));
                END
                """)
        }
        try rebuild(db)
    }

    /// Puts the title and the description of a photo into its text, after the people,
    /// and keeps them current: migration `v13-captions`. The view is replaced as in
    /// `addPeople`.
    static func addCaptions(_ db: Database) throws {
        try db.execute(sql: "DROP VIEW assetSearchSource")
        try db.execute(sql: """
            CREATE VIEW assetSearchSource AS
            SELECT asset.id AS assetId,
                   folio_fold(
                       file.name || char(10) || folder.path
                       || char(10) || COALESCE(exif.cameraMake, '')
                       || char(10) || COALESCE(exif.cameraModel, '')
                       || char(10) || COALESCE(exif.lens, '')
                       || char(10) || COALESCE((
                           SELECT GROUP_CONCAT(name, char(10)) FROM (
                               SELECT keyword.name AS name FROM assetKeyword
                               JOIN keyword ON keyword.id = assetKeyword.keywordId
                               WHERE assetKeyword.assetId = asset.id
                               ORDER BY keyword.foldedName)), '')
                       || char(10) || COALESCE((
                           SELECT GROUP_CONCAT(name, char(10)) FROM (
                               SELECT DISTINCT person.name AS name FROM face
                               JOIN person ON person.id = face.personId
                               WHERE face.assetId = asset.id
                               ORDER BY person.foldedName)), '')
                       || char(10) || COALESCE(asset.title, '')
                       || char(10) || COALESCE(asset.caption, '')
                   ) AS text
            FROM asset
            JOIN file ON file.id = asset.fileId
            JOIN folder ON folder.id = file.folderId
            LEFT JOIN exif ON exif.assetId = asset.id
            """)
        try db.execute(sql: """
            CREATE TRIGGER assetSearch_assetCaption AFTER UPDATE OF title, caption ON asset BEGIN
                DELETE FROM assetSearch WHERE rowid = NEW.id;
                INSERT INTO assetSearch(rowid, text) SELECT assetId, text FROM assetSearchSource WHERE assetId = NEW.id;
            END
            """)
        try rebuild(db)
    }

    /// Adds the keywords above a photo's keywords to its text, so that "Places" finds a
    /// photo that carries "Iceland": migration `v19-search-keywords-above`. The view is
    /// replaced as in `addPeople`.
    static func addKeywordsAbove(_ db: Database) throws {
        try db.execute(sql: "DROP VIEW assetSearchSource")
        // UNION, not UNION ALL: a name that is above two of the keywords counts once,
        // and a circle would end.
        try db.execute(sql: """
            CREATE VIEW assetSearchSource AS
            SELECT asset.id AS assetId,
                   folio_fold(
                       file.name || char(10) || folder.path
                       || char(10) || COALESCE(exif.cameraMake, '')
                       || char(10) || COALESCE(exif.cameraModel, '')
                       || char(10) || COALESCE(exif.lens, '')
                       || char(10) || COALESCE((
                           SELECT GROUP_CONCAT(name, char(10)) FROM (
                               WITH RECURSIVE up(id) AS (
                                   SELECT keywordId FROM assetKeyword WHERE assetKeyword.assetId = asset.id
                                   UNION
                                   SELECT keyword.parentId FROM keyword JOIN up ON keyword.id = up.id
                                   WHERE keyword.parentId IS NOT NULL)
                               SELECT keyword.name AS name FROM up
                               JOIN keyword ON keyword.id = up.id
                               ORDER BY keyword.foldedName)), '')
                       || char(10) || COALESCE((
                           SELECT GROUP_CONCAT(name, char(10)) FROM (
                               SELECT DISTINCT person.name AS name FROM face
                               JOIN person ON person.id = face.personId
                               WHERE face.assetId = asset.id
                               ORDER BY person.foldedName)), '')
                       || char(10) || COALESCE(asset.title, '')
                       || char(10) || COALESCE(asset.caption, '')
                   ) AS text
            FROM asset
            JOIN file ON file.id = asset.fileId
            JOIN folder ON folder.id = file.folderId
            LEFT JOIN exif ON exif.assetId = asset.id
            """)
        // Every keyword with itself and all the keywords below it. A view, because SQLite
        // does not support WITH in the statements of a trigger.
        try db.execute(sql: """
            CREATE VIEW keywordBelow AS
            WITH RECURSIVE below(topId, id) AS (
                SELECT id, id FROM keyword
                UNION
                SELECT below.topId, keyword.id FROM keyword JOIN below ON keyword.parentId = below.id)
            SELECT topId, id FROM below
            """)
        // A new name or place now concerns the photos of every keyword below as well.
        let assets = """
            SELECT assetId FROM assetKeyword
            WHERE keywordId IN (SELECT id FROM keywordBelow WHERE topId = NEW.id)
            """
        try db.execute(sql: "DROP TRIGGER assetSearch_keywordRename")
        try db.execute(sql: """
            CREATE TRIGGER assetSearch_keywordChange AFTER UPDATE OF name, parentId ON keyword BEGIN
                DELETE FROM assetSearch WHERE rowid IN (\(assets));
                INSERT INTO assetSearch(rowid, text)
                SELECT assetId, text FROM assetSearchSource WHERE assetId IN (\(assets));
            END
            """)
        try rebuild(db)
    }

    /// Throws the index away and builds it again from the catalog.
    static func rebuild(_ db: Database) throws {
        try db.execute(sql: "DELETE FROM assetSearch")
        try db.execute(sql: "INSERT INTO assetSearch(rowid, text) SELECT assetId, text FROM assetSearchSource")
    }
}

/// How text is compared in the search.
public enum SearchText {
    /// Folds text for the search: case, accents and umlauts and full-width forms do not
    /// count, so "agypten" finds "Ägypten" and "strasse" finds "Straße". Text is
    /// composed (NFC), so it does not matter how a file system stores an "ä".
    public static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .precomposedStringWithCanonicalMapping
    }
}

/// The free text of a filter, taken apart. Terms are separated by whitespace; double
/// quotes keep words together as a phrase; a leading minus excludes a term or phrase.
/// A term matches anywhere inside a word ("0042" finds "DSC00042.ARW").
public struct SearchQuery: Sendable, Equatable {
    /// Every one of these must occur. Folded.
    public var required: [String] = []
    /// None of these may occur. Folded.
    public var excluded: [String] = []

    public var isEmpty: Bool { required.isEmpty && excluded.isEmpty }

    public init(_ text: String) {
        var characters = Substring(text)
        while let first = characters.first {
            if first.isWhitespace {
                characters.removeFirst()
                continue
            }
            var isExcluded = false
            if first == "-" {
                isExcluded = true
                characters.removeFirst()
            }
            var term = ""
            if let quote = characters.first, Self.quotes.contains(quote) {
                // A phrase runs to the closing quote, or to the end while it is typed.
                characters.removeFirst()
                let phrase = characters.prefix { !Self.quotes.contains($0) }
                characters = characters.dropFirst(phrase.count).dropFirst()
                term = phrase.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            } else {
                let word = characters.prefix { !$0.isWhitespace }
                characters = characters.dropFirst(word.count)
                term = String(word.filter { !Self.quotes.contains($0) })
            }
            let folded = SearchText.fold(term)
            // A lone minus or empty quotes are something half typed, not a term.
            guard !folded.isEmpty else { continue }
            if isExcluded {
                excluded.append(folded)
            } else {
                required.append(folded)
            }
        }
    }

    /// The straight quote from the keyboard, and the curly ones pasted text may bring.
    private static let quotes: Set<Character> = ["\"", "\u{201C}", "\u{201D}", "\u{201E}"]

    /// Adds the SQL conditions for this query. Terms of three characters and more go
    /// through the index. The trigram index knows nothing shorter, so shorter terms
    /// look through the indexed text of the photos the rest of the filter leaves.
    func appendConditions(to conditions: inout [String], arguments: inout StatementArguments) {
        let indexedRequired = required.filter(Self.isIndexed)
        if !indexedRequired.isEmpty {
            conditions.append("asset.id IN (SELECT rowid FROM assetSearch WHERE assetSearch MATCH ?)")
            arguments += [indexedRequired.map(Self.phrase).joined(separator: " AND ")]
        }
        let indexedExcluded = excluded.filter(Self.isIndexed)
        if !indexedExcluded.isEmpty {
            conditions.append("asset.id NOT IN (SELECT rowid FROM assetSearch WHERE assetSearch MATCH ?)")
            arguments += [indexedExcluded.map(Self.phrase).joined(separator: " OR ")]
        }
        for term in required where !Self.isIndexed(term) {
            conditions.append("instr((SELECT text FROM assetSearch WHERE rowid = asset.id), ?) > 0")
            arguments += [term]
        }
        for term in excluded where !Self.isIndexed(term) {
            conditions.append("instr(COALESCE((SELECT text FROM assetSearch WHERE rowid = asset.id), ''), ?) = 0")
            arguments += [term]
        }
    }

    /// The trigram tokenizer needs three characters to find anything.
    private static func isIndexed(_ term: String) -> Bool {
        term.unicodeScalars.count >= 3
    }

    /// The term as an FTS5 phrase, which the trigram tokenizer matches as a substring.
    private static func phrase(_ term: String) -> String {
        "\"" + term.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
