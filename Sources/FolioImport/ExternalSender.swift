import FolioCatalog
import FolioCore
import Foundation
import GRDB

/// What handing photos to an external developer or an image editor came to.
public struct SendResult: BatchResult, Sendable, Equatable {
    public var developerName: String
    public var input: ExternalDeveloper.Input
    /// Files the app was given.
    public var sent = 0
    /// File names of originals that could not be reached: volume not connected or file gone.
    public var unreachable: [String] = []
    /// How many photos an image editor was meant to get.
    public var total = 0
    /// Of these, how many are dealt with. Making a copy takes a second or more.
    public var done = 0
    /// The TIFF made for the image editor by the photo it was made from.
    public var copies: [Int64: Int64] = [:]
    /// Copies that could not be made.
    public var errors = BatchErrors()

    public init(developerName: String, input: ExternalDeveloper.Input = .original) {
        self.developerName = developerName
        self.input = input
    }

    public var summary: String {
        var parts = [
            input == .developed
                ? L10n.text(
                    sent == 1 ? "1 Foto in \(developerName) geöffnet" : "\(sent) Fotos in \(developerName) geöffnet",
                    en: sent == 1 ? "1 photo opened in \(developerName)" : "\(sent) photos opened in \(developerName)")
                : L10n.text(
                    sent == 1 ? "1 Foto an \(developerName) übergeben" : "\(sent) Fotos an \(developerName) übergeben",
                    en: sent == 1 ? "1 photo handed to \(developerName)" : "\(sent) photos handed to \(developerName)")
        ]
        if !unreachable.isEmpty {
            parts.append(
                L10n.text(
                    "\(unreachable.count) nicht erreichbar", en: "\(unreachable.count) not reachable"))
        }
        if let errors = errors.text { parts.append(errors) }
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

/// Built afresh for confirmation, inspection and execution. A mounted volume
/// and the settings to render can both change while an alert is up.
public struct HandoffPlan: Sendable {
    public enum Action: Sendable, Equatable {
        case original, createTIFF, reopenTIFF
    }

    public struct Item: Sendable {
        public let action: Action
        public let assetId: Int64
        public let fileName: String
        public let source: URL?
        fileprivate let render: AssetFile?
    }

    public let developer: ExternalDeveloper
    public let items: [Item]
    public var available: Int { items.count { $0.source != nil } }
    public var newCopies: Int { items.count { $0.source != nil && $0.action == .createTIFF } }
}

/// Hands photos to another app the way the Finder's “Open With” does: originals to an
/// external developer, whose results the catalog then awaits, and TIFFs of the developed
/// photos to an image editor. Folio does not change the originals.
public struct ExternalSender: Sendable {
    public let catalog: Catalog
    /// The largest preview a TIFF made for an image editor should get, as for an import.
    public var previewLevel = PreviewLevel.thumbnail
    private let launch: @Sendable (ExternalDeveloper, [URL]) throws -> Void
    private let isInstalled: @Sendable (ExternalDeveloper) -> Bool
    private let volumeRoot: @Sendable (String) -> URL?

    /// `launch`, `isInstalled` and `volumeRoot` are there for the tests, which must not
    /// start apps.
    public init(
        catalog: Catalog,
        launch: @escaping @Sendable (ExternalDeveloper, [URL]) throws -> Void = ExternalSender.open,
        isInstalled: @escaping @Sendable (ExternalDeveloper) -> Bool = ExternalSender.isInstalled,
        volumeRoot: @escaping @Sendable (String) -> URL? = { VolumeLocator.rootURL(forVolumeUUID: $0) }
    ) {
        self.catalog = catalog
        self.launch = launch
        self.isInstalled = isInstalled
        self.volumeRoot = volumeRoot
    }

    /// Resolve file identities in one snapshot, then check availability without
    /// holding the reader. Planning never creates a folder or launches an app.
    public func plan(assetIds: [Int64], developerId: Int64) async throws -> HandoffPlan {
        let (developer, originals, edits, copies) = try await catalog.dbPool.read { db in
            guard let developer = try ExternalDeveloper.fetchOne(db, key: developerId) else {
                throw ExternalError.unknownDeveloper
            }
            if developer.input == .original {
                return (developer, try HandoffOriginal.fetch(db, assetIds: assetIds), [AssetFile](), Set<Int64>())
            }
            var seen = Set<Int64>()
            let ids = assetIds.filter { seen.insert($0).inserted }
            return (developer, [HandoffOriginal](), try AssetFile.fetch(db, assetIds: ids), try EditedCopy.ids(db, among: ids))
        }
        var roots = VolumeRoots(locate: volumeRoot)
        func source(_ file: any LocatedFile) throws -> URL? {
            try Task.checkCancellation()
            guard let root = roots.root(for: file.volumeUUID) else { return nil }
            let url = root.appending(path: file.relativePath, directoryHint: .notDirectory)
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
                FileManager.default.isReadableFile(atPath: url.path) else { return nil }
            return url
        }
        let items = try originals.map { file in
            HandoffPlan.Item(action: .original, assetId: file.assetId, fileName: file.fileName,
                             source: try source(file), render: nil)
        } + edits.map { file in
            let existing = copies.contains(file.assetId)
            return HandoffPlan.Item(action: existing ? .reopenTIFF : .createTIFF, assetId: file.assetId,
                                    fileName: file.fileName, source: try source(file), render: existing ? nil : file)
        }
        return HandoffPlan(developer: developer, items: items)
    }

    /// Hands the photos to the app in the form it takes, see `ExternalDeveloper.Input`.
    ///
    /// `report` is for an image editor: it is called after every photo, and with a new
    /// copy in `copies` before that copy is stacked on its photo.
    public func send(
        assetIds: [Int64], developerId: Int64, now: Date = .now,
        progress report: @escaping @Sendable (SendResult) async -> Void = { _ in }
    ) async throws -> SendResult {
        let plan = try await plan(assetIds: assetIds, developerId: developerId)
        return switch plan.developer.input {
        case .original: try await sendOriginals(plan, developerId: developerId, now: now)
        case .developed: try await openDeveloped(plan, progress: report)
        }
    }

    /// Opens the photos as developed in an image editor. An edited copy opens itself, with
    /// the layers the editor saved in it; any other photo gets a new copy.
    private func openDeveloped(
        _ plan: HandoffPlan,
        progress report: @escaping @Sendable (SendResult) async -> Void
    ) async throws -> SendResult {
        let developer = plan.developer
        // Before any copy is made that nothing would open.
        guard isInstalled(developer) else {
            throw ExternalError.appMissing(name: developer.name, path: developer.appPath)
        }
        let maker = EditedCopyMaker(catalog: catalog, developer: developer, previewLevel: previewLevel)
        var result = SendResult(developerName: developer.name, input: .developed)
        result.total = plan.items.count
        var urls: [URL] = []
        for item in plan.items {
            try Task.checkCancellation()
            if let original = item.source {
                if let file = item.render {
                    do {
                        let before = result
                        let copy = try await maker.make(from: file, original: original) { assetId in
                            var after = before
                            after.copies[file.assetId] = assetId
                            await report(after)
                        }
                        result.copies[file.assetId] = copy.assetId
                        urls.append(copy.url)
                    } catch let error as CancellationError {
                        throw error
                    } catch {
                        result.errors.add("\(file.fileName): \(error.localizedDescription)")
                    }
                } else {
                    urls.append(original)
                }
            } else {
                result.unreachable.append(item.fileName)
            }
            result.done += 1
            await report(result)
        }
        guard !urls.isEmpty else { return result }

        try Task.checkCancellation()
        try launch(developer, urls)
        result.sent = urls.count
        return result
    }

    /// Sends the originals of the photos. For a photo that a developer made, the
    /// original it was made from goes out.
    private func sendOriginals(
        _ plan: HandoffPlan, developerId: Int64, now: Date
    ) async throws -> SendResult {
        var result = SendResult(developerName: plan.developer.name)
        result.unreachable = plan.items.filter { $0.source == nil }.map(\.fileName)
        let files = plan.items.compactMap(\.source)
        guard !files.isEmpty else { return result }
        try Task.checkCancellation()
        try launch(plan.developer, files)
        result.sent = files.count
        let handed = plan.items.filter { $0.source != nil }.map(\.assetId)
        try await catalog.dbPool.write { db in
            try ExternalHandoff.record(db, assetIds: handed, developerId: developerId, at: now)
        }
        return result
    }

    /// True if the app is still where it was when it was set up.
    public static func isInstalled(_ developer: ExternalDeveloper) -> Bool {
        FileManager.default.fileExists(atPath: developer.appPath)
    }

    /// `/usr/bin/open -a <app> <files>`, a few hundred files per call so the argument
    /// list stays within bounds.
    public static func open(_ developer: ExternalDeveloper, _ files: [URL]) throws {
        guard isInstalled(developer) else {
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

/// The apps Folio knows without being told what they take.
public enum ImageEditor {
    /// Bundle identifiers, or how they begin: Affinity 1 to 3, Photoshop, Pixelmator Pro.
    private static let identifiers = [
        "com.canva.affinity", "com.seriflabs.affinityphoto", "com.adobe.Photoshop", "com.pixelmatorteam.pixelmator.x",
    ]

    /// The app at `url` as an entry of the list: an image editor gets the developed photo
    /// and has its TIFF beside the original, any other app gets the original.
    public static func developer(forAppAt url: URL) -> ExternalDeveloper {
        developer(
            name: url.deletingPathExtension().lastPathComponent, appPath: url.path,
            identifier: Bundle(url: url)?.bundleIdentifier)
    }

    static func developer(name: String, appPath: String, identifier: String?) -> ExternalDeveloper {
        guard let identifier, identifiers.contains(where: identifier.hasPrefix) else {
            return ExternalDeveloper(name: name, appPath: appPath)
        }
        return ExternalDeveloper(
            name: name, appPath: appPath, input: .developed, outputKind: .besideOriginal, outputPath: "")
    }

    /// The newest Affinity in the applications folders.
    public static func detectAffinity(
        applicationFolders: [URL] = ExternalDeveloper.applicationFolders
    ) -> ExternalDeveloper? {
        for name in ["Affinity", "Affinity Photo 2", "Affinity Photo"] {
            for folder in applicationFolders {
                let app = folder.appending(path: name + ".app", directoryHint: .isDirectory)
                guard FileManager.default.fileExists(atPath: app.path) else { continue }
                let found = developer(forAppAt: app)
                if found.input == .developed { return found }
            }
        }
        return nil
    }

    /// Enters Affinity into a catalog that was never looked at for it, unless the user has
    /// set it up already. Returns the entry if one was made.
    @discardableResult
    public static func registerIfNeeded(
        in catalog: Catalog,
        detect: @Sendable () -> ExternalDeveloper? = { ImageEditor.detectAffinity() }
    ) async throws -> ExternalDeveloper? {
        let key = ExternalDeveloper.editorSeededKey
        let seeded = try await catalog.dbPool.read { db in try CatalogSetting.value(db, key: key) != nil }
        guard !seeded else { return nil }
        let found = detect()
        return try await catalog.dbPool.write { db in
            try CatalogSetting.set(db, key: key, value: "1")
            guard var editor = found, try ExternalDeveloper.fetchAll(db).allSatisfy({ $0.appPath != editor.appPath })
            else { return nil }
            try editor.insert(db)
            return editor
        }
    }
}

extension ExternalDeveloper {
    /// Where apps are looked for.
    public static let applicationFolders = [
        URL(filePath: "/Applications", directoryHint: .isDirectory),
        URL.homeDirectory.appending(path: "Applications", directoryHint: .isDirectory),
    ]
}

/// Finds an installed DxO PureRAW and how it is set up.
public enum PureRAW {
    /// The newest PureRAW in the applications folders, with the place its own settings
    /// name for results: a fixed folder, a subfolder next to the originals, or the
    /// originals' folder. Without settings the subfolder `DxO` is assumed.
    public static func detect(
        applicationFolders: [URL] = ExternalDeveloper.applicationFolders,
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
        let seeded = try await catalog.dbPool.read { db in try CatalogSetting.value(db, key: ExternalDeveloper.seededKey) != nil }
        guard !seeded else { return nil }
        let found = detect()
        return try await catalog.dbPool.write { db in
            try CatalogSetting.set(db, key: ExternalDeveloper.seededKey, value: "1")
            guard var developer = found, try ExternalDeveloper.fetchCount(db) == 0 else { return nil }
            try developer.insert(db)
            return developer
        }
    }
}
