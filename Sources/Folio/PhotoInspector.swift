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
                    .padding(10)
            }
        }
        .overlay(alignment: .bottom) { Color.black.opacity(0.55).frame(height: 1) }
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
            if let image {
                Image(nsImage: image).resizable().scaledToFit()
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
            .overlay {
                if key == nil {
                    Text(L10n.text("Foto auswählen", en: "Select a photo")).foregroundStyle(.secondary)
                }
            }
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
            let image = preview.image
            let bitmap = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
            guard let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: 0, space: RenderEngine.displayP3, bitmapInfo: bitmap
            ) else { return nil }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            guard let rgba = context.makeImage() else { return nil }
            return Histogram(RenderedImage(rgba))
        }
    }
}

struct PhotoInspector: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                PhotoPanel(L10n.text("Histogramm", en: "Histogram"), key: "showsPreviewHistogram", expanded: true) {
                    PreviewHistogram()
                }
                PhotoPanel(L10n.text("Bewertung", en: "Rating"), key: "showsRating", expanded: true) {
                    if let photo = model.focusedPhoto {
                        PhotoRating(photo: photo).frame(maxWidth: .infinity)
                    } else {
                        noSelection
                    }
                }
                PhotoPanel(L10n.text("Schnellentwicklung", en: "Quick Develop"), key: "showsQuickDevelop") {
                    quickDevelop.disabled(!model.canRate)
                }
                PhotoPanel(L10n.text("Stichwörter", en: "Keywords"), key: "showsPhotoKeywords") {
                    if let detail = model.focusedDetail, !detail.keywords.isEmpty {
                        Text(detail.keywords.joined(separator: ", ")).textSelection(.enabled)
                    }
                    Button(L10n.text("Stichwörter bearbeiten …", en: "Edit Keywords …")) { model.perform(.editKeywords) }
                        .disabled(!model.canRate)
                }
                PhotoPanel(L10n.text("Metadaten", en: "Metadata"), key: "showsPhotoMetadata") {
                    if let detail = model.focusedDetail { metadata(detail) } else { noSelection }
                }
                PhotoPanel(L10n.text("Titel und Beschreibung", en: "Title and Caption"), key: "showsPhotoCaption") {
                    if let title = model.focusedDetail?.title { Text(title).bold().textSelection(.enabled) }
                    if let caption = model.focusedDetail?.caption { Text(caption).textSelection(.enabled) }
                    Button(L10n.text("Bearbeiten …", en: "Edit …")) { model.perform(.editCaption) }
                        .disabled(!model.canRate)
                }
            }
        }
        .background(Color(white: 0.16))
    }

    private var noSelection: some View {
        Text(L10n.text("Foto auswählen", en: "Select a photo")).foregroundStyle(.secondary)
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

    @ViewBuilder private func metadata(_ detail: PhotoDetail) -> some View {
        Group {
            Text(detail.fileName).fontWeight(.medium)
            if let date = detail.captureTime {
                Text(date.formatted(.dateTime.year().month().day().hour().minute().locale(L10n.locale)))
            }
            if let camera = detail.cameraModel { Text(camera) }
            if let lens = detail.lens { Text(lens) }
            if let width = detail.width, let height = detail.height {
                Text(verbatim: "\(width) × \(height) px")
            }
            Text(detail.relativePath).foregroundStyle(.secondary).lineLimit(4).truncationMode(.middle)
        }
        .textSelection(.enabled)
    }
}
