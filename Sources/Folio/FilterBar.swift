import FolioCatalog
import SwiftUI

/// The row above the grid: text search, camera and lens menus, the selected time range.
struct FilterBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        HStack(spacing: 8) {
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Dateiname, Ordner, Kamera, Objektiv", text: $model.searchText)
                    .textFieldStyle(.plain)
                if !model.searchText.isEmpty {
                    Button {
                        model.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Suchtext löschen")
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
            .frame(maxWidth: 300)

            FacetMenu(
                title: "Kamera",
                allTitle: "Alle Kameras",
                values: model.facets.cameras,
                selection: $model.filter.cameraModel
            )
            FacetMenu(
                title: "Objektiv",
                allTitle: "Alle Objektive",
                values: model.facets.lenses,
                selection: $model.filter.lens
            )

            if let range = model.filter.captureRange {
                Button {
                    model.filter.captureRange = nil
                } label: {
                    Label(CaptureRangeFormat.string(for: range), systemImage: "xmark")
                }
                .help("Zeitraum aufheben")
            }

            Spacer()

            if model.filter.narrowsWithinFolder {
                Button("Zurücksetzen") { model.resetFilter() }
                    .help("Alle Filter aufheben")
            }
            Toggle(isOn: $model.showsTimeline) {
                Label("Zeitleiste", systemImage: "chart.bar.xaxis")
            }
            .toggleStyle(.button)
            .labelStyle(.iconOnly)
            .help("Zeitleiste ein- oder ausblenden")
        }
        .controlSize(.small)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}

/// A menu that picks one value of a facet, or none.
private struct FacetMenu: View {
    let title: String
    let allTitle: String
    let values: [FacetValue]
    @Binding var selection: String?

    var body: some View {
        Menu {
            Toggle(allTitle, isOn: isSelected(nil))
            Divider()
            ForEach(values, id: \.value) { facet in
                Toggle("\(facet.value) (\(facet.count))", isOn: isSelected(facet.value))
            }
        } label: {
            Text(selection ?? title)
                .lineLimit(1)
        }
        .fixedSize()
        .disabled(values.isEmpty && selection == nil)
    }

    /// Menu items show a checkmark for the current choice. Choosing it again changes nothing.
    private func isSelected(_ value: String?) -> Binding<Bool> {
        Binding(
            get: { selection == value },
            set: { _ in selection = value }
        )
    }
}

/// Formats a capture range for the filter bar, e.g. „August 2016“ or „Aug. 2016 – Jan. 2017“.
enum CaptureRangeFormat {
    private static let locale = Locale(identifier: "de_DE")

    static func string(for range: Range<Date>) -> String {
        let calendar = TimelineBucket.calendar
        // The range is half-open, so step back to land in its last month.
        let last = range.upperBound.addingTimeInterval(-1)
        if calendar.isDate(range.lowerBound, equalTo: last, toGranularity: .month) {
            return range.lowerBound.formatted(style(.wide))
        }
        return "\(range.lowerBound.formatted(style(.abbreviated))) – \(last.formatted(style(.abbreviated)))"
    }

    private static func style(_ month: Date.FormatStyle.Symbol.Month) -> Date.FormatStyle {
        var style = Date.FormatStyle(locale: locale, calendar: TimelineBucket.calendar)
            .month(month).year()
        style.timeZone = TimelineBucket.calendar.timeZone
        return style
    }
}
