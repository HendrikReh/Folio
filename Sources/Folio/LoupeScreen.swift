import FolioCatalog
import SwiftUI

/// The loupe with its info bar: the photo large, and below it the file name, the
/// position in the grid, the exposure and the controls for stars and flags.
struct LoupeScreen: View {
    @Environment(AppModel.self) private var model
    let photo: GridPhoto

    @State private var status = LoupeStatus.loading

    var body: some View {
        VStack(spacing: 0) {
            LoupeView(
                photo: photo,
                detail: model.focusedDetail,
                previews: model.catalog?.previews,
                onCommand: { model.perform($0) },
                onStatus: { status = $0 }
            )
            LoupeInfoBar(photo: photo, detail: model.focusedDetail, status: status)
        }
    }
}

private struct LoupeInfoBar: View {
    @Environment(AppModel.self) private var model
    let photo: GridPhoto
    let detail: PhotoDetail?
    let status: LoupeStatus

    var body: some View {
        HStack(spacing: 12) {
            Text(photo.fileName)
                .fontWeight(.medium)
                .lineLimit(1)
            if let position = model.focusedPosition {
                Text("\(position) von \(model.items.count)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            if let detail, detail.id == photo.id {
                Text(ExposureFormat.summary(for: detail))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if let note = statusNote {
                // The note wins over the exposure text, which is cut off first.
                Text(note)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            flagButtons
            starButtons
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
    }

    private var statusNote: String? {
        switch status {
        case .loading, .fitted, .fullSize: nil
        case .loadingFullSize: "100 % wird geladen …"
        case .offline: "Original nicht verfügbar"
        case .unreadable: "Original nicht lesbar"
        }
    }

    private var flagButtons: some View {
        HStack(spacing: 2) {
            Button {
                model.perform(.flag(photo.flag == .picked ? .unflagged : .picked))
            } label: {
                Image(systemName: photo.flag == .picked ? "flag.fill" : "flag")
            }
            .help("Als ausgewählt markieren (P), Markierung entfernen (U)")
            .accessibilityLabel("Ausgewählt")

            Button {
                model.perform(.flag(photo.flag == .rejected ? .unflagged : .rejected))
            } label: {
                Image(systemName: photo.flag == .rejected ? "xmark.circle.fill" : "xmark.circle")
            }
            .help("Als abgelehnt markieren (X), Markierung entfernen (U)")
            .accessibilityLabel("Abgelehnt")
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
                .accessibilityLabel("\(stars) Sterne")
            }
        }
        .buttonStyle(.borderless)
        .help("Bewertung setzen (Tasten 0 bis 5)")
    }
}

/// Formats exposure settings the German way, e.g. „1/500 s · f/2,8 · ISO 400 · 200 mm“.
enum ExposureFormat {
    private static let locale = Locale(identifier: "de_DE")

    static func summary(for detail: PhotoDetail) -> String {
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
        if let camera = detail.cameraModel {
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
