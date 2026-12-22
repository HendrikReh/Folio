import AppKit
import FolioCatalog
import FolioCore
import FolioRender
import SwiftUI

/// The controls of the develop view.
struct DevelopPanel: View {
    @Environment(AppModel.self) private var model

    @AppStorage("develop.open.whiteBalance") private var showsWhiteBalance = true
    @AppStorage("develop.open.tone") private var showsTone = true
    @AppStorage("develop.open.presence") private var showsPresence = true
    @AppStorage("develop.open.curve") private var showsCurve = false
    @AppStorage("develop.open.hsl") private var showsHSL = false
    @AppStorage("develop.open.detail") private var showsDetail = false
    @AppStorage("develop.open.monochrome") private var showsMonochrome = false
    @AppStorage("develop.open.masks") private var showsMasks = false

    var body: some View {
        let develop = model.develop
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HistogramView(histogram: develop.histogram)
                    .frame(height: 84)
                if develop.isCropping {
                    CropControls()
                    Divider()
                }
                PresetMenu()
                Divider()
                section(.whiteBalance, isOpen: $showsWhiteBalance) { WhiteBalanceControls() }
                section(.tone, isOpen: $showsTone) { ToneControls() }
                section(.presence, isOpen: $showsPresence) { PresenceControls() }
                section(.monochrome, isOpen: $showsMonochrome) {
                    MixerControls(maskID: nil, mix: develop.settings.monochrome)
                }
                section(.curve, isOpen: $showsCurve) { CurveControls() }
                section(.hsl, isOpen: $showsHSL) { HSLControls() }
                section(.detail, isOpen: $showsDetail) { DetailControls() }
                section(L10n.text("Lokale Anpassungen", en: "Local Adjustments"), isOpen: $showsMasks,
                        isEdited: !develop.settings.masks.isEmpty) { MaskControls() }
            }
            .padding(12)
        }
        .disabled(develop.status != .ready)
    }

    private func section<Content: View>(
        _ part: DevelopSection, isOpen: Binding<Bool>, @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        section(part.title, isOpen: isOpen, isEdited: part.isEdited(model.develop.settings), reset: {
            model.develop.apply(L10n.text("\(part.title) zurücksetzen", en: "Reset \(part.title)")) { part.reset(&$0) }
        }, content: content)
    }

    /// The heading of a section that was changed carries a dot and a button that takes
    /// the changes back, also while the section is folded.
    private func section<Content: View>(
        _ title: String, isOpen: Binding<Bool>, isEdited: Bool, reset: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        DisclosureGroup(isExpanded: isOpen) {
            VStack(alignment: .leading, spacing: 6) { content() }
                .padding(.top, 6)
        } label: {
            HStack(spacing: 6) {
                // The whole line opens and closes the section, not the triangle alone.
                HStack(spacing: 6) {
                    Text(title).font(.headline)
                    if isEdited {
                        Circle().fill(Color.accentColor).frame(width: 6, height: 6)
                            .help(L10n.text("Geändert", en: "Changed"))
                            .accessibilityLabel(L10n.text("Geändert", en: "Changed"))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { isOpen.wrappedValue.toggle() }
                if isEdited, let reset {
                    let name = L10n.text("\(title) zurücksetzen", en: "Reset \(title)")
                    Button(action: reset) { Image(systemName: "arrow.counterclockwise") }
                        .buttonStyle(BarButtonStyle())
                        .help(name)
                        .accessibilityLabel(name)
                }
            }
            .frame(height: 24)
        }
    }
}

/// The name, track and displayed value share the same reset action.
struct DevelopSlider: View {
    @Environment(AppModel.self) private var model
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    var step = 1.0
    var neutral = 0.0
    var fractionDigits = 0
    var showsSign = true
    var tint: Color?
    let set: (Double) -> Void

    var body: some View {
        HStack(spacing: 6) {
            if let tint {
                Circle().fill(tint).frame(width: 9, height: 9)
            }
            Text(title)
                .lineLimit(1)
                .frame(width: tint == nil ? 84 : 69, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(count: 2, perform: reset)
            DevelopTrack(title: title, value: value, range: range, step: step, set: set,
                         commit: { model.develop.commit(title) }, reset: reset)
                .id(model.develop.assetId)
            Text(formatted)
                .monospacedDigit()
                .foregroundStyle(value == neutral ? .secondary : .primary)
                .frame(width: 44, alignment: .trailing)
                .contentShape(Rectangle())
                .onTapGesture(count: 2, perform: reset)
        }
        .font(.callout)
        .help(L10n.text("Doppelklick setzt den Regler zurück", en: "Double-click resets the control"))
    }

    private func reset() {
        guard value != neutral else { return }
        set(neutral)
        model.develop.commit(title)
    }

    private var formatted: String {
        let number = value.formatted(
            .number.precision(.fractionLength(fractionDigits))
                .sign(strategy: showsSign ? .always(includingZero: false) : .automatic)
                .locale(L10n.locale))
        return number
    }
}

/// Keep native slider tracking for drags, keyboard input and VoiceOver. AppKit
/// withholds the first track click until it knows whether the user clicked twice.
/// This keeps the intermediate track position out of the picture and Undo.
private struct DevelopTrack: NSViewRepresentable {
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    let step: Double
    let set: (Double) -> Void
    let commit: () -> Void
    let reset: () -> Void

    func makeNSView(context: Context) -> Track {
        let slider = Track()
        slider.controlSize = .small
        slider.isContinuous = true
        slider.target = slider
        slider.action = #selector(Track.changed)
        let click = NSClickGestureRecognizer(target: slider, action: #selector(Track.doubleClicked))
        click.numberOfClicksRequired = 2
        click.delaysPrimaryMouseButtonEvents = true
        slider.addGestureRecognizer(click)
        return slider
    }

    func updateNSView(_ slider: Track, context: Context) {
        slider.control = self
        slider.isEnabled = context.environment.isEnabled
        slider.setAccessibilityLabel(title)
        slider.minValue = range.lowerBound
        slider.maxValue = range.upperBound
        slider.doubleValue = value
    }

    static func dismantleNSView(_ slider: Track, coordinator: ()) {
        // A pending click must not edit a new photo when the old panel closes.
        slider.control = nil
    }

    final class Track: NSSlider {
        var control: DevelopTrack?
        private var lastPoint: NSPoint?

        @objc func doubleClicked() {
            if isEnabled { control?.reset() }
        }

        // Let the native cell calculate handle offsets and track positions.
        // Consume the events AppKit delivers after resolving the click gesture,
        // keeping all changes in a drag together until the button comes up.
        override func mouseDown(with event: NSEvent) {
            let point = convert(event.locationInWindow, from: nil)
            guard isEnabled, cell?.startTracking(at: point, in: self) == true else { return }
            lastPoint = point
            changed()
        }

        override func mouseDragged(with event: NSEvent) {
            let point = convert(event.locationInWindow, from: nil)
            guard let lastPoint,
                  cell?.continueTracking(last: lastPoint, current: point, in: self) == true else { return }
            self.lastPoint = point
            changed()
        }

        override func mouseUp(with event: NSEvent) {
            guard let lastPoint else { return }
            let point = convert(event.locationInWindow, from: nil)
            cell?.stopTracking(last: lastPoint, current: point, in: self, mouseIsUp: true)
            self.lastPoint = nil
            control?.commit()
        }

        override func keyDown(with event: NSEvent) {
            guard isEnabled, let control, event.hasNoCommandModifiers, (123...126).contains(event.keyCode) else {
                super.keyDown(with: event)
                return
            }
            let increase = event.keyCode == 124 || event.keyCode == 126
            doubleValue += increase ? control.step : -control.step
            changed()
        }

        @objc func changed() {
            guard isEnabled, let control else { return }
            let step = control.step
            control.set((doubleValue / step).rounded() * step)
            if lastPoint == nil { control.commit() }
        }
    }
}

private struct WhiteBalanceControls: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let develop = model.develop
        let balance = develop.whiteBalance
        let start = develop.startingWhiteBalance
        DevelopSlider(
            title: L10n.text("Temperatur", en: "Temperature"), value: balance.temperature,
            range: DevelopSettings.WhiteBalance.temperatureRange, step: 50, neutral: start.temperature,
            showsSign: false
        ) { develop.setWhiteBalance(temperature: $0) }
        DevelopSlider(
            title: L10n.text("Tönung", en: "Tint"), value: balance.tint,
            range: DevelopSettings.WhiteBalance.tintRange, neutral: start.tint
        ) { develop.setWhiteBalance(tint: $0) }
        Button(L10n.text("Wie Aufnahme", en: "As Shot")) {
            develop.apply(L10n.text("Weißabgleich wie Aufnahme", en: "White Balance As Shot")) { $0.whiteBalance = nil }
        }
        .controlSize(.small)
        .disabled(develop.settings.whiteBalance == nil)
    }
}

private struct ToneControls: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let develop = model.develop
        let tone = develop.settings.tone
        DevelopSlider(
            title: L10n.text("Belichtung", en: "Exposure"), value: tone.exposure, range: -5...5, step: 0.05,
            fractionDigits: 2
        ) { value in develop.change { $0.tone.exposure = value } }
        DevelopSlider(title: L10n.text("Kontrast", en: "Contrast"), value: tone.contrast, range: -100...100) { value in
            develop.change { $0.tone.contrast = value }
        }
        DevelopSlider(title: L10n.text("Lichter", en: "Highlights"), value: tone.highlights, range: -100...100) { value in
            develop.change { $0.tone.highlights = value }
        }
        DevelopSlider(title: L10n.text("Tiefen", en: "Shadows"), value: tone.shadows, range: -100...100) { value in
            develop.change { $0.tone.shadows = value }
        }
        DevelopSlider(title: L10n.text("Weiß", en: "Whites"), value: tone.whites, range: -100...100) { value in
            develop.change { $0.tone.whites = value }
        }
        DevelopSlider(title: L10n.text("Schwarz", en: "Blacks"), value: tone.blacks, range: -100...100) { value in
            develop.change { $0.tone.blacks = value }
        }
    }
}

private struct PresenceControls: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let develop = model.develop
        DevelopSlider(
            title: L10n.text("Dynamik", en: "Vibrance"), value: develop.settings.tone.vibrance, range: -100...100
        ) { value in develop.change { $0.tone.vibrance = value } }
        DevelopSlider(
            title: L10n.text("Sättigung", en: "Saturation"), value: develop.settings.tone.saturation, range: -100...100
        ) { value in develop.change { $0.tone.saturation = value } }
    }
}

private struct DetailControls: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let develop = model.develop
        let detail = develop.settings.detail
        DevelopSlider(
            title: L10n.text("Schärfen", en: "Sharpening"), value: detail.sharpenAmount, range: 0...100, showsSign: false
        ) { value in develop.change { $0.detail.sharpenAmount = value } }
        DevelopSlider(
            title: L10n.text("Radius", en: "Radius"), value: detail.sharpenRadius, range: 0.5...3, step: 0.1, neutral: 1,
            fractionDigits: 1, showsSign: false
        ) { value in develop.change { $0.detail.sharpenRadius = value } }
        .disabled(detail.sharpenAmount == 0)
        .help(L10n.text("Zum Ändern des Radius zuerst die Schärfe erhöhen.",
                        en: "Increase Sharpening to adjust the radius."))
        DevelopSlider(
            title: L10n.text("Rauschen", en: "Noise"), value: detail.noiseReduction, range: 0...100, showsSign: false
        ) { value in develop.change { $0.detail.noiseReduction = value } }
        if develop.source?.decoderReducesColorNoise == true {
            DevelopSlider(
                title: L10n.text("Farbrauschen", en: "Color Noise"), value: detail.colorNoiseReduction, range: 0...100,
                showsSign: false
            ) { value in develop.change { $0.detail.colorNoiseReduction = value } }
        }
        Text(
            L10n.text(
                "Schärfe und Rauschen beurteilst du am besten in der Lupe bei 100 %.",
                en: "Sharpness and noise are best judged in the loupe at 100 %.")
        )
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct HSLControls: View {
    @Environment(AppModel.self) private var model

    private enum Part: String, CaseIterable, Identifiable {
        case hue, saturation, luminance
        var id: String { rawValue }

        var title: String {
            switch self {
            case .hue: L10n.text("Farbton", en: "Hue")
            case .saturation: L10n.text("Sättigung", en: "Saturation")
            case .luminance: L10n.text("Luminanz", en: "Luminance")
            }
        }
    }

    @State private var part = Part.saturation

    var body: some View {
        let develop = model.develop
        Picker(L10n.text("Anteil", en: "Part"), selection: $part) {
            ForEach(Part.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        ForEach(DevelopSettings.ColorRange.allCases, id: \.self) { range in
            let shift = develop.settings.hsl[range]
            DevelopSlider(
                title: Self.title(for: range), value: value(of: shift), range: -100...100, tint: Self.color(for: range)
            ) { value in
                develop.change { settings in
                    var shift = settings.hsl[range]
                    switch part {
                    case .hue: shift.hue = value
                    case .saturation: shift.saturation = value
                    case .luminance: shift.luminance = value
                    }
                    settings.hsl[range] = shift
                }
            }
        }
        Button(L10n.text("Farbe zurücksetzen", en: "Reset Color")) {
            develop.apply(L10n.text("Farbe zurücksetzen", en: "Reset Color")) { $0.hsl = DevelopSettings.HSL() }
        }
        .controlSize(.small)
        .disabled(develop.settings.hsl.isNeutral)
    }

    private func value(of shift: DevelopSettings.HSLShift) -> Double {
        switch part {
        case .hue: shift.hue
        case .saturation: shift.saturation
        case .luminance: shift.luminance
        }
    }

    static func title(for range: DevelopSettings.ColorRange) -> String {
        switch range {
        case .red: L10n.text("Rot", en: "Red")
        case .orange: L10n.text("Orange", en: "Orange")
        case .yellow: L10n.text("Gelb", en: "Yellow")
        case .green: L10n.text("Grün", en: "Green")
        case .aqua: L10n.text("Aquamarin", en: "Aqua")
        case .blue: L10n.text("Blau", en: "Blue")
        case .purple: L10n.text("Lila", en: "Purple")
        case .magenta: L10n.text("Magenta", en: "Magenta")
        }
    }

    static func color(for range: DevelopSettings.ColorRange) -> Color {
        switch range {
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .aqua: .cyan
        case .blue: .blue
        case .purple: .purple
        case .magenta: .pink
        }
    }
}

/// The point curve: drag a point to move it, click the line to add one, drag a point
/// out of the box to remove it.
private struct CurveControls: View {
    @Environment(AppModel.self) private var model

    var maskID: UUID? = nil

    private var curves: DevelopSettings.Curves {
        let settings = model.develop.settings
        guard let maskID else { return settings.curve }
        return settings.masks.first { $0.id == maskID }?.effect.curve ?? .init()
    }

    private func setPoints(_ points: [DevelopSettings.CurvePoint], _ channel: DevelopSettings.CurveChannel,
                           commit name: String? = nil) {
        model.develop.change { settings in
            if let maskID {
                guard let i = settings.masks.firstIndex(where: { $0.id == maskID }) else { return }
                settings.masks[i].effect.curve[channel] = points
            } else {
                settings.curve[channel] = points
            }
        }
        if let name { model.develop.commit(name) }
    }

    /// The point being dragged.
    @State private var dragged: Int?

    private static let grabDistance = 14.0

    var body: some View {
        @Bindable var develop = model.develop
        Picker(L10n.text("Kanal", en: "Channel"), selection: $develop.curveChannel) {
            Text(L10n.text("Alle", en: "All")).tag(DevelopSettings.CurveChannel.luma)
            Text(L10n.text("Rot", en: "Red")).tag(DevelopSettings.CurveChannel.red)
            Text(L10n.text("Grün", en: "Green")).tag(DevelopSettings.CurveChannel.green)
            Text(L10n.text("Blau", en: "Blue")).tag(DevelopSettings.CurveChannel.blue)
        }
        .pickerStyle(.segmented)
        .labelsHidden()

        let channel = develop.curveChannel
        let points = Self.points(of: curves, channel)
        GeometryReader { geometry in
            let side = geometry.size.width
            Canvas { context, size in
                let box = CGRect(origin: .zero, size: size)
                context.fill(Path(box), with: .color(Color(white: 0.13)))
                var grid = Path()
                for step in 1...3 {
                    let offset = size.width * Double(step) / 4
                    grid.move(to: CGPoint(x: offset, y: 0))
                    grid.addLine(to: CGPoint(x: offset, y: size.height))
                    grid.move(to: CGPoint(x: 0, y: offset))
                    grid.addLine(to: CGPoint(x: size.width, y: offset))
                }
                context.stroke(grid, with: .color(.white.opacity(0.12)), lineWidth: 0.5)
                var diagonal = Path()
                diagonal.move(to: CGPoint(x: 0, y: size.height))
                diagonal.addLine(to: CGPoint(x: size.width, y: 0))
                context.stroke(diagonal, with: .color(.white.opacity(0.18)), style: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))

                let samples = CurveShape.samples(of: points, count: 160)
                var line = Path()
                for (index, value) in samples.enumerated() {
                    let point = CGPoint(
                        x: size.width * Double(index) / Double(samples.count - 1), y: size.height * (1 - value))
                    if index == 0 { line.move(to: point) } else { line.addLine(to: point) }
                }
                context.stroke(line, with: .color(Self.color(for: channel)), lineWidth: 1.5)
                for point in points {
                    let centre = CGPoint(x: size.width * point.x, y: size.height * (1 - point.y))
                    let dot = Path(ellipseIn: CGRect(x: centre.x - 4, y: centre.y - 4, width: 8, height: 8))
                    context.fill(dot, with: .color(.white))
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in drag(to: value.location, side: side, channel: channel) }
                    .onEnded { value in endDrag(at: value.location, side: side, channel: channel) }
            )
            .accessibilityLabel(L10n.text("Gradationskurve", en: "Tone curve"))
        }
        .aspectRatio(1, contentMode: .fit)

        DisclosureGroup(L10n.text("Kurvenpunkte", en: "Curve Points")) {
            ForEach(points.indices, id: \.self) { i in
                let label = L10n.text("Punkt \(i + 1)", en: "Point \(i + 1)")
                let interior = i > 0 && i < points.count - 1
                HStack {
                    Text(label)
                    Spacer()
                    if interior {
                        Button(L10n.text("Entfernen", en: "Remove")) {
                            var updated = points
                            updated.remove(at: i)
                            setPoints(updated, channel, commit: label)
                        }.accessibilityLabel(L10n.text("\(label) entfernen", en: "Remove \(label)"))
                    }
                }
                if interior {
                    let lo = points[i - 1].x + 0.02
                    let hi = max(lo, points[i + 1].x - 0.02)
                    PercentControl(name: L10n.text("\(label) Eingang", en: "\(label) input"),
                                   value: points[i].x, bounds: lo...hi) { value in
                        var updated = points
                        updated[i].x = value
                        setPoints(updated, channel, commit: label)
                    }
                }
                PercentControl(name: L10n.text("\(label) Ausgang", en: "\(label) output"),
                               value: points[i].y) { value in
                    var updated = points
                    updated[i].y = value
                    setPoints(updated, channel, commit: label)
                }
            }
            if let i = points.indices.dropLast().max(by: {
                points[$0 + 1].x - points[$0].x < points[$1 + 1].x - points[$1].x
            }), points[i + 1].x - points[i].x >= 0.04 {
                Button(L10n.text("Punkt hinzufügen", en: "Add Point")) {
                    var updated = points
                    updated.insert(.init(x: (points[i].x + points[i + 1].x) / 2,
                                         y: (points[i].y + points[i + 1].y) / 2), at: i + 1)
                    setPoints(updated, channel, commit: L10n.text("Punkt hinzufügen", en: "Add Point"))
                }
            }
        }
        Button(L10n.text("Kurve zurücksetzen", en: "Reset Curve")) {
            setPoints([], channel, commit: L10n.text("Kurve zurücksetzen", en: "Reset Curve"))
        }
        .controlSize(.small)
        .disabled(curves[channel].isEmpty)
    }

    private static func points(
        of curves: DevelopSettings.Curves, _ channel: DevelopSettings.CurveChannel
    ) -> [DevelopSettings.CurvePoint] {
        let stored = curves[channel]
        return stored.count >= 2 ? stored.sorted { $0.x < $1.x } : DevelopSettings.Curves.straight
    }

    private static func color(for channel: DevelopSettings.CurveChannel) -> Color {
        switch channel {
        case .luma: .white
        case .red: .red
        case .green: .green
        case .blue: .blue
        }
    }

    private func drag(to location: CGPoint, side: Double, channel: DevelopSettings.CurveChannel) {
        var points = Self.points(of: curves, channel)
        let x = min(max(location.x / side, 0), 1)
        let y = min(max(1 - location.y / side, 0), 1)

        if dragged == nil {
            // Take the point under the pointer, or put a new one on the line there.
            let near = points.indices.min { a, b in
                distance(points[a], location, side) < distance(points[b], location, side)
            }
            if let near, distance(points[near], location, side) <= Self.grabDistance {
                dragged = near
            } else {
                let index = points.firstIndex { $0.x > x } ?? points.count
                points.insert(.init(x: x, y: y), at: index)
                dragged = index
            }
        }
        guard let index = dragged, points.indices.contains(index) else { return }
        // The two ends stay at the edges; a point in between stays between its neighbours.
        if index == 0 {
            points[index] = .init(x: 0, y: y)
        } else if index == points.count - 1 {
            points[index] = .init(x: 1, y: y)
        } else {
            let lower = points[index - 1].x + 0.02
            let upper = points[index + 1].x - 0.02
            points[index] = .init(x: min(max(x, lower), max(lower, upper)), y: y)
        }
        setPoints(points, channel)
    }

    private func endDrag(at location: CGPoint, side: Double, channel: DevelopSettings.CurveChannel) {
        let develop = model.develop
        defer {
            dragged = nil
            develop.commit(L10n.text("Gradationskurve", en: "Tone Curve"))
        }
        // A point dragged well out of the box is taken off the curve.
        guard let index = dragged else { return }
        var points = Self.points(of: curves, channel)
        let outside = location.x < -24 || location.x > side + 24 || location.y < -24 || location.y > side + 24
        if outside, index > 0, index < points.count - 1 {
            points.remove(at: index)
            setPoints(points, channel)
        }
    }

    private func distance(_ point: DevelopSettings.CurvePoint, _ location: CGPoint, _ side: Double) -> Double {
        hypot(point.x * side - location.x, (1 - point.y) * side - location.y)
    }
}

/// The controls of the crop tool, shown while it is open.
private struct CropControls: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var develop = model.develop
        let crop = develop.settings.crop ?? DevelopSettings.Crop()
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.text("Freistellen", en: "Crop")).font(.headline)
            Picker(L10n.text("Seitenverhältnis", en: "Aspect Ratio"), selection: $develop.aspect) {
                ForEach(DevelopModel.Aspect.allCases) { Text($0.title).tag($0) }
            }
            .controlSize(.small)
            .onChange(of: develop.aspect) { _, aspect in fit(aspect) }
            DisclosureGroup(L10n.text("Ausschnitt in Prozent", en: "Crop Percentages")) {
                cropControl(L10n.text("Links", en: "Left"), crop, \.x, 0...max(0, 1 - crop.w))
                cropControl(L10n.text("Oben", en: "Top"), crop, \.y, 0...max(0, 1 - crop.h))
                cropControl(L10n.text("Breite", en: "Width"), crop, \.w, 0.01...max(0.01, 1 - crop.x))
                cropControl(L10n.text("Höhe", en: "Height"), crop, \.h, 0.01...max(0.01, 1 - crop.y))
            }
            DevelopSlider(
                title: L10n.text("Ausrichten", en: "Straighten"), value: crop.angle, range: -45...45, step: 0.1,
                fractionDigits: 1
            ) { value in
                develop.change { settings in
                    var crop = settings.crop ?? DevelopSettings.Crop()
                    crop.angle = value
                    settings.crop = crop
                }
            }
            RotationButtons()
            .controlSize(.small)
            HStack {
                Button(L10n.text("Ausschnitt zurücksetzen", en: "Reset Crop")) {
                    develop.aspect = .free
                    develop.apply(L10n.text("Ausschnitt zurücksetzen", en: "Reset Crop")) { $0.crop = nil }
                }
                .disabled(develop.settings.crop == nil)
                Spacer()
                Button(L10n.text("Fertig", en: "Done")) { develop.toggleCrop() }
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.small)
        }
    }

    private func cropControl(_ label: String, _ crop: DevelopSettings.Crop,
                             _ key: WritableKeyPath<DevelopSettings.Crop, Double>,
                             _ bounds: ClosedRange<Double>) -> some View {
        PercentControl(name: label, value: crop[keyPath: key], bounds: bounds) { value in
            var next = crop
            next[keyPath: key] = value
            if key == \.w || key == \.h { model.develop.aspect = .free }
            model.develop.apply(label) { $0.crop = next.normalized }
        }
    }

    /// The largest crop of the chosen proportions, in the middle of the frame.
    private func fit(_ aspect: DevelopModel.Aspect) {
        let develop = model.develop
        let frame = develop.frameSize
        guard var ratio = aspect.ratio(frame: frame), frame.width > 0, frame.height > 0 else { return }
        if frame.height > frame.width { ratio = 1 / ratio }
        let shareRatio = ratio * frame.height / frame.width
        var width = 1.0
        var height = width / shareRatio
        if height > 1 {
            height = 1
            width = shareRatio
        }
        develop.apply(L10n.text("Seitenverhältnis", en: "Aspect Ratio")) { settings in
            var crop = settings.crop ?? DevelopSettings.Crop()
            crop.rect = CGRect(x: (1 - width) / 2, y: (1 - height) / 2, width: width, height: height)
            settings.crop = crop.normalized
        }
    }
}

/// Presets: apply one, save the current settings as one, delete one.
private struct PresetMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack {
            Menu(L10n.text("Vorgaben", en: "Presets")) {
                ForEach(model.presets) { preset in
                    Button(preset.name) { model.applyPreset(preset) }
                }
                if !model.presets.isEmpty { Divider() }
                Button(L10n.text("Als Vorgabe sichern …", en: "Save as Preset …")) { model.promptForNewPreset() }
                    .disabled(!model.develop.settings.hasColorChanges)
                if !model.presets.isEmpty {
                    Menu(L10n.text("Vorgabe löschen", en: "Delete Preset")) {
                        ForEach(model.presets) { preset in
                            Button(preset.name) { model.deletePreset(preset) }
                        }
                    }
                }
            }
            .controlSize(.small)
            .fixedSize()
            Spacer()
        }
    }
}

/// The histogram of the picture as shown: the three channels on top of each other.
struct HistogramView: View {
    private var preferences = ClippingPreferences()
    let histogram: Histogram?

    init(histogram: Histogram?) {
        self.histogram = histogram
    }

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: 0.13)))
            guard let histogram else { return }
            // The ends hold whatever is clipped and would flatten everything else.
            let peak = [histogram.red, histogram.green, histogram.blue]
                .map { $0[2..<254].max() ?? 0 }.max() ?? 0
            guard peak > 0 else { return }
            context.blendMode = .plusLighter
            for (bins, color) in [
                (histogram.red, Color(red: 0.85, green: 0.2, blue: 0.2)),
                (histogram.green, Color(red: 0.2, green: 0.7, blue: 0.25)),
                (histogram.blue, Color(red: 0.25, green: 0.35, blue: 0.9)),
            ] {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: size.height))
                for (index, count) in bins.enumerated() {
                    let height = min(Double(count) / Double(peak), 1) * (size.height - 2)
                    path.addLine(to: CGPoint(x: size.width * Double(index) / 255, y: size.height - height))
                }
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.closeSubpath()
                context.fill(path, with: .color(color))
            }
        }
        .accessibilityLabel(L10n.text("Histogramm", en: "Histogram"))
        .overlay(alignment: .topLeading) {
            clipSwitch(preferences.$shadows, color: .blue, clipped: (histogram?.clipping.shadows ?? 0) > 0,
                       title: L10n.text("Beschnittene Tiefen blau anzeigen", en: "Show clipped shadows in blue"))
        }
        .overlay(alignment: .topTrailing) {
            clipSwitch(preferences.$highlights, color: .red, clipped: (histogram?.clipping.highlights ?? 0) > 0,
                       title: L10n.text("Beschnittene Lichter rot anzeigen", en: "Show clipped highlights in red"))
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private func clipSwitch(_ enabled: Binding<Bool>, color: Color, clipped: Bool, title: String) -> some View {
        Toggle(isOn: enabled) {
            Image(systemName: clipped ? "triangle.fill" : "triangle")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 23, height: 22)
                .background(enabled.wrappedValue ? color : .black.opacity(0.55), in: RoundedRectangle(cornerRadius: 4))
                .contentShape(Rectangle())
        }
        .toggleStyle(.button)
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }
}

/// Local adjustments: gradients that change one part of the picture.
struct MaskControls: View {
    @Environment(AppModel.self) private var model
    @State private var skyTask: Task<Void, Never>?
    @State private var selected: UUID?

    var body: some View {
        let develop = model.develop
        let masks = develop.settings.masks
        // Keep the buttons usable even in a narrow panel.
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
            GridRow {
                Button {
                    add(.linear)
                } label: {
                    Label(L10n.text("Verlauf", en: "Gradient"), systemImage: "rectangle.tophalf.inset.filled")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Button {
                    add(.radial)
                } label: {
                    Label(L10n.text("Radial", en: "Radial"), systemImage: "circle.dashed")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            GridRow {
                Button {
                    add(.subject)
                } label: {
                    Label(L10n.text("Motiv", en: "Subject"), systemImage: "person.crop.rectangle")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Button {
                    skyTask = Task { @MainActor in
                        if let id = await develop.selectSky() { selected = id }
                    }
                } label: {
                    Label(L10n.text("Himmel", en: "Select Sky"), systemImage: "cloud.sun")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .help(L10n.text("Himmel auswählen", en: "Select Sky"))
                .disabled(develop.source == nil || develop.isCropping || develop.skySelection == .detecting)
                .onDisappear { skyTask?.cancel() }
            }
            GridRow {
                Button {
                    add(.brush)
                } label: {
                    Label(L10n.text("Pinsel", en: "Brush"), systemImage: "paintbrush.pointed")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Button {
                    add(.luminosity)
                } label: {
                    Label(Self.title(for: .luminosity), systemImage: "circle.lefthalf.filled")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .controlSize(.small)

        Group {
            switch develop.skySelection {
            case .idle: EmptyView()
            case .detecting:
                HStack {
                    ProgressView().controlSize(.small)
                    Text(L10n.text("Himmel wird gesucht …", en: "Finding sky…"))
                }
            case .empty:
                Text(L10n.text("Kein Himmel erkannt. Verwende den Pinsel für eine manuelle Auswahl.",
                               en: "No sky detected. Use the brush to select it manually."))
            case .unavailable:
                Text(L10n.text("Himmelsauswahl nicht verfügbar. Prüfe die Bilddatei und die Folio-Installation.",
                               en: "Sky selection unavailable. Check the image file and your Folio installation."))
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)

        ForEach(Array(masks.enumerated()), id: \.element.id) { index, mask in
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Button {
                        selected = selected == mask.id ? nil : mask.id
                        if develop.paintingMaskID != selected { develop.paintingMaskID = nil }
                        if develop.maskPreviewID != selected { develop.preview(nil) }
                    } label: {
                        Label(
                            "\(index + 1) · \(Self.title(for: mask.kind))",
                            systemImage: selected == mask.id ? "chevron.down" : "chevron.right")
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button {
                        develop.apply(L10n.text("Maske umschalten", en: "Toggle Mask")) { settings in
                            if let i = settings.masks.firstIndex(where: { $0.id == mask.id }) {
                                settings.masks[i].effect.enabled.toggle()
                            }
                        }
                    } label: {
                        Image(systemName: mask.effect.enabled ? "eye" : "eye.slash")
                    }
                    .buttonStyle(.borderless)
                    .help(L10n.text("Anpassung ein- oder ausblenden", en: "Show or hide adjustment"))
                    Button {
                        var copy = mask
                        copy.id = UUID()
                        selected = copy.id
                        develop.paintingMaskID = nil
                        develop.apply(L10n.text("Maske duplizieren", en: "Duplicate Mask")) { $0.masks.append(copy) }
                    } label: {
                        Image(systemName: "plus.square.on.square")
                    }
                    .buttonStyle(.borderless)
                    .help(L10n.text("Maske duplizieren", en: "Duplicate mask"))
                    Button {
                        if develop.paintingMaskID == mask.id { develop.paintingMaskID = nil }
                        develop.apply(L10n.text("Maske löschen", en: "Delete Mask")) { settings in
                            settings.masks.removeAll { $0.id == mask.id }
                            for i in settings.masks.indices where settings.masks[i].selection.other == mask.id {
                                settings.masks[i].selection.other = nil
                            }
                        }
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(L10n.text("Maske löschen", en: "Delete mask"))
                }
                if selected == mask.id {
                    MaskEditor(mask: mask)
                }
            }
            .padding(8)
            .background(Color(white: 0.5).opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
        }
        if masks.isEmpty {
            Text(
                L10n.text(
                    "Ein Verlauf oder eine Maske ändert nur einen Teil des Bildes, etwa einen zu hellen Himmel. Mit dem Pinsel malen Sie die Stelle selbst.",
                    en: "A gradient or mask changes one part of the picture only, such as a sky that is too bright. With the brush you paint the area yourself.")
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func add(_ kind: DevelopSettings.LocalAdjustment.Kind) {
        var mask = DevelopSettings.LocalAdjustment(kind: kind)
        // A luminosity mask starts with a coverage preview and no adjustment.
        if kind != .luminosity { mask.exposure = kind == .linear ? -0.5 : 0.5 }
        selected = mask.id
        model.develop.paintingMaskID = nil
        model.develop.apply(L10n.text("Maske hinzufügen", en: "Add Mask")) { $0.masks.append(mask) }
        // A new brush mask covers nothing yet: the next drag over the picture paints.
        if kind == .brush { model.develop.paintingMaskID = mask.id }
        if kind == .luminosity { model.develop.preview(mask.id) }
    }

    static func title(for kind: DevelopSettings.LocalAdjustment.Kind) -> String {
        switch kind {
        case .linear: L10n.text("Linearer Verlauf", en: "Linear Gradient")
        case .radial: L10n.text("Radialer Verlauf", en: "Radial Gradient")
        case .subject: L10n.text("Motiv", en: "Subject")
        case .sky: L10n.text("Himmel", en: "Sky")
        case .brush: L10n.text("Pinsel", en: "Brush")
        case .luminosity: L10n.text("Luminanzmaske", en: "Luminosity Mask")
        }
    }
}

private struct MaskEditor: View {
    @Environment(AppModel.self) private var model
    let mask: DevelopSettings.LocalAdjustment

    var body: some View {
        SelectionControls(mask: mask)
        Divider()
        MaskEffectControls(mask: mask)
        DisclosureGroup(L10n.text("Lokale Gradationskurve", en: "Local Tone Curve")) {
            CurveControls(maskID: mask.id)
        }
        slider(L10n.text("Belichtung", en: "Exposure"), mask.exposure, -4...4, step: 0.05, digits: 2) { $0.exposure = $1 }
        slider(L10n.text("Kontrast", en: "Contrast"), mask.contrast, -100...100) { $0.contrast = $1 }
        slider(L10n.text("Sättigung", en: "Saturation"), mask.saturation, -100...100) { $0.saturation = $1 }
        slider(L10n.text("Wärme", en: "Warmth"), mask.warmth, -100...100) { $0.warmth = $1 }
        Divider()
        switch mask.kind {
        case .linear:
            slider(L10n.text("Anfang X", en: "Start X"), mask.x1 * 100, 0...100, neutral: 50, geometry: true) { $0.x1 = $1 / 100 }
            slider(L10n.text("Anfang Y", en: "Start Y"), mask.y1 * 100, 0...100, neutral: 0, geometry: true) { $0.y1 = $1 / 100 }
            slider(L10n.text("Ende X", en: "End X"), mask.x2 * 100, 0...100, neutral: 50, geometry: true) { $0.x2 = $1 / 100 }
            slider(L10n.text("Ende Y", en: "End Y"), mask.y2 * 100, 0...100, neutral: 50, geometry: true) { $0.y2 = $1 / 100 }
        case .radial:
            slider(L10n.text("Mitte X", en: "Center X"), mask.x1 * 100, 0...100, neutral: 50, geometry: true) { $0.x1 = $1 / 100 }
            slider(L10n.text("Mitte Y", en: "Center Y"), mask.y1 * 100, 0...100, neutral: 50, geometry: true) { $0.y1 = $1 / 100 }
            slider(L10n.text("Breite", en: "Width"), mask.x2 * 100, 2...100, neutral: 30, geometry: true) { $0.x2 = $1 / 100 }
            slider(L10n.text("Höhe", en: "Height"), mask.y2 * 100, 2...100, neutral: 30, geometry: true) { $0.y2 = $1 / 100 }
            slider(L10n.text("Weiche Kante", en: "Feather"), mask.feather, 0...100, neutral: 50, geometry: true) { $0.feather = $1 }
        case .sky:
            slider(L10n.text("Weiche Kante", en: "Feather"), mask.feather, 0...100, neutral: 50, geometry: true) { $0.feather = $1 }
        case .subject:
            Text(
                L10n.text(
                    "Folio erkennt das Motiv im Vordergrund selbst.",
                    en: "Folio finds the subject in the foreground by itself.")
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        case .luminosity:
            EmptyView()
        case .brush:
            BrushControls(mask: mask)
            slider(L10n.text("Weiche Kante", en: "Feather"), mask.feather, 0...100, neutral: 50, geometry: true) { $0.feather = $1 }
        }
    }

    private func slider(
        _ title: String, _ value: Double, _ range: ClosedRange<Double>, step: Double = 1, neutral: Double = 0,
        digits: Int = 0, geometry: Bool = false, _ set: @escaping (inout DevelopSettings.LocalAdjustment, Double) -> Void
    ) -> some View {
        DevelopSlider(
            title: title, value: value, range: range, step: step, neutral: neutral, fractionDigits: digits,
            showsSign: !geometry
        ) { newValue in
            model.develop.change(keepingMaskPreview: geometry) { settings in
                if let index = settings.masks.firstIndex(where: { $0.id == mask.id }) {
                    set(&settings.masks[index], newValue)
                }
            }
        }
    }
}

/// Painting, the brush's width, erasing and clearing for a brush mask.
private struct BrushControls: View {
    @Environment(AppModel.self) private var model
    let mask: DevelopSettings.LocalAdjustment

    var body: some View {
        let develop = model.develop
        HStack {
            Toggle(
                isOn: Binding(
                    get: { develop.paintingMaskID == mask.id },
                    set: { develop.paintingMaskID = $0 ? mask.id : nil })
            ) {
                Label(L10n.text("Malen", en: "Paint"), systemImage: "paintbrush.pointed")
            }
            .toggleStyle(.button)
            .help(L10n.text("Auf dem Bild malen; Esc hört auf", en: "Paint on the picture; Esc stops"))
            Toggle(
                isOn: Binding(
                    get: { develop.brushErases },
                    set: { erases in
                        develop.brushErases = erases
                        // Erasing is painting too.
                        if erases { develop.paintingMaskID = mask.id }
                    })
            ) {
                Label(L10n.text("Radieren", en: "Erase"), systemImage: "eraser")
            }
            .toggleStyle(.button)
            .help(L10n.text("Nimmt Gemaltes weg; Wahltaste gedrückt halten tut dasselbe", en: "Takes paint away; holding Option does the same"))
            Spacer()
            Button(L10n.text("Leeren", en: "Clear")) {
                develop.apply(L10n.text("Pinselmaske leeren", en: "Clear Brush Mask"), keepingMaskPreview: true) { settings in
                    if let index = settings.masks.firstIndex(where: { $0.id == mask.id }) {
                        settings.masks[index].strokes = []
                    }
                }
            }
            .disabled(mask.strokes.isEmpty)
        }
        .controlSize(.small)
        DevelopSlider(
            title: L10n.text("Größe", en: "Size"), value: develop.brushSize * 100, range: 0.5...40, step: 0.5,
            neutral: 5, fractionDigits: 1, showsSign: false
        ) { develop.brushSize = $0 / 100 }
        BrushDynamics()
        Text(
            L10n.text(
                "Größe in Prozent der langen Bildkante. [ und ] ändern sie. ⇧ verbindet zwei Punkte.",
                en: "Size as a percentage of the long edge. [ and ] resize. Shift connects two points.")
        )
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Native increment and decrement actions work with the keyboard and VoiceOver.
private struct PercentControl: View {
    let name: String
    let value: Double
    var bounds: ClosedRange<Double> = 0...1
    let change: (Double) -> Void

    var body: some View {
        let formatted = value.formatted(.percent.precision(.fractionLength(0...1)).locale(L10n.locale))
        Stepper(value: Binding(get: { value }, set: { change($0) }), in: bounds, step: 0.01) {
            LabeledContent(name, value: formatted)
        }
        .accessibilityLabel(name)
        .accessibilityValue(formatted)
        .controlSize(.small)
    }
}
