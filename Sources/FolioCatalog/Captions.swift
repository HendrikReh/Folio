import FolioCore
import Foundation
import GRDB

/// A photo's title and description: the columns `asset.title` and `asset.caption` from
/// migration `v13-captions`. Like `stackId` they are not part of the `Asset` record, so an
/// import cannot reset them. The search finds them, a sidecar carries them as `dc:title`
/// and `dc:description`, and an export as the same and as IPTC's object name and caption.
public enum Captions {
    static func create(_ db: Database) throws {
        try db.alter(table: "asset") { t in
            t.add(column: "title", .text)
            t.add(column: "caption", .text)
        }
        try SearchIndex.addCaptions(db)
        try SidecarQueue.addCaptionsAndPeople(db)
    }

    /// A title is one line: line breaks become spaces, and what is left of the ends is
    /// trimmed. Nil for nothing.
    public static func cleanTitle(_ text: String?) -> String? {
        guard let text else { return nil }
        let line = text.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return line.isEmpty ? nil : line.precomposedStringWithCanonicalMapping
    }

    /// A description keeps its lines; only the ends are trimmed. Nil for nothing.
    public static func cleanCaption(_ text: String?) -> String? {
        guard let text else { return nil }
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? nil : clean.precomposedStringWithCanonicalMapping
    }
}

/// The title and description of photos, for the sheet that edits them: the value they
/// share, or the note that they differ.
public struct CaptionSummary: Sendable, Equatable {
    public var title: String?
    public var caption: String?
    /// True if the photos do not all have the same title.
    public var titleVaries = false
    /// True if the photos do not all have the same description.
    public var captionVaries = false

    public init(title: String? = nil, caption: String? = nil, titleVaries: Bool = false, captionVaries: Bool = false) {
        self.title = title
        self.caption = caption
        self.titleVaries = titleVaries
        self.captionVaries = captionVaries
    }

    public static func fetch(_ db: Database, assetIds: [Int64]) throws -> CaptionSummary {
        var titles = Set<String?>()
        var captions = Set<String?>()
        try Keyword.forEachChunk(of: assetIds) { chunk in
            let rows = try Row.fetchAll(
                db, sql: "SELECT DISTINCT title, caption FROM asset WHERE id IN (\(databaseQuestionMarks(count: chunk.count)))",
                arguments: StatementArguments(chunk))
            for row in rows {
                titles.insert(row["title"])
                captions.insert(row["caption"])
            }
        }
        return CaptionSummary(
            title: titles.count == 1 ? titles.first ?? nil : nil,
            caption: captions.count == 1 ? captions.first ?? nil : nil,
            titleVaries: titles.count > 1, captionVaries: captions.count > 1)
    }
}

extension Asset {
    /// Gives the photos a title, nil or blank for none.
    public static func setTitle(_ db: Database, assetIds: [Int64], title: String?) throws {
        try update(db, assetIds: assetIds, Column("title").set(to: Captions.cleanTitle(title)))
    }

    /// Gives the photos a description, nil or blank for none.
    public static func setCaption(_ db: Database, assetIds: [Int64], caption: String?) throws {
        try update(db, assetIds: assetIds, Column("caption").set(to: Captions.cleanCaption(caption)))
    }

    /// Fills the title and the description a file or its sidecar brings along, where
    /// the photo has none: what the user wrote in Folio stays.
    public static func adoptCaptions(_ db: Database, assetId: Int64, title: String?, caption: String?) throws {
        if let title = Captions.cleanTitle(title) {
            try db.execute(
                sql: "UPDATE asset SET title = ? WHERE id = ? AND title IS NULL", arguments: [title, assetId])
        }
        if let caption = Captions.cleanCaption(caption) {
            try db.execute(
                sql: "UPDATE asset SET caption = ? WHERE id = ? AND caption IS NULL", arguments: [caption, assetId])
        }
    }
}
