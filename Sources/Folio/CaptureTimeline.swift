import Charts
import FolioCatalog
import FolioCore
import SwiftUI

/// Histogram of photos per month. Click a month to filter the grid to it, drag across
/// several months to select a longer range, click the selection again to clear it.
struct CaptureTimeline: View {
    let buckets: [TimelineBucket]
    let selection: Range<Date>?
    let onSelect: (Range<Date>?) -> Void

    /// The range under the pointer while a drag is in progress.
    @State private var choosingMonths = false
    @State private var dragRange: Range<Date>?

    private var highlighted: Range<Date>? { dragRange ?? selection }

    var body: some View {
        if buckets.isEmpty {
            Text(L10n.text("Keine Aufnahmen", en: "No Photos"))
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
        } else {
            HStack {
                chart.frame(height: 84)
                Button {
                    choosingMonths = true
                } label: {
                    Label(L10n.text("Zeitraum wählen", en: "Choose Months"), systemImage: "calendar")
                }
                .labelStyle(.iconOnly)
                .popover(isPresented: $choosingMonths) {
                    MonthPicker(buckets: buckets, selection: selection) { range in
                        onSelect(range)
                        choosingMonths = false
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .padding(.bottom, 4)
        }
    }

    /// For a timeline of up to two years, e.g. one folder with one shoot, the axis is
    /// labelled by month. Year marks would say too little there.
    /// Returns the number of months between marks, or nil for a longer timeline.
    private var monthAxisStep: Int? {
        guard let first = buckets.first, let last = buckets.last else { return nil }
        let months = (last.year - first.year) * 12 + (last.month - first.month) + 1
        guard months <= 24 else { return nil }
        return months <= 12 ? 1 : 2
    }

    /// The number of years between marks on a longer timeline, so that every year is
    /// named once at most and at most about twelve are named.
    private var yearAxisStep: Int {
        guard let first = buckets.first, let last = buckets.last else { return 1 }
        return max(1, (last.year - first.year + 12) / 12)
    }

    private static var monthLabel: Date.FormatStyle {
        var style = Date.FormatStyle(locale: L10n.locale, calendar: TimelineBucket.calendar)
            .month(.abbreviated).year()
        style.timeZone = TimelineBucket.calendar.timeZone
        return style
    }

    private var chart: some View {
        Chart(buckets) { bucket in
            if let interval = bucket.interval {
                BarMark(
                    x: .value(L10n.text("Monat", en: "Month"), interval.lowerBound, unit: .month, calendar: TimelineBucket.calendar),
                    y: .value(L10n.text("Fotos", en: "Photos"), bucket.count)
                )
                .foregroundStyle(color(for: interval))
            }
        }
        .chartYAxis(.hidden)
        .chartXAxis {
            if let step = monthAxisStep {
                AxisMarks(values: .stride(by: .month, count: step, calendar: TimelineBucket.calendar)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: Self.monthLabel)
                }
            } else {
                AxisMarks(values: .stride(by: .year, count: yearAxisStep, calendar: TimelineBucket.calendar)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.year())
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                guard
                                    let start = month(at: value.startLocation, proxy, geometry),
                                    let current = month(at: value.location, proxy, geometry)
                                else { return }
                                dragRange =
                                    min(start.lowerBound, current.lowerBound)
                                    ..< max(start.upperBound, current.upperBound)
                            }
                            .onEnded { _ in
                                guard let range = dragRange else { return }
                                dragRange = nil
                                onSelect(range == selection ? nil : range)
                            }
                    )
            }
        }
        .help(
            L10n.text(
                "Klicken wählt einen Monat, Ziehen einen Zeitraum. Erneutes Klicken hebt die Auswahl auf.",
                en: "Click selects a month, dragging selects a range. Click the selection again to clear it."
            )
        )
    }

    private func color(for interval: Range<Date>) -> Color {
        guard let highlighted else { return .accentColor.opacity(0.75) }
        return highlighted.overlaps(interval) ? .accentColor : .secondary.opacity(0.35)
    }

    /// The month under a point of the overlay, as a half-open range.
    private func month(at location: CGPoint, _ proxy: ChartProxy, _ geometry: GeometryProxy) -> Range<Date>? {
        guard let anchor = proxy.plotFrame else { return nil }
        let frame = geometry[anchor]
        let x = min(max(location.x - frame.origin.x, 0), frame.width)
        guard
            let date: Date = proxy.value(atX: x),
            let interval = TimelineBucket.calendar.dateInterval(of: .month, for: date)
        else {
            return nil
        }
        return interval.start..<interval.end
    }
}

/// The picker lists months with photos, using the chart's exact local-time bounds.
private struct MonthPicker: View {
    private let months: [Range<Date>]
    @State private var start: Date
    @State private var end: Date
    let choose: (Range<Date>?) -> Void

    init(buckets: [TimelineBucket], selection: Range<Date>?, choose: @escaping (Range<Date>?) -> Void) {
        let intervals = buckets.compactMap(\.interval).sorted { $0.lowerBound < $1.lowerBound }
        months = intervals
        let selected = intervals.filter { selection?.overlaps($0) ?? true }
        _start = State(initialValue: (selected.first ?? intervals.first)?.lowerBound ?? .now)
        _end = State(initialValue: (selected.last ?? intervals.last)?.upperBound ?? .now)
        self.choose = choose
    }

    var body: some View {
        VStack {
            Picker(L10n.text("Von", en: "From"), selection: $start) {
                ForEach(months, id: \.lowerBound) { month in
                    Text(CaptureRangeFormat.string(for: month)).tag(month.lowerBound)
                }
            }
            Picker(L10n.text("Bis", en: "Through"), selection: $end) {
                ForEach(months, id: \.upperBound) { month in
                    Text(CaptureRangeFormat.string(for: month)).tag(month.upperBound)
                }
            }
            HStack {
                Button(L10n.text("Aufheben", en: "Clear")) { choose(nil) }
                Button(L10n.text("Anwenden", en: "Apply")) {
                    if start < end { choose(start..<end) }
                }.disabled(start >= end).keyboardShortcut(.defaultAction)
            }
        }.padding().frame(width: 260)
    }
}
