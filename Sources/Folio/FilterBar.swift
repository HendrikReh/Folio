import FolioCatalog
import FolioCore
import SwiftUI

/// The row above the photos: text search, the menus for camera, lens, keyword, rating and
/// flag, and the selected time range.
struct FilterBar: View {
    @Environment(AppModel.self) private var model
    @State private var showsChoices = false
    @AppStorage("showsTimeline") private var showsTimeline = false

    @FocusState private var searchIsFocused: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(compact: false)
            VStack(alignment: .leading, spacing: 4) {
                row(compact: true)
                if !summary.isEmpty {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
        }
        .controlSize(.small)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(white: 0.13))
    }

    /// The number of filters set, for the button that stands in for the menus.
    private var activeCount: Int {
        let filter = model.filter
        return [
            filter.cameraModel != nil, filter.lens != nil, filter.keywordId != nil, filter.minimumRating > 0,
            filter.flag != nil, filter.colorLabel != nil, filter.hasFaces != nil, filter.assetIds != nil,
            filter.area != nil, filter.captureRange != nil,
        ].filter { $0 }.count
    }

    private var summary: String {
        var filter = model.filter
        filter.within = []
        filter.folderId = nil
        filter.collectionId = nil
        filter.text = ""
        var parts = [model.ruleSummary(filter)]
        if let faces = filter.hasFaces {
            parts.append(faces ? L10n.text("Mit Gesichtern", en: "With Faces") : L10n.text("Ohne Gesichter", en: "Without Faces"))
        }
        if filter.assetIds != nil { parts.append(L10n.text("Ähnliche Fotos", en: "Similar Photos")) }
        if filter.area != nil { parts.append(L10n.text("Ort", en: "Place")) }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func row(compact: Bool) -> some View {
        @Bindable var model = model
        return HStack(spacing: 8) {
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(
                    L10n.text("Datei, Ordner, Kamera, Stichwort", en: "File, folder, camera, keyword"),
                    text: $model.searchText)
                    .textFieldStyle(.plain)
                    .focused($searchIsFocused)
                    .onExitCommand { model.searchText = "" }
                if !model.searchText.isEmpty {
                    Button {
                        model.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help(L10n.text("Suchtext löschen", en: "Clear search text"))
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
            .overlay {
                if !model.searchText.isEmpty {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor)
                }
            }
            .frame(minWidth: 120, maxWidth: 260)
            .help(
                L10n.text(
                    """
                    Sucht in Dateiname, Ordner, Kamera, Objektiv, Stichwörtern, Personen,
                    Titel und Beschreibung (⌘F).
                    Mehrere Begriffe müssen alle vorkommen: island sony
                    Anführungszeichen halten Wörter zusammen: "Kap Verde"
                    Ein Minus schließt aus: island -sony
                    """,
                    en: """
                        Searches file name, folder, camera, lens, keywords, people,
                        title and description (⌘F).
                        Several terms must all occur: iceland sony
                        Quotes keep words together: "Cape Verde"
                        A minus excludes: iceland -sony
                        """
                )
            )
            // Also when the bar has just come back from under the loupe.
            .onChange(of: model.searchFieldWantsFocus, initial: true) { _, wantsFocus in
                guard wantsFocus else { return }
                model.searchFieldWantsFocus = false
                searchIsFocused = true
            }

            if compact {
                Button {
                    showsChoices = true
                } label: {
                    let title = L10n.text("Filter", en: "Filters")
                    Label(activeCount == 0 ? title : "\(title) (\(activeCount))",
                          systemImage: "line.3.horizontal.decrease.circle")
                }
                .modifier(FilterHighlight(isActive: activeCount > 0))
                // Downwards, so that it does not cover the view picker.
                .popover(isPresented: $showsChoices, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 10) { choices }
                        .frame(width: 290, alignment: .leading)
                        .padding()
                }
            } else {
                HStack(spacing: 8) { choices }.fixedSize()
            }
            Spacer()

            if model.filter.narrowsWithinScope || !model.searchText.isEmpty {
                Button(L10n.text("Zurücksetzen", en: "Reset")) { model.resetFilter() }
                    .help(L10n.text("Alle Filter aufheben", en: "Clear all filters"))
            }
            Button { showsTimeline.toggle() } label: { Image(systemName: "chart.bar.xaxis") }
                .buttonStyle(BarButtonStyle(isOn: showsTimeline))
                .help(L10n.text("Zeitleiste ein- oder ausblenden", en: "Show or hide the timeline"))
                .accessibilityLabel(L10n.text("Zeitleiste", en: "Timeline"))
                .accessibilityAddTraits(showsTimeline ? .isSelected : [])
        }
    }

    @ViewBuilder private var choices: some View {
        @Bindable var model = model
        FacetMenu(
            title: L10n.text("Kamera", en: "Camera"),
            allTitle: L10n.text("Alle Kameras", en: "All Cameras"),
            values: model.facets.cameras,
            selection: $model.filter.cameraModel
        )
        FacetMenu(
            title: L10n.text("Objektiv", en: "Lens"),
            allTitle: L10n.text("Alle Objektive", en: "All Lenses"),
            values: model.facets.lenses,
            selection: $model.filter.lens
        )

        ChoiceMenu(
            title: L10n.text("Stichwort", en: "Keyword"),
            options: [(nil, L10n.text("Alle Stichwörter", en: "All Keywords"))]
                + model.facets.keywords.map {
                    (Optional($0.id), "\(model.keywordTree.pathText(of: $0.id)) (\($0.photoCount))")
                },
            selection: $model.filter.keywordId,
            selectedTitle: { id in
                id.map { id in model.keywords.first { $0.id == id }?.name ?? "?" }
            }
        )
        .disabled(model.facets.keywords.isEmpty && model.filter.keywordId == nil)

        ChoiceMenu(
            title: L10n.text("Bewertung", en: "Rating"),
            options: [(0, L10n.text("Alle Bewertungen", en: "All Ratings"))]
                + (1...5).map { ($0, RatingText.stars($0) + ($0 < 5 ? L10n.text(" und mehr", en: " and up") : "")) },
            selection: $model.filter.minimumRating,
            selectedTitle: { $0 == 0 ? nil : "≥ " + RatingText.stars($0) }
        )
        ChoiceMenu(
            title: L10n.text("Markierung", en: "Flag"),
            options: [
                (nil, L10n.text("Alle Markierungen", en: "All Flags")),
                (.picked, Texts.title(for: .picked)),
                (.rejected, Texts.title(for: .rejected)),
                (.unflagged, Texts.title(for: .unflagged)),
            ],
            selection: $model.filter.flag,
            selectedTitle: { $0.map(Texts.title(for:)) }
        )

        ChoiceMenu(
            title: PhotoColor.menuTitle,
            options: [(nil, L10n.text("Alle Farben", en: "All Colors"))]
                + PhotoColor.allCases.map { (Optional($0), $0.title) },
            selection: $model.filter.colorLabel,
            selectedTitle: { $0?.title }
        )

        if model.analysisEnabled || model.filter.hasFaces != nil {
            ChoiceMenu(
                title: L10n.text("Personen", en: "People"),
                options: [
                    (nil, L10n.text("Mit und ohne Gesichter", en: "With and without Faces")),
                    (true, L10n.text("Mit Gesichtern", en: "With Faces")),
                    (false, L10n.text("Ohne Gesichter", en: "Without Faces")),
                ],
                selection: $model.filter.hasFaces,
                selectedTitle: {
                    $0.map { $0 ? L10n.text("Mit Gesichtern", en: "With Faces") : L10n.text("Ohne Gesichter", en: "Without Faces") }
                }
            )
            .help(
                L10n.text(
                    "Gesichter zählt Folio auf der Miniatur. Fotos, die noch nicht analysiert sind, zeigt keiner der beiden Filter.",
                    en: "Folio counts faces on the thumbnail. Photos that are not analysed yet match neither filter.")
            )
        }

        if model.filter.assetIds != nil {
            Button {
                model.filter.assetIds = nil
            } label: {
                Label(L10n.text("Ähnliche Fotos", en: "Similar Photos"), systemImage: "xmark")
            }
            .modifier(FilterHighlight(isActive: true))
            .help(L10n.text("Wieder alle Fotos zeigen", en: "Show all photos again"))
        }
        if model.filter.area != nil {
            Button {
                model.filter.area = nil
            } label: {
                Label(L10n.text("Ort", en: "Place"), systemImage: "xmark")
            }
            .modifier(FilterHighlight(isActive: true))
            .help(L10n.text("Ort aufheben", en: "Clear the place"))
        }
        if let range = model.filter.captureRange {
            Button {
                model.filter.captureRange = nil
            } label: {
                Label(CaptureRangeFormat.string(for: range), systemImage: "xmark")
            }
            .modifier(FilterHighlight(isActive: true))
            .help(L10n.text("Zeitraum aufheben", en: "Clear date range"))
        }
    }
}

/// A filter that is set stands out from those that let everything through. The system's
/// prominent style would lose its color whenever another app is in front.
private struct FilterHighlight: ViewModifier {
    let isActive: Bool

    func body(content: Content) -> some View {
        content.menuStyle(.button).buttonStyle(FilterButtonStyle(isActive: isActive))
    }
}

private struct FilterButtonStyle: ButtonStyle {
    let isActive: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(isActive ? .semibold : .regular))
            .foregroundStyle(isActive ? Color.white : Color.primary)
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(
                isActive ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary),
                in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.7 : 1)
    }
}

private struct FilterMenuLabel: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(spacing: 4) {
            Text(text).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).opacity(0.7)
                .accessibilityHidden(true)
        }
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
                Toggle(String("\(facet.value) (\(Texts.number(facet.count)))"), isOn: isSelected(facet.value))
            }
        } label: {
            FilterMenuLabel(selection ?? title)
        }
        .modifier(FilterHighlight(isActive: selection != nil))
        .accessibilityLabel(title)
        .accessibilityValue(selection ?? allTitle)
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

/// A menu that picks one of a fixed set of values. The label shows the choice, or the
/// menu's title while the neutral value is chosen.
private struct ChoiceMenu<Value: Hashable>: View {
    let title: String
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    /// The label for a value, or nil to show `title`.
    let selectedTitle: (Value) -> String?

    var body: some View {
        Menu {
            ForEach(options, id: \.value) { option in
                Toggle(
                    option.title,
                    isOn: Binding(
                        get: { selection == option.value },
                        set: { _ in selection = option.value }
                    )
                )
            }
        } label: {
            FilterMenuLabel(selectedTitle(selection) ?? title)
        }
        .modifier(FilterHighlight(isActive: selectedTitle(selection) != nil))
        .accessibilityLabel(title)
        .accessibilityValue(selectedTitle(selection) ?? "")
    }
}

/// Formats a capture range for the filter bar, e.g. „August 2016“ or „Aug. 2016 – Jan. 2017“.
enum CaptureRangeFormat {
    private static var locale: Locale { L10n.locale }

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
