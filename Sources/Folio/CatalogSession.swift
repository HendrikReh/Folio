import FolioCatalog
import Foundation
import Observation

/// Resources for one open catalog. Window state belongs to LibraryWindow.
@MainActor @Observable
final class CatalogSession {
    let writes = CatalogWrites()
    let catalog: Catalog
    private(set) var access: CatalogTrust.Mode
    private(set) var shared: SharedSettings?
    let observations = CatalogObservations()

    init(catalog: Catalog, access: CatalogTrust.Mode, shared: SharedSettings? = nil) {
        self.catalog = catalog
        self.access = access
        self.shared = shared
    }

    static func open(_ start: CatalogHistory.Start, trust: CatalogTrust) async throws -> CatalogSession {
        let (catalog, access) = try await Task.detached(priority: .userInitiated) {
            let catalog: Catalog
            switch start {
            case .open(let url): catalog = try Catalog.open(existing: url)
            case .create(let url): catalog = try trust.openOrCreate(at: url)
            }
            return (catalog, trust.mode(for: catalog))
        }.value
        return CatalogSession(catalog: catalog, access: access)
    }

    func confirmTrust(using trust: CatalogTrust) throws {
        try trust.trust(catalog.url)
        access = .trusted
    }

    /// Keep using the catalog's own lists if the shared database cannot be joined.
    func joinSharedSettings(in environment: [String: String]) async throws {
        guard access == .trusted, let url = Self.sharedSettingsURL(environment) else { return }
        shared = try await Task.detached(priority: .userInitiated) { [catalog] in
            let settings = try SharedSettings(url: url)
            try settings.join(catalog)
            return settings
        }.value
    }

    /// The file named by `FOLIO_SHARED`, else the list for all catalogs of this Mac. Nil
    /// for a catalog named by `FOLIO_CATALOG`: a trial must not touch the real list.
    static func sharedSettingsURL(
        _ environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL? {
        if let path = environment["FOLIO_SHARED"], !path.isEmpty { return URL(filePath: path) }
        return environment["FOLIO_CATALOG", default: ""].isEmpty ? SharedSettings.defaultURL : nil
    }
}
