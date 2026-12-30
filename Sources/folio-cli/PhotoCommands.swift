import ArgumentParser
import FolioCatalog
import FolioCore
import FolioImport
import Foundation

private let photoArgumentHelp = ArgumentHelp(
    L10n.text("Eindeutiger Dateiname oder Foto-UUID im Katalog.", en: "Unique file name or catalog asset UUID."))

struct AnalyzeCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "analyze",
        abstract: L10n.text(
            "Die Miniaturen aller Fotos ansehen, um ähnliche Fotos und Gesichter zu finden.",
            en: "Look at the thumbnails of all photos, to find similar photos and faces."
        )
    )

    @OptionGroup var options: CatalogOptions

    @Flag(name: .long, help: ArgumentHelp(L10n.text("Alle Fotos neu ansehen.", en: "Look at all photos again.")))
    var again = false

    func run() async throws {
        let catalog = try options.open()
        let again = again
        try await catalog.dbPool.write { db in
            try PhotoAnalysis.setEnabled(db, true)
            if again { try PhotoAnalysis.removeAll(db) }
        }
        let printer = ProgressPrinter()
        let result = try await PhotoAnalyzer(catalog: catalog).run { progress in
            printer.print("\(progress.analysed + progress.failed)/\(progress.total)")
        }
        printer.finish(result.summary)
        let (faces, places) = try await catalog.dbPool.read { db in
            (try PhotoAnalysis.withFacesCount(db), try ExifRecord.withPlaceCount(db))
        }
        print("\(L10n.text("Fotos mit Gesichtern:", en: "Photos with faces:")) \(faces)")
        print("\(L10n.text("Fotos mit Ort:", en: "Photos with a place:")) \(places)")
        try finishCommand(incomplete: result.failed > 0)
    }
}

struct SimilarCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "similar",
        abstract: L10n.text(
            "Die Fotos nennen, die einem Foto ähnlich sehen. Braucht vorher „analyze“.",
            en: "List the photos that look like a photo. Needs “analyze” first."
        )
    )

    @OptionGroup var options: CatalogOptions

    @Argument(help: photoArgumentHelp)
    var name: String

    @Option(name: .long, help: ArgumentHelp(L10n.text("Höchstens so viele Fotos.", en: "At most this many photos.")))
    var limit = 20

    @Option(
        name: .long,
        help: ArgumentHelp(
            L10n.text(
                "Wie ähnlich ein Foto mindestens sein muss, in Prozent.",
                en: "How similar a photo must be at least, in percent.")))
    var threshold = Int(PhotoAnalysis.defaultMinimumSimilarity * 100)

    func run() async throws {
        let catalog = try options.inspect()
        let (name, limit, minimum) = (name, limit, Double(threshold) / 100)
        let lines = try await catalog.dbPool.read { db in
            let assetId = try Asset.resolve(db, nameOrUUID: name)
            return try PhotoAnalysis.similar(db, to: assetId, limit: limit, minimumSimilarity: minimum).map { match in
                let other = try People.fileName(db, assetId: match.assetId) ?? "?"
                return "\(Int((match.similarity * 100).rounded())) %  \(other)"
            }
        }
        if lines.isEmpty {
            print(L10n.text("Kein ähnliches Foto gefunden.", en: "No similar photo found."))
        }
        lines.forEach { print($0) }
    }
}

struct PeopleCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "people",
        abstract: L10n.text(
            "Personen und Gesichter: auflisten, benennen, Vorschläge zeigen. Braucht vorher „analyze“.",
            en: "People and faces: list, name, show suggestions. Needs “analyze” first."
        ),
        subcommands: [PeopleList.self, PeopleFaces.self, PeopleName.self, PeopleSuggest.self]
    )

    /// Where a face is, in percent of the picture: left, top, width.
    static func place(_ face: FaceInfo) -> String {
        "\(Int((face.x * 100).rounded()))/\(Int((face.y * 100).rounded())) \(Int((face.w * 100).rounded())) %"
    }
}

struct PeopleList: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list", abstract: L10n.text("Alle Personen mit ihrer Zahl Fotos.", en: "Everyone, with their number of photos."))

    @OptionGroup var options: CatalogOptions

    func run() async throws {
        let catalog = try options.inspect()
        let (people, faces, unnamed) = try await catalog.dbPool.read { db in
            (try PersonSummary.fetchAll(db), try People.faceCount(db), try People.unnamedFaceCount(db))
        }
        for person in people {
            print("\(person.name): \(person.photoCount)")
        }
        print(
            L10n.text(
                "\(faces) Gesichter, \(unnamed) davon ohne Namen", en: "\(faces) faces, \(unnamed) of them without a name"))
    }
}

struct PeopleFaces: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "faces",
        abstract: L10n.text(
            "Die Gesichter eines Fotos, von links nach rechts nummeriert.",
            en: "The faces of a photo, numbered from left to right."))

    @OptionGroup var options: CatalogOptions

    @Argument(help: photoArgumentHelp)
    var name: String

    func run() async throws {
        let catalog = try options.inspect()
        let name = name
        let lines = try await catalog.dbPool.read { db in
            let assetId = try Asset.resolve(db, nameOrUUID: name)
            return try FaceInfo.fetch(db, assetId: assetId).enumerated().map { index, face in
                let guess = face.personId == nil ? try People.guess(db, faceId: face.id) : nil
                let who =
                    face.personName
                    ?? guess.map { L10n.text("vielleicht \($0.personName)", en: "maybe \($0.personName)") + " (\(Int(($0.similarity * 100).rounded())) %)" }
                    ?? L10n.text("ohne Namen", en: "no name")
                return "\(index + 1)  \(PeopleCommand.place(face))  \(who)"
            }
        }
        if lines.isEmpty { print(L10n.text("Keine Gesichter gefunden.", en: "No faces found.")) }
        lines.forEach { print($0) }
    }
}

struct PeopleName: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "name",
        abstract: L10n.text("Ein Gesicht eines Fotos benennen.", en: "Name a face of a photo."))

    @OptionGroup var options: CatalogOptions

    @Argument(help: photoArgumentHelp)
    var file: String

    @Argument(help: ArgumentHelp(L10n.text("Nummer des Gesichts, wie „faces“ sie zeigt.", en: "Number of the face, as “faces” shows it.")))
    var face: Int

    @Argument(help: ArgumentHelp(L10n.text("Name der Person.", en: "The person's name.")))
    var person: String

    func run() async throws {
        let catalog = try options.open()
        let (file, number, person) = (file, face, person)
        try await catalog.dbPool.write { db in
            let assetId = try Asset.resolve(db, nameOrUUID: file)
            let faces = try FaceInfo.fetch(db, assetId: assetId)
            guard (1...max(faces.count, 1)).contains(number), number <= faces.count else {
                throw ValidationError(
                    L10n.text("Das Foto hat \(faces.count) Gesichter.", en: "The photo has \(faces.count) faces."))
            }
            try People.name(db, faceId: faces[number - 1].id, as: person)
        }
    }
}

struct CaptionCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "caption",
        abstract: L10n.text(
            "Titel und Beschreibung eines Fotos zeigen oder setzen.",
            en: "Show or set the title and description of a photo."))

    @OptionGroup var options: CatalogOptions

    @Argument(help: photoArgumentHelp)
    var file: String

    @Option(help: ArgumentHelp(L10n.text("Neuer Titel, leer zum Entfernen.", en: "New title, empty to remove it.")))
    var title: String?

    @Option(
        help: ArgumentHelp(
            L10n.text("Neue Beschreibung, leer zum Entfernen.", en: "New description, empty to remove it.")))
    var description: String?

    func run() async throws {
        let (file, title, description) = (file, title, description)
        let summary: CaptionSummary
        if title == nil, description == nil {
            let catalog = try options.inspect()
            summary = try await catalog.dbPool.read { db in
                let assetId = try Asset.resolve(db, nameOrUUID: file)
                return try CaptionSummary.fetch(db, assetIds: [assetId])
            }
        } else {
            let catalog = try options.open()
            summary = try await catalog.dbPool.write { db in
                let assetId = try Asset.resolve(db, nameOrUUID: file)
                if let title { try Asset.setTitle(db, assetIds: [assetId], title: title) }
                if let description { try Asset.setCaption(db, assetIds: [assetId], caption: description) }
                return try CaptionSummary.fetch(db, assetIds: [assetId])
            }
        }
        print(L10n.text("Titel: ", en: "Title: ") + (summary.title ?? "–"))
        print(L10n.text("Beschreibung: ", en: "Description: ") + (summary.caption ?? "–"))
    }
}

struct PeopleSuggest: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "suggest",
        abstract: L10n.text(
            "Gesichter ohne Namen, die einer Person am ähnlichsten sehen.",
            en: "Faces without a name that look most like a person."))

    @OptionGroup var options: CatalogOptions

    @Argument(help: ArgumentHelp(L10n.text("Name der Person.", en: "The person's name.")))
    var person: String

    @Option(name: .long, help: ArgumentHelp(L10n.text("Höchstens so viele Gesichter.", en: "At most this many faces.")))
    var limit = 20

    func run() async throws {
        let catalog = try options.inspect()
        let (person, limit) = (person, limit)
        let lines = try await catalog.dbPool.read { db -> [String] in
            guard
                let id = try PersonSummary.fetchAll(db).first(where: {
                    $0.name.compare(person, options: .caseInsensitive) == .orderedSame
                })?.id
            else {
                throw ValidationError(L10n.text("Niemand heißt „\(person)“.", en: "Nobody is called “\(person)”."))
            }
            return try People.suggestions(db, for: id, limit: limit).map { suggestion in
                let faces = try FaceInfo.fetch(db, assetId: suggestion.face.assetId)
                let number = (faces.firstIndex { $0.id == suggestion.face.id } ?? 0) + 1
                return "\(Int((suggestion.similarity * 100).rounded())) %  "
                    + "\(try People.fileName(db, assetId: suggestion.face.assetId) ?? "?") #\(number)"
            }
        }
        if lines.isEmpty { print(L10n.text("Kein Vorschlag.", en: "No suggestion.")) }
        lines.forEach { print($0) }
    }
}
