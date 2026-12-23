import GRDB
import Testing

@testable import FolioCatalog

/// What the suites with a catalog of their own ask it again and again.
protocol CatalogSuite {
    var catalog: Catalog { get }
}

extension CatalogSuite {
    /// The file names of the photos `filter` lets through, in the order of the grid.
    func names(_ filter: PhotoFilter) throws -> [String] {
        try catalog.dbPool.read { db in try GridPhoto.fetchGrid(db, filter: filter) }.map(\.fileName)
    }

    /// The same by name, for tests in which the order does not matter.
    func sortedNames(_ filter: PhotoFilter) throws -> [String] {
        try names(filter).sorted()
    }

    func id(_ name: String) throws -> Int64 {
        try #require(
            try catalog.dbPool.read { db in
                try Int64.fetchOne(
                    db, sql: "SELECT asset.id FROM asset JOIN file ON file.id = asset.fileId WHERE file.name = ?",
                    arguments: [name])
            })
    }

    func ids(_ names: String...) throws -> [Int64] {
        try names.map(id)
    }
}
