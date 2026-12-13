import FolioCatalog
import FolioCore
import Foundation
import GRDB

/// What handing photos to an external developer came to.
public struct SendResult: Sendable, Equatable {
    public var developerName: String
    /// Originals the app was given.
    public var sent = 0
    /// File names of originals that could not be reached: volume not connected or file gone.
    public var unreachable: [String] = []

    public init(developerName: String) {
        self.developerName = developerName
    }

    public var summary: String {
        var parts = [
            L10n.text(
                sent == 1 ? "1 Foto an \(developerName) übergeben" : "\(sent) Fotos an \(developerName) übergeben",
                en: sent == 1 ? "1 photo handed to \(developerName)" : "\(sent) photos handed to \(developerName)")
        ]
        if !unreachable.isEmpty {
            parts.append(
                L10n.text(
                    "\(unreachable.count) nicht erreichbar", en: "\(unreachable.count) not reachable"))
        }
        return parts.joined(separator: " · ")
    }
}

public enum ExternalError: Error, LocalizedError {
    case unknownDeveloper
    case appMissing(name: String, path: String)
    case launchFailed(name: String, message: String)

    public var errorDescription: String? {
        switch self {
        case .unknownDeveloper:
            L10n.text("Dieser externe Entwickler ist nicht eingerichtet.", en: "This external developer is not set up.")
        case .appMissing(let name, let path):
            L10n.text("\(name) wurde nicht gefunden: \(path)", en: "\(name) was not found: \(path)")
        case .launchFailed(let name, let message):
            L10n.text(
                "\(name) konnte nicht gestartet werden: \(message)", en: "Could not start \(name): \(message)")
        }
    }
}

/// Hands originals to an external developer the way the Finder's “Open With” does, and
/// notes in the catalog that their results are awaited. The originals are only passed
/// on; Folio does not change them.
public struct ExternalSender: Sendable {
    public let catalog: Catalog
    private let launch: @Sendable (ExternalDeveloper, [URL]) throws -> Void
    private let volumeRoot: @Sendable (String) -> URL?

    /// `launch` and `volumeRoot` are there for the tests, which must not start apps.
    public init(
        catalog: Catalog,
        launch: @escaping @Sendable (ExternalDeveloper, [URL]) throws -> Void = ExternalSender.open,
        volumeRoot: @escaping @Sendable (String) -> URL? = { VolumeLocator.rootURL(forVolumeUUID: $0) }
    ) {
        self.catalog = catalog
        self.launch = launch
        self.volumeRoot = volumeRoot
    }

    /// Sends the originals of the photos. For a photo that a developer made, the
    /// original it was made from goes out.
    public func send(assetIds: [Int64], developerId: Int64, now: Date = .now) async throws -> SendResult {
        let (developer, originals) = try await catalog.dbPool.read { db in
            (try ExternalDeveloper.fetchOne(db, key: developerId), try HandoffOriginal.fetch(db, assetIds: assetIds))
        }
        guard let developer else { throw ExternalError.unknownDeveloper }

        var result = SendResult(developerName: developer.name)
        var roots: [String: URL?] = [:]
        var files: [URL] = []
        var sent: [Int64] = []
        for original in originals {
            let root = roots[original.volumeUUID] ?? volumeRoot(original.volumeUUID)
            roots[original.volumeUUID] = root
            guard let root else {
                result.unreachable.append(original.fileName)
                continue
            }
            let url = root.appending(path: original.relativePath, directoryHint: .notDirectory)
            guard FileManager.default.fileExists(atPath: url.path) else {
                result.unreachable.append(original.fileName)
                continue
            }
            files.append(url)
            sent.append(original.assetId)
        }
        guard !files.isEmpty else { return result }

        try launch(developer, files)
        result.sent = files.count
        let handed = sent
        try await catalog.dbPool.write { db in
            try ExternalHandoff.record(db, assetIds: handed, developerId: developerId, at: now)
        }
        return result
    }

    /// `/usr/bin/open -a <app> <files>`, a few hundred files per call so the argument
    /// list stays within bounds.
    public static func open(_ developer: ExternalDeveloper, _ files: [URL]) throws {
        guard FileManager.default.fileExists(atPath: developer.appPath) else {
            throw ExternalError.appMissing(name: developer.name, path: developer.appPath)
        }
        var remaining = files[...]
        while !remaining.isEmpty {
            let chunk = remaining.prefix(200)
            remaining = remaining.dropFirst(chunk.count)
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/open")
            process.arguments = ["-a", developer.appPath] + chunk.map(\.path)
            let errors = Pipe()
            process.standardError = errors
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                throw ExternalError.launchFailed(
                    name: developer.name, message: message.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
    }
}

/// Finds an installed DxO PureRAW and how it is set up.
public enum PureRAW {
    /// Set in the catalog once it was looked at, so a developer the user removed does
    /// not come back at the next launch.
    static let seededKey = "externalDevelopersSeeded"

    /// The newest PureRAW in the applications folders, with the place its own settings
    /// name for results: a fixed folder, a subfolder next to the originals, or the
    /// originals' folder. Without settings the subfolder `DxO` is assumed.
    public static func detect(
        applicationFolders: [URL] = [
            URL(filePath: "/Applications", directoryHint: .isDirectory),
            URL.homeDirectory.appending(path: "Applications", directoryHint: .isDirectory),
        ],
        preferences: (String) -> [String: Any]? = { UserDefaults.standard.persistentDomain(forName: $0) }
    ) -> ExternalDeveloper? {
        var newest: (version: Int, url: URL)?
        for folder in applicationFolders {
            let apps = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            for app in apps where app.pathExtension == "app" {
                let name = app.deletingPathExtension().lastPathComponent
                guard name.hasPrefix("DxO PureRAW") else { continue }
                let version = Int(name.dropFirst("DxO PureRAW".count).trimmingCharacters(in: .whitespaces)) ?? 1
                if newest == nil || version > (newest?.version ?? 0) { newest = (version, app) }
            }
        }
        guard let newest else { return nil }

        let name = newest.url.deletingPathExtension().lastPathComponent
        var developer = ExternalDeveloper(name: name, appPath: newest.url.path)
        guard let settings = preferences("com.dxo.\(name)") else { return developer }

        func flag(_ key: String) -> Bool { (settings[key] as? NSNumber)?.boolValue ?? false }
        if flag("useCustomDestinationFolder"), let folder = settings["customDestinationFolder"] as? String,
            !folder.isEmpty
        {
            developer.outputKind = .fixedFolder
            developer.outputPath = folder
        } else if settings["useOutputSubfolder"] != nil, !flag("useOutputSubfolder") {
            developer.outputKind = .besideOriginal
            developer.outputPath = ""
        } else if let subfolder = settings["destinationSubfolderName"] as? String, !subfolder.isEmpty {
            developer.outputPath = subfolder
        }
        return developer
    }

    /// Enters PureRAW into a catalog that was never looked at for it. Returns the
    /// developer if one was entered.
    @discardableResult
    public static func registerIfNeeded(
        in catalog: Catalog,
        detect: @Sendable () -> ExternalDeveloper? = { PureRAW.detect() }
    ) async throws -> ExternalDeveloper? {
        let seeded = try await catalog.dbPool.read { db in try CatalogSetting.value(db, key: seededKey) != nil }
        guard !seeded else { return nil }
        let found = detect()
        return try await catalog.dbPool.write { db in
            try CatalogSetting.set(db, key: seededKey, value: "1")
            guard var developer = found, try ExternalDeveloper.fetchCount(db) == 0 else { return nil }
            try developer.insert(db)
            return developer
        }
    }
}
