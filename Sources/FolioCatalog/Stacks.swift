import Foundation
import GRDB

/// Stacks: photos that belong together and show as one in the grid, e.g. an original
/// and what an external developer made of it. A stack is a row in `stack` with its
/// cover, and its members point to it with `asset.stackId`. A stack always has at
/// least two members; triggers dissolve it when photos leave the catalog.
public enum PhotoStack {
    /// Keeps stacks sound when a member is deleted, also by a cascade from its file:
    /// a stack left with one photo goes, and a stack that lost its cover gets a new
    /// one, a developed photo before an original.
    static func createTriggers(_ db: Database) throws {
        try db.execute(
            sql: """
                CREATE TRIGGER stack_memberDeleted AFTER DELETE ON asset WHEN OLD.stackId IS NOT NULL BEGIN
                    DELETE FROM stack WHERE id = OLD.stackId
                        AND (SELECT COUNT(*) FROM asset WHERE stackId = OLD.stackId) < 2;
                    UPDATE stack SET coverAssetId = (
                        SELECT id FROM asset WHERE stackId = OLD.stackId
                        ORDER BY derivedFromId IS NULL, id LIMIT 1)
                    WHERE id = OLD.stackId AND (coverAssetId IS NULL OR coverAssetId = OLD.id);
                END
                """)
    }

    /// Puts the photos into one stack, together with every member of the stacks they
    /// are in already. `cover` goes on top; without it the stack keeps the cover it
    /// has, or takes the first of the photos. Returns the stack, or nil if there are
    /// fewer than two photos.
    @discardableResult
    public static func group(_ db: Database, assetIds: [Int64], cover: Int64? = nil) throws -> Int64? {
        var members: [Int64] = []
        var stacks: [Int64] = []
        try assetIds.forEachChunk { chunk in
            let marks = databaseQuestionMarks(count: chunk.count)
            let arguments = StatementArguments(chunk)
            stacks += try Int64.fetchAll(
                db, sql: "SELECT DISTINCT stackId FROM asset WHERE stackId IS NOT NULL AND id IN (\(marks))",
                arguments: arguments)
            members += try Int64.fetchAll(db, sql: "SELECT id FROM asset WHERE id IN (\(marks))", arguments: arguments)
        }
        stacks = Array(Set(stacks)).sorted()
        for stack in stacks {
            members += try Int64.fetchAll(db, sql: "SELECT id FROM asset WHERE stackId = ?", arguments: [stack])
        }
        let memberSet = Set(members)
        guard memberSet.count >= 2 else { return nil }

        let stackId: Int64
        if let kept = stacks.first {
            stackId = kept
        } else {
            try db.execute(sql: "INSERT INTO stack (coverAssetId) VALUES (NULL)")
            stackId = db.lastInsertedRowID
        }
        try Array(memberSet).forEachChunk { chunk in
            try db.execute(
                sql: "UPDATE asset SET stackId = ? WHERE id IN (\(databaseQuestionMarks(count: chunk.count)))",
                arguments: [stackId] + StatementArguments(chunk))
        }
        for other in stacks.dropFirst() {
            try db.execute(sql: "DELETE FROM stack WHERE id = ?", arguments: [other])
        }

        let current = try Int64.fetchOne(db, sql: "SELECT coverAssetId FROM stack WHERE id = ?", arguments: [stackId])
        let first = assetIds.first { memberSet.contains($0) }
        let top = cover.flatMap { memberSet.contains($0) ? $0 : nil } ?? current ?? first
        try db.execute(sql: "UPDATE stack SET coverAssetId = ? WHERE id = ?", arguments: [top, stackId])
        return stackId
    }

    /// Dissolves every stack one of the photos is in. That a photo was developed from
    /// another stays known.
    public static func ungroup(_ db: Database, assetIds: [Int64]) throws {
        try assetIds.forEachChunk { chunk in
            try db.execute(
                sql: """
                    DELETE FROM stack WHERE id IN (
                        SELECT stackId FROM asset WHERE id IN (\(databaseQuestionMarks(count: chunk.count))))
                    """,
                arguments: StatementArguments(chunk))
        }
    }

    /// Records that `result` was developed from `original` and stacks the two with the
    /// result on top. The result takes over the original's rating, flag, color label,
    /// title, description and keywords, each only if it has none of its own.
    public static func attach(_ db: Database, result: Int64, to original: Int64) throws {
        guard result != original else { return }
        try db.execute(sql: "UPDATE asset SET derivedFromId = ? WHERE id = ?", arguments: [original, result])
        try group(db, assetIds: [original, result], cover: result)
        try db.execute(
            sql: """
                UPDATE asset SET rating = (SELECT rating FROM asset WHERE id = :original)
                WHERE id = :result AND rating = 0
                """,
            arguments: ["original": original, "result": result])
        try db.execute(
            sql: """
                UPDATE asset SET flag = (SELECT flag FROM asset WHERE id = :original)
                WHERE id = :result AND flag = 0
                """,
            arguments: ["original": original, "result": result])
        try db.execute(
            sql: """
                UPDATE asset SET colorLabel = (SELECT colorLabel FROM asset WHERE id = :original)
                WHERE id = :result AND colorLabel = 0
                """,
            arguments: ["original": original, "result": result])
        for column in ["title", "caption"] {
            try db.execute(
                sql: """
                    UPDATE asset SET \(column) = (SELECT \(column) FROM asset WHERE id = :original)
                    WHERE id = :result AND \(column) IS NULL
                    """,
                arguments: ["original": original, "result": result])
        }
        try db.execute(
            sql: """
                INSERT INTO assetKeyword (assetId, keywordId)
                SELECT :result, keywordId FROM assetKeyword
                WHERE assetId = :original
                  AND NOT EXISTS (SELECT 1 FROM assetKeyword WHERE assetId = :result)
                """,
            arguments: ["original": original, "result": result])
    }
}
