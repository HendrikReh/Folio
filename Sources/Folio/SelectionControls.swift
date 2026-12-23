import AppKit
import UniformTypeIdentifiers
import FolioCore
import FolioRender
import SwiftUI

private typealias Mask = DevelopSettings.LocalAdjustment

/// Buttons commit a whole edit, sliders reuse the panel's drag/commit cycle.
struct MaskEdit {
    let model: DevelopModel
    let mask: DevelopSettings.LocalAdjustment
    var keepPreview = true

    @MainActor func set<Value>(
        _ key: WritableKeyPath<DevelopSettings.LocalAdjustment, Value>, _ value: Value, name: String? = nil
    ) {
        model.change(keepingMaskPreview: keepPreview) { $0.updateMask(mask.id) { $0[keyPath: key] = value } }
        if let name { model.commit(name) }
    }

    @MainActor func binding<Value>(
        _ key: WritableKeyPath<DevelopSettings.LocalAdjustment, Value>, _ name: String
    ) -> Binding<Value> {
        Binding(get: { mask[keyPath: key] }, set: { set(key, $0, name: name) })
    }

    /// `range` and `step` are what the slider shows: the stored value times `scale`. It
    /// resets to what a new mask of this kind has.
    @MainActor func slider(
        _ title: String, _ key: WritableKeyPath<DevelopSettings.LocalAdjustment, Double>,
        _ range: ClosedRange<Double>, scale: Double = 1, step: Double = 1, digits: Int? = nil, showsSign: Bool = false
    ) -> some View {
        DevelopSlider(title: title, value: mask[keyPath: key] * scale, range: range, step: step,
                      neutral: Mask(kind: mask.kind)[keyPath: key] * scale,
                      fractionDigits: digits ?? (step < 1 ? 1 : 0), showsSign: showsSign) { set(key, $0 / scale) }
    }
}

struct SelectionControls: View {
    @Environment(AppModel.self) private var model
    let mask: DevelopSettings.LocalAdjustment
    @State private var writing = false
    private var edit: MaskEdit { MaskEdit(model: model.develop, mask: mask) }

    var body: some View {
        let d = model.develop
        let invert = L10n.text("Umkehren", en: "Invert")
        let constraint = L10n.text("Ton- oder Farbauswahl", en: "Limit by Tone or Color")
        VStack(alignment: .leading, spacing: 6) {
            preview
            if mask.kind != .luminosity {
                Toggle(constraint, isOn: edit.binding(\.selection.constrain, constraint))
            }
            if mask.kind == .luminosity || mask.selection.constrain {
                sources
            }
            if mask.kind == .linear || mask.kind == .radial { gradients }
            HStack {
                Toggle(invert, isOn: edit.binding(\.invert, invert))
                Spacer()
                if d.maskPreviewID == mask.id && d.maskDisplay == .sample {
                    Text(L10n.text("Ins Bild klicken", en: "Click the image"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Button {
                saveMask()
            } label: {
                Label(L10n.text("Maske als TIFF sichern …", en: "Save Mask as TIFF…"), systemImage: "square.and.arrow.down")
            }.disabled(writing || d.source == nil)
            DisclosureGroup(L10n.text("Maske verfeinern", en: "Refine Mask")) {
                VStack(spacing: 5) {
                    edit.slider(L10n.text("Verstärkung", en: "Gain"), \.selection.gain, 0.1...8, step: 0.1)
                    edit.slider(L10n.text("Weichzeichner", en: "Blur"), \.selection.blur, 0...100)
                }.padding(.top, 4)
            }
            if d.settings.masks.first?.id != mask.id { calculator }
        }
        .controlSize(.small)
        .onDisappear {
            if d.maskPreviewID == mask.id { d.preview(nil) }
            if d.paintingMaskID == mask.id { d.paintingMaskID = nil }
            if d.drawingGradientID == mask.id { d.drawingGradientID = nil }
        }
    }

    private func saveMask() {
        let d = model.develop
        guard let source = d.source else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.tiff]
        let suffix = L10n.text("Maske", en: "Mask")
        panel.nameFieldStringValue = (d.fileName as NSString).deletingPathExtension + "-" + suffix + ".tif"
        panel.title = L10n.text("16-Bit-Maske sichern", en: "Save 16-bit Mask")
        let settings = d.settings
        let id = mask.id
        guard panel.runModal() == .OK, let url = panel.url else { return }
        writing = true
        Task {
            defer { writing = false }
            do {
                try await PictureWork.run(qos: .userInitiated) {
                    try RenderEngine.shared.writeMask(id, source: source, settings: settings, to: url)
                }
            } catch {
                model.errorMessage = error.localizedDescription
            }
        }
    }

    private var preview: some View {
        let d = model.develop
        let display = d.maskPreviewID == mask.id ? d.maskDisplay : nil
        return Picker(L10n.text("Vorschau", en: "Preview"), selection: Binding<MaskDisplay?>(
            get: { display },
            set: { mode in d.preview(mode == nil ? nil : mask.id, as: mode ?? .grayscale) })
        ) {
            Text(L10n.text("Foto", en: "Photo")).tag(nil as MaskDisplay?)
            Text(L10n.text("Maske", en: "Mask")).tag(Optional(MaskDisplay.grayscale))
            Text(L10n.text("Overlay", en: "Overlay")).tag(Optional(MaskDisplay.overlay))
            if display == .sample { Image(systemName: "eyedropper").tag(Optional(MaskDisplay.sample)) }
        }
        .pickerStyle(.segmented).labelsHidden()
        .help(L10n.text("Weiß wirkt voll. Grau wirkt anteilig. Magenta zeigt die Auswahl im Foto.",
                         en: "White applies the full effect. Gray applies a fraction. Magenta marks the selection."))
    }

    private var sources: some View {
        let source = L10n.text("Quelle", en: "Source")
        let mode = L10n.text("Auswahl", en: "Selection")
        let s = mask.selection
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Picker(source, selection: edit.binding(\.selection.source, source)) {
                    ForEach(DevelopSettings.SelectionSource.allCases, id: \.self) { item in
                        Text(item.title).tag(item)
                    }
                }
                Button {
                    model.develop.preview(mask.id, as: .sample)
                } label: { Image(systemName: "eyedropper") }
                .help(L10n.text("Farbton oder Helligkeit im Foto aufnehmen", en: "Sample hue or brightness in the photo"))
                .accessibilityLabel(L10n.text("Bildstelle aufnehmen", en: "Sample image point"))
            }
            if s.source == .hue {
                LinearGradient(colors: [.red, .yellow, .green, .cyan, .blue, .pink, .red],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(height: 5).clipShape(Capsule())
                edit.slider(L10n.text("Farbton", en: "Hue"), \.selection.hue, 0...360)
                edit.slider(L10n.text("Toleranz", en: "Tolerance"), \.selection.tolerance, 5...180)
            }
            Picker(mode, selection: edit.binding(\.selection.shape, mode)) {
                Text(L10n.text("Stufen", en: "Levels")).tag(DevelopSettings.SelectionShape.series)
                Text(L10n.text("Zone", en: "Zone")).tag(DevelopSettings.SelectionShape.zone)
                Text(L10n.text("Bereich", en: "Range")).tag(DevelopSettings.SelectionShape.range)
            }.labelsHidden().pickerStyle(.segmented)
            switch s.shape {
            case .series: series
            case .zone: zones
            case .range:
                edit.slider(L10n.text("Von", en: "From"), \.selection.low, 0...100)
                edit.slider(L10n.text("Bis", en: "To"), \.selection.high, 0...100)
                edit.slider(L10n.text("Übergang", en: "Falloff"), \.selection.softness, 0...100)
            }
        }
    }

    private var series: some View {
        let range = L10n.text("Tonbereich", en: "Tonal Range")
        let level = L10n.text("Stufe", en: "Level")
        return VStack(alignment: .leading, spacing: 5) {
            Picker(range, selection: edit.binding(\.tones, range)) {
                Text(L10n.text("Lichter", en: "Lights")).tag(Mask.Tones.lights)
                Text(L10n.text("Mitteltöne", en: "Midtones")).tag(Mask.Tones.midtones)
                Text(L10n.text("Tiefen", en: "Darks")).tag(Mask.Tones.darks)
            }.labelsHidden()
            Picker(level, selection: edit.binding(\.level, level)) {
                ForEach(Mask.luminosityLevels, id: \.self) { n in
                    Text(n.formatted(.number.locale(L10n.locale))).tag(n)
                }
            }
            Text(mask.tones == .midtones
                ? L10n.text("Höhere Stufen erfassen mehr Mitteltöne.", en: "Higher levels include more midtones.")
                : L10n.text("Höhere Stufen grenzen die Auswahl ein.", en: "Higher levels narrow the selection."))
                .foregroundStyle(.secondary).font(.caption).fixedSize(horizontal: false, vertical: true)
        }.pickerStyle(.segmented)
    }

    private var zones: some View {
        let center = L10n.text("Mitte", en: "Center")
        return VStack(spacing: 6) {
            HStack(spacing: 1) {
                ForEach(0...10, id: \.self) { n in
                    let percent = Double(n * 10)
                    let label = n.formatted(.number.locale(L10n.locale))
                    Button {
                        edit.set(\.selection.center, percent, name: center)
                    } label: {
                        Text(label).font(.caption2.monospacedDigit())
                            .foregroundStyle(n < 5 ? .white : .black)
                            .frame(maxWidth: .infinity, minHeight: 23)
                            .background(Color(white: percent / 100))
                            .overlay(Rectangle().strokeBorder(mask.selection.center == percent ? Color.accentColor : .clear, lineWidth: 2))
                    }.buttonStyle(.plain)
                }
            }
            edit.slider(center, \.selection.center, 0...100)
            edit.slider(L10n.text("Breite", en: "Width"), \.selection.width, 1...100)
        }
    }

    private var calculator: some View {
        let other = L10n.text("Mit Maske", en: "With Mask")
        let operation = L10n.text("Rechnung", en: "Combine")
        let masks = model.develop.settings.masks.prefix { $0.id != mask.id }
        return VStack(spacing: 6) {
            Picker(other, selection: edit.binding(\.selection.other, other)) {
                Text(L10n.text("Keine", en: "None")).tag(nil as UUID?)
                ForEach(Array(masks.enumerated()), id: \.element.id) { index, item in
                    Text("\(index + 1) · \(MaskControls.title(for: item.kind))").tag(Optional(item.id))
                }
            }
            if mask.selection.other != nil {
                Picker(operation, selection: edit.binding(\.selection.combine, operation)) {
                    Text(L10n.text("Schnittmenge", en: "Intersect")).tag(DevelopSettings.Combine.intersect)
                    Text(L10n.text("Addieren", en: "Add")).tag(DevelopSettings.Combine.add)
                    Text(L10n.text("Abziehen", en: "Subtract")).tag(DevelopSettings.Combine.subtract)
                    Text(L10n.text("Differenz", en: "Difference")).tag(DevelopSettings.Combine.difference)
                }
            }
        }
    }

    private var gradients: some View {
        let name = L10n.text("Verlauf", en: "Gradient")
        let d = model.develop
        return VStack(alignment: .leading, spacing: 6) {
            Picker(name, selection: edit.binding(\.selection.gradient, name)) {
                Text(L10n.text("Linear", en: "Linear")).tag(DevelopSettings.GradientShape.linear)
                Text(L10n.text("Weich", en: "Smooth")).tag(DevelopSettings.GradientShape.smooth)
                Text(L10n.text("Gespiegelt", en: "Reflected")).tag(DevelopSettings.GradientShape.reflected)
                Text(L10n.text("Band", en: "Band")).tag(DevelopSettings.GradientShape.band)
                Text(L10n.text("Gestuft", en: "Stepped")).tag(DevelopSettings.GradientShape.stepped)
            }
            edit.slider(L10n.text("Mittelpunkt", en: "Midpoint"), \.selection.midpoint, 5...95)
            Toggle(L10n.text("Im Foto ziehen", en: "Draw on Photo"), isOn: Binding(
                get: { d.drawingGradientID == mask.id },
                set: {
                    if d.maskDisplay == .sample { d.preview(mask.id, as: .overlay) }
                    d.drawingGradientID = $0 ? mask.id : nil
                }
            )).toggleStyle(.button)
        }
    }
}

extension DevelopSettings.SelectionSource {
    fileprivate var title: String {
        switch self {
        case .luminance: L10n.text("Luminanz", en: "Luminosity")
        case .colorLuminance: L10n.text("Vor S/W", en: "Before B&W")
        case .red: L10n.text("Rot", en: "Red")
        case .green: L10n.text("Grün", en: "Green")
        case .blue: L10n.text("Blau", en: "Blue")
        case .cyan: L10n.text("Cyan", en: "Cyan")
        case .magenta: L10n.text("Magenta", en: "Magenta")
        case .yellow: L10n.text("Gelb", en: "Yellow")
        case .saturation: L10n.text("Sättigung", en: "Saturation")
        case .vibrance: L10n.text("Dynamik", en: "Vibrance")
        case .hue: L10n.text("Farbton", en: "Hue")
        case .edges: L10n.text("Kanten", en: "Edges")
        case .texture: L10n.text("Struktur", en: "Texture")
        }
    }
}
struct MaskEffectControls: View {
    @Environment(AppModel.self) private var model
    let mask: DevelopSettings.LocalAdjustment

    var body: some View {
        let edit = MaskEdit(model: model.develop, mask: mask, keepPreview: false)
        let blend = L10n.text("Mischmodus", en: "Blend Mode")
        let restore = L10n.text("Quellfarbe verwenden", en: "Use Source Color")
        return VStack(alignment: .leading, spacing: 6) {
            BlendControls(mask: mask, label: blend)
            edit.slider(L10n.text("Deckkraft", en: "Opacity"), \.effect.opacity, 0...100)
            fillControl(edit)
            Toggle(restore, isOn: edit.binding(\.effect.restoreColor, restore))
                .disabled(mask.effect.fill != nil)
                .help(L10n.text("Nimmt die Farbe vor der Schwarzweißumwandlung und den lokalen Anpassungen.",
                                 en: "Starts from the color before conversion and local adjustments."))
            DisclosureGroup(L10n.text("Lokales Schwarzweiß", en: "Local Black & White")) {
                MixerControls(maskID: mask.id, mix: mask.effect.mix).padding(.top, 5)
            }
        }.controlSize(.small)
    }

    private func fillControl(_ edit: MaskEdit) -> some View {
        let title = L10n.text("Farbfläche", en: "Color Fill")
        let current = mask.effect.fill
        let color = current ?? .init(red: 0, green: 0, blue: 0)
        return HStack {
            Toggle(title, isOn: Binding(
                get: { current != nil },
                set: { edit.set(\.effect.fill, $0 ? color : nil, name: title) }))
            if current != nil {
                Spacer()
                ColorPicker(title, selection: Binding(
                    get: { Color(.sRGB, red: color.red, green: color.green, blue: color.blue) },
                    set: { value in
                        guard let rgb = NSColor(value).usingColorSpace(.sRGB) else { return }
                        edit.set(\.effect.fill, .init(red: rgb.redComponent, green: rgb.greenComponent,
                                                    blue: rgb.blueComponent), name: title)
                    }
                ), supportsOpacity: false).labelsHidden()
            }
        }
    }
}

private struct BlendControls: View {
    @Environment(AppModel.self) private var model
    @AppStorage("develop.blend.strength") private var stored = Data()
    let mask: Mask
    let label: String
    private typealias Blend = DevelopSettings.Blend

    private var values: [String: Double] {
        (try? JSONDecoder().decode([String: Double].self, from: stored)) ?? [:]
    }

    private func use(_ mode: Blend) {
        model.develop.apply(label) {
            $0.updateMask(mask.id) { mask in
                mask.effect.blend = mode
                if let opacity = values[mode.rawValue] { mask.effect.opacity = opacity }
            }
        }
    }

    var body: some View {
        let opacity = mask.effect.opacity
        let blend = mask.effect.blend
        let d = model.develop
        let strengths = values
        VStack(alignment: .leading, spacing: 5) {
            Picker(label, selection: Binding(get: { blend }, set: use)) {
                ForEach(Blend.allCases, id: \.self) { mode in Text(mode.title).tag(mode) }
            }
            DisclosureGroup(L10n.text("Mischmodi vergleichen", en: "Compare Blends")) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.text("Zeigen für Vorschau, klicken zur Übernahme.",
                                   en: "Hover to preview, click to apply."))
                        .font(.caption).foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 4) {
                        ForEach(Blend.allCases, id: \.self) { mode in
                            Button { use(mode) } label: {
                                Text(mode.title).font(.caption).lineLimit(1).minimumScaleFactor(0.75)
                                    .frame(maxWidth: .infinity, minHeight: 21)
                                    .background(mode == blend ? Color.accentColor.opacity(0.35) : Color.secondary.opacity(0.12),
                                                in: RoundedRectangle(cornerRadius: 4))
                            }.buttonStyle(.plain)
                            .onHover { inside in
                                if inside { d.audition = (mask.id, mode, strengths[mode.rawValue] ?? opacity) }
                                else if d.audition?.id == mask.id && d.audition?.blend == mode { d.audition = nil }
                            }
                        }
                    }
                    Menu(L10n.text("Deckkraft für diesen Modus", en: "Opacity for This Mode")) {
                        Button(L10n.text("Aktuellen Wert merken", en: "Remember Current Value")) {
                            var updated = strengths
                            updated[blend.rawValue] = opacity
                            stored = (try? JSONEncoder().encode(updated)) ?? stored
                        }
                        Button(L10n.text("Gespeicherten Wert löschen", en: "Forget Saved Value")) {
                            var updated = strengths
                            updated[blend.rawValue] = nil
                            stored = (try? JSONEncoder().encode(updated)) ?? stored
                        }.disabled(strengths[blend.rawValue] == nil)
                    }
                }
                .onDisappear { if d.audition?.id == mask.id { d.audition = nil } }
            }
        }
    }
}

extension DevelopSettings.Blend {
    fileprivate var title: String {
        switch self {
        case .normal: L10n.text("Normal", en: "Normal")
        case .multiply: L10n.text("Multiplizieren", en: "Multiply")
        case .screen: L10n.text("Negativ multiplizieren", en: "Screen")
        case .overlay: L10n.text("Ineinanderkopieren", en: "Overlay")
        case .softLight: L10n.text("Weiches Licht", en: "Soft Light")
        case .hardLight: L10n.text("Hartes Licht", en: "Hard Light")
        case .darken: L10n.text("Abdunkeln", en: "Darken")
        case .lighten: L10n.text("Aufhellen", en: "Lighten")
        case .colorBurn: L10n.text("Farbig nachbelichten", en: "Color Burn")
        case .colorDodge: L10n.text("Farbig abwedeln", en: "Color Dodge")
        case .difference: L10n.text("Differenz", en: "Difference")
        case .exclusion: L10n.text("Ausschluss", en: "Exclusion")
        case .luminosity: L10n.text("Luminanz", en: "Luminosity")
        case .color: L10n.text("Farbe", en: "Color")
        case .hue: L10n.text("Farbton", en: "Hue")
        case .saturation: L10n.text("Sättigung", en: "Saturation")
        }
    }
}

struct BrushDynamics: View {
    @Environment(AppModel.self) private var model
    @AppStorage("develop.brush.slots") private var slots = Data()
    typealias Tip = DevelopSettings.BrushTip

    private struct Preset: Codable {
        let tip: Tip
        let size: Double
    }

    var body: some View {
        let d = model.develop
        let saved = (try? JSONDecoder().decode([String: Preset].self, from: slots)) ?? [:]
        VStack(alignment: .leading, spacing: 6) {
            slider(L10n.text("Deckkraft", en: "Opacity"), \.opacity)
            slider(L10n.text("Fluss", en: "Flow"), \.flow)
            slider(L10n.text("Härte", en: "Hardness"), \.hardness)
            HStack {
                Text(L10n.text("Pinsel", en: "Brush")).foregroundStyle(.secondary)
                ForEach(1...3, id: \.self) { n in
                    let key = String(n)
                    let label = n.formatted(.number.locale(L10n.locale))
                    Menu {
                        Button(L10n.text("Speichern", en: "Save")) {
                            var updated = saved
                            updated[key] = Preset(tip: d.brushTip, size: d.brushSize)
                            slots = (try? JSONEncoder().encode(updated)) ?? slots
                        }
                        Button(L10n.text("Löschen", en: "Delete")) {
                            var updated = saved
                            updated[key] = nil
                            slots = (try? JSONEncoder().encode(updated)) ?? slots
                        }.disabled(saved[key] == nil)
                    } label: { Text(label) } primaryAction: {
                        if let preset = saved[key] {
                            d.brushTip = preset.tip
                            d.brushSize = preset.size
                        } else {
                            var updated = saved
                            updated[key] = Preset(tip: d.brushTip, size: d.brushSize)
                            slots = (try? JSONEncoder().encode(updated)) ?? slots
                        }
                    }
                    .help(saved[key] == nil ? L10n.text("Pinsel speichern", en: "Save Brush")
                                             : L10n.text("Pinsel laden", en: "Load Brush"))
                }
            }.controlSize(.small)
        }
    }

    private func slider(_ label: String, _ key: WritableKeyPath<Tip, Double>) -> some View {
        let d = model.develop
        return DevelopSlider(title: label, value: d.brushTip[keyPath: key], range: 0...100,
                             neutral: Tip()[keyPath: key], showsSign: false) { d.brushTip[keyPath: key] = $0 }
    }
}
