import FolioCatalog
import FolioCore
import SwiftUI

/// The loupe with its info bar: the photo large, and below it the file name, the
/// position in the grid, the exposure, the keywords and the controls for stars and flags.
struct LoupeScreen: View {
    @Environment(AppModel.self) private var model
    let photo: GridPhoto

    @State private var status = LoupeStatus.loading
    /// The row of faces above the info bar, switched by a button in it.
    @AppStorage("showsFaces") private var showsFaces = true

    var body: some View {
        VStack(spacing: 0) {
            LoupeView(
                photo: photo,
                detail: model.focusedDetail,
                previews: model.catalog?.previews,
                zoom: model.loupeZoom,
                onCommand: { model.perform($0) },
                onStatus: { status = $0 }
            )
            if showsFaces, model.analysisEnabled, !model.focusedFaces.isEmpty,
                model.focusedFaces.first?.assetId == photo.id
            {
                Divider()
                LoupeFaceStrip()
            }
            LoupeInfoBar(photo: photo, detail: model.focusedDetail, status: status, showsFaces: $showsFaces)
        }
    }
}

private struct LoupeInfoBar: View {
    @Environment(AppModel.self) private var model
    let photo: GridPhoto
    let detail: PhotoDetail?
    let status: LoupeStatus
    @Binding var showsFaces: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text(photo.fileName)
                .fontWeight(.medium)
                .lineLimit(1)
                .help(location ?? photo.fileName)
            // Copies have the same picture and often the same name: the folder tells
            // them apart.
            if model.selection == .duplicates, let detail, detail.id == photo.id {
                Label(detail.folderPath.isEmpty ? detail.volumeName : detail.folderPath, systemImage: "folder")
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            if let detail, detail.id == photo.id, detail.stackCount > 1 {
                Label("\(detail.stackCount)", systemImage: "square.stack")
                    .foregroundStyle(.secondary)
                    .help(stackHelp(detail))
            }
            if let position = model.focusedPosition {
                Text(L10n.text("\(position) von \(model.items.count)", en: "\(position) of \(model.items.count)"))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            if let detail, detail.id == photo.id {
                if let title = detail.title {
                    Text(title)
                        .lineLimit(1)
                        .help(detail.caption ?? title)
                }
                Text(ExposureFormat.summary(for: detail))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if !detail.keywords.isEmpty {
                    Label(detail.keywords.joined(separator: ", "), systemImage: "tag")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .help(detail.keywords.joined(separator: ", "))
                }
            }

            Spacer()

            if let note = statusNote {
                // The note wins over the exposure text, which is cut off first.
                Text(note)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            if model.analysisEnabled, !model.focusedFaces.isEmpty {
                Toggle(isOn: $showsFaces) {
                    Image(systemName: "person.crop.rectangle")
                }
                .toggleStyle(.button)
                .buttonStyle(.borderless)
                .help(L10n.text("Gesichter zeigen und benennen", en: "Show and name faces"))
                .accessibilityLabel(L10n.text("Gesichter", en: "Faces"))
            }
            Button {
                model.perform(.editKeywords)
            } label: {
                Image(systemName: "tag")
            }
            .buttonStyle(.borderless)
            .help(L10n.text("Stichwörter bearbeiten (K)", en: "Edit keywords (K)"))
            .accessibilityLabel(L10n.text("Stichwörter", en: "Keywords"))
            Button {
                model.perform(.editCaption)
            } label: {
                Image(systemName: "text.bubble")
            }
            .buttonStyle(.borderless)
            .help(L10n.text("Titel und Beschreibung (T)", en: "Title and description (T)"))
            .accessibilityLabel(L10n.text("Titel und Beschreibung", en: "Title and description"))
            PhotoRating(photo: photo)
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
    }

    /// Where the original lives, e.g. "Extern: /Fotos/2016/IMG_0001.CR2".
    private var location: String? {
        guard let detail, detail.id == photo.id else { return nil }
        return "\(detail.volumeName): /\(detail.relativePath)"
    }

    private func stackHelp(_ detail: PhotoDetail) -> String {
        var text = L10n.text(
            "Stapel mit \(detail.stackCount) Fotos. S klappt Stapel aus und ein.",
            en: "Stack of \(detail.stackCount) photos. S opens and closes stacks.")
        if let original = detail.originalName {
            text += " " + L10n.text("Entwickelt aus \(original).", en: "Developed from \(original).")
        }
        return text
    }

    private var statusNote: String? {
        switch status {
        case .loading, .fitted, .fullSize: nil
        case .loadingFullSize: L10n.text("100 % wird geladen …", en: "Loading 100 % …")
        case .offline: L10n.text("Original nicht verfügbar", en: "Original not available")
        case .unreadable: L10n.text("Original nicht lesbar", en: "Cannot read original")
        }
    }
}

struct PhotoRating: View {
    @Environment(AppModel.self) private var model
    let photo: GridPhoto

    var body: some View {
        HStack(spacing: 10) {
            flagButtons
            starButtons
        }
    }

    private var flagButtons: some View {
        HStack(spacing: 2) {
            Button {
                model.perform(.flag(photo.flag == .picked ? .unflagged : .picked))
            } label: {
                Image(systemName: photo.flag == .picked ? "flag.fill" : "flag")
            }
            .help(
                L10n.text(
                    "Als ausgewählt markieren (P), Markierung entfernen (U)",
                    en: "Flag as picked (P), remove flag (U)"
                )
            )
            .accessibilityLabel(Texts.title(for: .picked))

            Button {
                model.perform(.flag(photo.flag == .rejected ? .unflagged : .rejected))
            } label: {
                Image(systemName: photo.flag == .rejected ? "xmark.circle.fill" : "xmark.circle")
            }
            .help(
                L10n.text(
                    "Als abgelehnt markieren (X), Markierung entfernen (U)",
                    en: "Flag as rejected (X), remove flag (U)"
                )
            )
            .accessibilityLabel(Texts.title(for: .rejected))
        }
        .buttonStyle(.borderless)
    }

    /// Clicking the current rating again removes it.
    private var starButtons: some View {
        HStack(spacing: 0) {
            ForEach(1...5, id: \.self) { stars in
                Button {
                    model.perform(.rate(photo.rating == stars ? 0 : stars))
                } label: {
                    Image(systemName: stars <= photo.rating ? "star.fill" : "star")
                }
                .accessibilityLabel(Texts.starCount(stars))
            }
        }
        .buttonStyle(.borderless)
        .help(L10n.text("Bewertung setzen (Tasten 0 bis 5)", en: "Set rating (keys 0 to 5)"))
    }
}

/// Formats exposure settings, e.g. „1/500 s · f/2,8 · ISO 400 · 200 mm“ in German.
enum ExposureFormat {
    private static var locale: Locale { L10n.locale }

    static func summary(for detail: PhotoDetail, includingCamera: Bool = true) -> String {
        var parts: [String] = []
        if let time = detail.exposureTime, time > 0 {
            parts.append(shutter(time))
        }
        if let fNumber = detail.fNumber, fNumber > 0 {
            parts.append("f/" + fNumber.formatted(.number.precision(.fractionLength(0...1)).locale(locale)))
        }
        if let iso = detail.iso {
            parts.append("ISO \(iso)")
        }
        if let focalLength = detail.focalLength, focalLength > 0 {
            parts.append(focalLength.formatted(.number.precision(.fractionLength(0)).locale(locale)) + " mm")
        }
        if includingCamera, let camera = detail.cameraModel {
            parts.append(camera)
        }
        return parts.joined(separator: " · ")
    }

    /// Times below a third of a second read best as a fraction.
    static func shutter(_ seconds: Double) -> String {
        if seconds < 0.3 {
            return "1/\(Int((1 / seconds).rounded())) s"
        }
        return seconds.formatted(.number.precision(.fractionLength(0...1)).locale(locale)) + " s"
    }
}
