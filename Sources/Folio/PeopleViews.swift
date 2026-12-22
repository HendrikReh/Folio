import FolioCatalog
import FolioCore
import FolioImport
import ImageIO
import SwiftUI

/// The sidebar's people. Selecting one shows every photo with a face named as them.
struct PeopleSection: View {
    @Environment(AppModel.self) private var model
    @AppStorage("showsPeopleList") private var isExpanded = true

    var body: some View {
        if !model.people.isEmpty {
            LibrarySection(title: L10n.text("Personen", en: "People"), expanded: $isExpanded) {
                ForEach(model.people, id: \.sidebarRow) { person in
                    Label(person.name, systemImage: "person.crop.circle")
                        .countBadge(person.photoCount)
                        .tag(SidebarSelection.person(person.id))
                        .listRowSeparator(.hidden)
                        .contextMenu {
                            Button(L10n.text("Vorschläge prüfen …", en: "Review Suggestions …")) {
                                model.showSuggestions(for: person)
                            }
                            Divider()
                            Button(L10n.text("Umbenennen …", en: "Rename …")) { model.promptToRename(person) }
                            Button(L10n.text("Löschen …", en: "Delete …")) { model.personPendingDeletion = person }
                        }
                }
            }
        }
    }
}

/// The faces of the photo in the loupe, in a row above its info bar. A click on one
/// names it; a guess can be confirmed or turned down at once.
struct LoupeFaceStrip: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(model.focusedFaces) { face in
                    FaceChip(face: face, guess: model.faceGuesses[face.id])
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .background(.bar)
    }
}

private struct FaceChip: View {
    @Environment(AppModel.self) private var model
    let face: FaceInfo
    let guess: FaceSuggestion?

    @State private var showsNaming = false

    var body: some View {
        VStack(spacing: 3) {
            Button {
                showsNaming = true
            } label: {
                FaceImage(face: face)
                    .frame(width: 44, height: 44)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(face.personId == nil ? Color.secondary : Color.accentColor, lineWidth: 1.5))
            }
            .buttonStyle(.plain)
            .help(L10n.text("Gesicht benennen", en: "Name this face"))
            .accessibilityLabel(
                face.personName.map { L10n.text("Gesicht von \($0)", en: "Face of \($0)") }
                    ?? L10n.text("Gesicht ohne Namen benennen", en: "Name this face without a name"))
            .popover(isPresented: $showsNaming, arrowEdge: .top) {
                FaceNamingPopover(face: face, guess: guess) { showsNaming = false }
            }
            if let name = face.personName {
                Text(name).font(.caption).lineLimit(1)
            } else if let guess {
                HStack(spacing: 2) {
                    Text(L10n.text("\(guess.personName)?", en: "\(guess.personName)?"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Button {
                        model.nameFace(face.id, personId: guess.personId)
                    } label: {
                        Image(systemName: "checkmark.circle")
                    }
                    .help(L10n.text("Ja, das ist \(guess.personName)", en: "Yes, this is \(guess.personName)"))
                    .accessibilityLabel(L10n.text("Ja, das ist \(guess.personName)", en: "Yes, this is \(guess.personName)"))
                    Button {
                        model.rejectFace(face.id, personId: guess.personId)
                    } label: {
                        Image(systemName: "xmark.circle")
                    }
                    .help(L10n.text("Nein, das ist nicht \(guess.personName)", en: "No, this is not \(guess.personName)"))
                    .accessibilityLabel(
                        L10n.text("Nein, das ist nicht \(guess.personName)", en: "No, this is not \(guess.personName)"))
                }
                .buttonStyle(.borderless)
                .font(.caption)
            } else {
                Text(L10n.text("Ohne Namen", en: "No name")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: 120)
    }
}

/// Typing a name, or choosing someone named before.
private struct FaceNamingPopover: View {
    @Environment(AppModel.self) private var model
    let face: FaceInfo
    let guess: FaceSuggestion?
    let close: () -> Void

    @State private var name = ""
    @FocusState private var fieldIsFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                FaceImage(face: face)
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                Text(face.personName ?? L10n.text("Wer ist das?", en: "Who is this?"))
                    .font(.headline)
            }
            TextField(L10n.text("Name", en: "Name"), text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($fieldIsFocused)
                .onSubmit {
                    guard !Keyword.clean(name).isEmpty else { return }
                    model.nameFace(face.id, as: name)
                    close()
                }
            let matches = model.people(matching: name).filter { $0.id != face.personId }
            if !matches.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(matches) { person in
                        Button {
                            model.nameFace(face.id, personId: person.id)
                            close()
                        } label: {
                            Label(person.name, systemImage: "person.crop.circle")
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            Divider()
            HStack {
                if let personId = face.personId, let current = face.personName {
                    Button(L10n.text("Nicht \(current)", en: "Not \(current)")) {
                        model.rejectFace(face.id, personId: personId)
                        close()
                    }
                } else if let guess {
                    Button(L10n.text("Nicht \(guess.personName)", en: "Not \(guess.personName)")) {
                        model.rejectFace(face.id, personId: guess.personId)
                        close()
                    }
                }
                if face.personId != nil {
                    Button(L10n.text("Name entfernen", en: "Remove Name")) {
                        model.unnameFace(face.id)
                        close()
                    }
                }
                Spacer()
                Button(L10n.text("Benennen", en: "Name")) {
                    model.nameFace(face.id, as: name)
                    close()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(Keyword.clean(name).isEmpty)
            }
            .controlSize(.small)
        }
        .padding(12)
        .frame(width: 280)
        .onAppear { fieldIsFocused = true }
    }
}

/// The faces without a name that look most like a person, to say yes or no to.
struct PersonSuggestionsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let person: PersonSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.text("Ist das \(person.name)?", en: "Is this \(person.name)?"))
                .font(.headline)
            Text(
                L10n.text(
                    "Die Gesichter ohne Namen, die den benannten Gesichtern von \(person.name) am ähnlichsten sehen, die ähnlichsten zuerst. Folio vergleicht Bildmerkmale, nicht Gesichter im Besonderen: Prüfen Sie jedes.",
                    en: "The faces without a name that look most like the named faces of \(person.name), the most alike first. Folio compares picture features, not faces in particular: check each one.")
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            if model.suggestions.isEmpty {
                Text(L10n.text("Keine Vorschläge.", en: "No suggestions."))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 12)], spacing: 12) {
                        ForEach(model.suggestions) { suggestion in
                            VStack(spacing: 4) {
                                FaceImage(face: suggestion.face)
                                    .frame(width: 84, height: 84)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                Text("\(Int((suggestion.similarity * 100).rounded())) %")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                HStack(spacing: 8) {
                                    Button {
                                        model.answerSuggestions([suggestion.face.id], show: true)
                                    } label: {
                                        Image(systemName: "checkmark.circle")
                                    }
                                    .help(L10n.text("Ja, das ist \(person.name)", en: "Yes, this is \(person.name)"))
                                    .accessibilityLabel(L10n.text("Ja, das ist \(person.name)", en: "Yes, this is \(person.name)"))
                                    Button {
                                        model.answerSuggestions([suggestion.face.id], show: false)
                                    } label: {
                                        Image(systemName: "xmark.circle")
                                    }
                                    .help(L10n.text("Nein", en: "No"))
                                    .accessibilityLabel(
                                        L10n.text("Nein, das ist nicht \(person.name)", en: "No, this is not \(person.name)"))
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }
            HStack {
                Spacer()
                Button(L10n.text("Fertig", en: "Done")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .frame(width: 560, height: 520)
    }
}

/// A face cut from the photo's standard preview, else from its thumbnail.
struct FaceImage: View {
    @Environment(AppModel.self) private var model
    let face: FaceInfo

    @State private var image: CGImage?

    var body: some View {
        ZStack {
            Color(white: 0.3)
            if let image {
                Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "person.fill").foregroundStyle(.secondary)
            }
        }
        .task(id: face) {
            guard let previews = model.catalog?.previews else { return }
            image = await FaceCrops.shared.image(for: face, previews: previews)
        }
        .accessibilityLabel(face.personName ?? L10n.text("Gesicht ohne Namen", en: "Face without a name"))
    }
}

/// Cuts faces out of previews and keeps the last ones. Faces of one photo that are
/// asked for together share the decoding of its preview.
@MainActor final class FaceCrops {
    static let shared = FaceCrops()
    private let cache = NSCache<NSNumber, CGImage>()
    private let decode: @Sendable (URL) -> CGImage?
    /// The previews being decoded.
    private var pictures: [URL: Task<DecodedImage?, Never>] = [:]

    /// Pixels along the longest edge: enough for the largest face shown, 84 points at
    /// two pixels each.
    nonisolated static let maxPixelSize = 256.0

    init(decode: @escaping @Sendable (URL) -> CGImage? = FaceCrops.decode) {
        self.decode = decode
        cache.countLimit = 300
    }

    func image(for face: FaceInfo, previews: PreviewStore) async -> CGImage? {
        let key = NSNumber(value: face.id)
        if let hit = cache.object(forKey: key) { return hit }
        guard let picture = await picture(of: face.assetUUID, previews: previews) else { return nil }
        let crop = await PictureWork.run(qos: .userInitiated) { Self.cut(face, from: picture.image).map(DecodedImage.init) }
        guard let crop else { return nil }
        cache.setObject(crop.image, forKey: key)
        return crop.image
    }

    private func picture(of uuid: String, previews: PreviewStore) async -> DecodedImage? {
        let standard = previews.url(for: uuid, level: .standard)
        let url = FileManager.default.fileExists(atPath: standard.path) ? standard : previews.thumbnailURL(for: uuid)
        if let running = pictures[url] { return await running.value }
        let task = Task { [decode] in
            await PictureWork.run(qos: .userInitiated) { decode(url).map(DecodedImage.init) }
        }
        pictures[url] = task
        defer { pictures[url] = nil }
        return await task.value
    }

    nonisolated static func decode(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(
            source, 0,
            [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 4096,
            ] as CFDictionary)
    }

    /// A square around the face, with some of the head and shoulders. It is drawn into
    /// a picture of its own: `cropping(to:)` alone keeps the whole preview in memory.
    private nonisolated static func cut(_ face: FaceInfo, from picture: CGImage) -> CGImage? {
        let width = Double(picture.width)
        let height = Double(picture.height)
        let side = max(face.w * width, face.h * height) * 1.6
        let centre = CGPoint(x: (face.x + face.w / 2) * width, y: (face.y + face.h / 2) * height)
        let square = CGRect(x: centre.x - side / 2, y: centre.y - side / 2, width: side, height: side)
            .intersection(CGRect(x: 0, y: 0, width: width, height: height)).integral
        guard square.width >= 1, square.height >= 1, let crop = picture.cropping(to: square) else { return nil }
        let scale = min(1, maxPixelSize / max(square.width, square.height))
        let size = CGSize(
            width: max(1, (square.width * scale).rounded()), height: max(1, (square.height * scale).rounded()))
        guard
            let context = CGContext(
                data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                space: picture.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(crop, in: CGRect(origin: .zero, size: size))
        return context.makeImage()
    }
}
