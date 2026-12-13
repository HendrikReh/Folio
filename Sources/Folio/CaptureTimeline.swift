import Charts
import FolioCatalog
import SwiftUI

/// Histogram of photos per month. Click a month to filter the grid to it, drag across
/// several months to select a longer range, click the selection again to clear it.
struct CaptureTimeline: View {
    let buckets: [TimelineBucket]
    let selection: Range<Date>?
    let onSelect: (Range<Date>?) -> Void

    /// The range under the pointer while a drag is in progress.
    @State private var dragRange: Range<Date>?

    private var highlighted: Range<Date>? { dragRange ?? selection }

    var body: some View {
        if buckets.isEmpty {
            Text("Keine Aufnahmen")
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
        } else {
            chart
                .frame(height: 84)
                .padding(.horizontal, 10)
                .padding(.bottom, 4)
        }
    }

    private var chart: some View {
        Chart(buckets) { bucket in
            if let interval = bucket.interval {
                BarMark(
                    x: .value("Monat", interval.lowerBound, unit: .month, calendar: TimelineBucket.calendar),
                    y: .value("Fotos", bucket.count)
                )
                .foregroundStyle(color(for: interval))
            }
        }
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 12)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.year())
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
        .help("Klicken wählt einen Monat, Ziehen einen Zeitraum. Erneutes Klicken hebt die Auswahl auf.")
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
