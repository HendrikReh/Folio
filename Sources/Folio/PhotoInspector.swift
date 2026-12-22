import FolioCatalog
import FolioCore
import FolioRender
import SwiftUI

/// The key stays the same when the title changes language.
struct PhotoPanel<Content: View>: View {
    private let title: String
    @AppStorage private var expanded: Bool
    @ViewBuilder private let content: () -> Content

    init(_ title: String, key: String, expanded: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        _expanded = AppStorage(wrappedValue: expanded, key)
        self.content = content
    }

    var body: some View {
        VStack(spacing: 0) {
            PanelHeading(title: title, expanded: $expanded)
            if expanded {
                VStack(alignment: .leading, spacing: 8, content: content)
                    .font(.callout)
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
            }
        }
        .overlay(alignment: .bottom) { Divider() }
    }
}

/// Read the same small, edited preview as the grid, even when the original is offline.
@MainActor
private struct PreviewKey: Equatable {
    let url: URL
    let stamp: String?
    let generation: Int

    init?(_ model: AppModel) {
        guard let photo = model.focusedPhoto, let store = model.catalog?.previews else { return nil }
        url = store.thumbnailURL(for: photo.uuid)
        stamp = photo.renderStamp
        generation = model.thumbnailGeneration
    }

    func image() async -> NSImage? {
        await ThumbnailLoader.shared.image(for: url, stamp: stamp)
    }
}

struct NavigatorPreview: View {
    @Environment(AppModel.self) private var model
    @State private var image: NSImage?

    var body: some View {
        let key = PreviewKey(model)
        ZStack {
            Color(white: 0.1)
            if let cg = image?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                DisplayPhoto(image: cg).scaledToFit()
                    .accessibilityLabel(model.focusedPhoto?.fileName ?? "")
            } else {
                Image(systemName: "photo").foregroundStyle(.tertiary)
            }
        }
        .frame(height: 128)
        .task(id: key) {
            image = nil
            let loaded = await key?.image()
            if !Task.isCancelled { image = loaded }
        }
    }
}

struct PreviewHistogram: View {
    @Environment(AppModel.self) private var model
    @State private var histogram: Histogram?

    var body: some View {
        let key = PreviewKey(model)
        HistogramView(histogram: histogram)
            .frame(height: 94)
            .task(id: key) {
                histogram = nil
                guard let image = await key?.image(), !Task.isCancelled,
                    let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
                else { return }
                let result = await Self.measure(RenderedImage(cg))
                if !Task.isCancelled { histogram = result }
            }
        if let detail = model.focusedDetail {
            Text(ExposureFormat.summary(for: detail, includingCamera: false))
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
    }

    /// Histogram expects RGBA8. ImageIO can supply a BGRA thumbnail.
    static func measure(_ preview: RenderedImage) async -> Histogram? {
        await PictureWork.run {
            guard let rgba = ClippingWarnings.pixels(preview.image)?.makeImage() else { return nil }
            return Histogram(RenderedImage(rgba))
        }
    }
}

/// What the photo is and what was noted about it. In the grid the rating and Quick
/// Develop act on the whole selection, so the heading says how many photos that is.
struct PhotoInspector: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if let photo = model.focusedPhoto {
                ScrollView {
                    VStack(spacing: 0) {
                        heading(photo)
                        panels(photo)
                    }
                }
            } else {
                ContentUnavailableView(
                    L10n.text("Kein Foto ausgewählt", en: "No Photo Selected"),
                    systemImage: "photo",
                    description: Text(
                        L10n.text("Wähle ein Foto aus, um es zu bewerten und seine Daten zu sehen.",
                                  en: "Select a photo to rate it and see its details.")))
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.13))
    }

    @ViewBuilder private func heading(_ photo: GridPhoto) -> some View {
        let count = model.commandTargetCount
        VStack(alignment: .leading, spacing: 3) {
            Text(count > 1
                 ? L10n.text("\(Texts.number(count)) Fotos ausgewählt", en: "\(Texts.number(count)) photos selected")
                 : photo.fileName)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
            if count > 1 {
                Text(L10n.text(
                    "Änderungen an Bewertung, Farbe, Stichwörtern und Schnellentwicklung gelten für alle. Die Angaben gehören zu \(photo.fileName).",
                    en: "Changes to rating, color, keywords and Quick Develop apply to all. The details shown are those of \(photo.fileName)."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        Divider()
    }

    @ViewBuilder private func panels(_ photo: GridPhoto) -> some View {
        PhotoPanel(L10n.text("Histogramm", en: "Histogram"), key: "showsPreviewHistogram", expanded: true) {
            PreviewHistogram()
        }
        PhotoPanel(L10n.text("Bewertung", en: "Rating"), key: "showsRating", expanded: true) {
            PhotoRating(photo: photo).frame(maxWidth: .infinity)
            ColorLabels(photo: photo)
        }
        PhotoPanel(L10n.text("Stichwörter", en: "Keywords"), key: "showsPhotoKeywords", expanded: true) {
            if let detail = model.focusedDetail, !detail.keywords.isEmpty {
                Text(detail.keywords.joined(separator: ", ")).textSelection(.enabled)
            }
            Button(L10n.text("Stichwörter bearbeiten …", en: "Edit Keywords …")) { model.perform(.editKeywords) }
                .disabled(!model.canRate)
                .help(L10n.text("Stichwörter bearbeiten (K)", en: "Edit keywords (K)"))
        }
        PhotoPanel(L10n.text("Titel und Beschreibung", en: "Title and Description"), key: "showsPhotoCaption") {
            if let title = model.focusedDetail?.title { Text(title).bold().textSelection(.enabled) }
            if let caption = model.focusedDetail?.caption { Text(caption).textSelection(.enabled) }
            Button(L10n.text("Bearbeiten …", en: "Edit …")) { model.perform(.editCaption) }
                .disabled(!model.canRate)
                .help(L10n.text("Titel und Beschreibung (T)", en: "Title and description (T)"))
        }
        PhotoPanel(L10n.text("Metadaten", en: "Metadata"), key: "showsPhotoMetadata", expanded: true) {
            if let detail = model.focusedDetail { metadata(detail) }
        }
        PhotoPanel(L10n.text("Schnellentwicklung", en: "Quick Develop"), key: "showsQuickDevelop") {
            quickDevelop.disabled(!model.canRate)
        }
    }

    private var quickDevelop: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !model.presets.isEmpty {
                Menu(L10n.text("Vorgabe anwenden", en: "Apply Preset")) {
                    ForEach(model.presets) { preset in
                        Button(preset.name) { model.applyPreset(preset) }
                    }
                }
            }
            HStack {
                Button(L10n.text("Kopieren", en: "Copy")) { model.perform(.copySettings) }
                Button(L10n.text("Einfügen", en: "Paste")) { model.perform(.pasteSettings) }
                    .disabled(!model.canPasteSettings)
            }
            Button(L10n.text("Entwickeln", en: "Develop")) { model.perform(.showDevelop) }
        }
    }

    private func metadata(_ detail: PhotoDetail) -> some View {
        Grid(alignment: .topLeading, horizontalSpacing: 10, verticalSpacing: 5) {
            if let date = detail.captureTime {
                row(L10n.text("Datum", en: "Date"),
                    date.formatted(.dateTime.year().month().day().hour().minute().locale(L10n.locale)))
            }
            if let camera = detail.cameraModel { row(L10n.text("Kamera", en: "Camera"), camera) }
            if let lens = detail.lens { row(L10n.text("Objektiv", en: "Lens"), lens) }
            if let width = detail.width, let height = detail.height {
                row(L10n.text("Größe", en: "Size"), "\(width) × \(height) px")
            }
            row(L10n.text("Laufwerk", en: "Volume"), detail.volumeName)
            row(L10n.text("Ordner", en: "Folder"), "/" + detail.folderPath)
        }
    }

    private func row(_ name: String, _ value: String) -> some View {
        GridRow {
            Text(name).foregroundStyle(.secondary).fixedSize()
            Text(value)
                .textSelection(.enabled)
                .lineLimit(4)
                .truncationMode(.middle)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}
