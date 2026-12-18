import FolioCore
import SwiftUI

/// The same mixer can develop the whole photo or just one selection.
struct MixerControls: View {
    @Environment(AppModel.self) private var model
    @AppStorage("develop.mixer.recipes") private var saved = Data()
    @State private var naming = false
    @State private var name = ""
    let maskID: UUID?
    let mix: DevelopSettings.Monochrome

    private typealias Mix = DevelopSettings.Monochrome
    private typealias Filter = DevelopSettings.ChannelFilter

    private func edit(_ name: String? = nil, _ body: (inout Mix) -> Void) {
        model.develop.change { settings in
            if let maskID {
                guard let index = settings.masks.firstIndex(where: { $0.id == maskID }) else { return }
                body(&settings.masks[index].effect.mix)
            } else {
                body(&settings.monochrome)
            }
        }
        if let name { model.develop.commit(name) }
    }

    var body: some View {
        let title = L10n.text("Schwarzweiß", en: "Black & White")
        VStack(alignment: .leading, spacing: 7) {
            Picker(title, selection: Binding(get: { mix.mode }, set: { mode in edit(title) { $0.mode = mode } })) {
                Text(L10n.text("Aus", en: "Off")).tag(DevelopSettings.MixMode.off)
                Text(L10n.text("S/W", en: "B&W")).tag(DevelopSettings.MixMode.monochrome)
                Text(L10n.text("Farbe", en: "Color")).tag(DevelopSettings.MixMode.luminosity)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            if mix.mode != .off {
                if mix.mode == .luminosity {
                    Text(L10n.text("Ändert die Helligkeit und erhält die Farbe.",
                                   en: "Changes brightness while keeping the color."))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                filters
                HStack {
                    Button {
                        edit(L10n.text("Kanalvariante", en: "Mix Variation")) { $0.randomize() }
                    } label: {
                        Label(L10n.text("Variante", en: "Shuffle"), systemImage: "shuffle")
                    }
                    Spacer()
                    recipes
                    Button(L10n.text("Zurücksetzen", en: "Reset")) {
                        edit(title) { value in
                            let mode = value.mode
                            value = Mix()
                            value.mode = mode
                        }
                    }
                }
                slider(L10n.text("Stärke", en: "Strength"), \.intensity, 0...200, 100)
                slider(L10n.text("Helligkeit", en: "Brightness"), \.brightness, -3...3, 0, ev: true)
                DisclosureGroup(L10n.text("Kanalmixer", en: "Channel Mixer")) {
                    VStack(spacing: 6) {
                        channel(.red, .red, mix.red, 21.26)
                        channel(.green, .green, mix.green, 71.52)
                        channel(.blue, .blue, mix.blue, 7.22)
                        Text(L10n.text("Die Summe bleibt bei 100 %. Grau bleibt gleich hell.",
                                       en: "Weights total 100% to keep grays steady."))
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }.padding(.top, 4)
                }
                DisclosureGroup(L10n.text("Farben aufhellen oder abdunkeln", en: "Lighten or Darken Colors")) {
                    VStack(spacing: 5) {
                        ForEach(DevelopSettings.ColorRange.allCases, id: \.self) { range in
                            DevelopSlider(title: HSLControls.title(for: range), value: mix.colors[range].luminance,
                                          range: -100...100, tint: HSLControls.color(for: range)) { v in
                                edit { $0.colors[range].luminance = v }
                            }
                        }
                    }.padding(.top, 4)
                }
                if mix.mode == .monochrome {
                    DisclosureGroup(L10n.text("Teiltonung", en: "Split Toning")) { toning }
                }
            }
        }
        .controlSize(.small)
    }

    private var recipes: some View {
        let list = (try? JSONDecoder().decode([String: Mix].self, from: saved)) ?? [:]
        let names = list.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        let title = L10n.text("Mischung sichern", en: "Save Mix")
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return Menu {
            Button(title + "…") { name = ""; naming = true }
            if !names.isEmpty {
                Divider()
                ForEach(names, id: \.self) { item in
                    Button(item) {
                        if let recipe = list[item] { edit(item) { $0 = recipe } }
                    }
                }
                Divider()
                Menu(L10n.text("Löschen", en: "Delete")) {
                    ForEach(names, id: \.self) { item in
                        Button(item) {
                            var updated = list
                            updated[item] = nil
                            saved = (try? JSONEncoder().encode(updated)) ?? saved
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "bookmark")
        }
        .fixedSize()
        .help(L10n.text("Nur die Mischung sichern oder laden", en: "Save or load just the mix"))
        .accessibilityLabel(L10n.text("Mischungen", en: "Saved mixes"))
        .alert(title, isPresented: $naming) {
            TextField(L10n.text("Name", en: "Name"), text: $name)
            Button(L10n.text("Abbrechen", en: "Cancel"), role: .cancel) {}
            Button(list[key] == nil ? L10n.text("Sichern", en: "Save") : L10n.text("Ersetzen", en: "Replace")) {
                var updated = list
                updated[key] = mix
                saved = (try? JSONEncoder().encode(updated)) ?? saved
            }.disabled(key.isEmpty)
        }
    }

    private var filters: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 4) {
            ForEach(Filter.allCases, id: \.self) { filter in
                let weights = filter.weights
                let active = weights == (mix.red, mix.green, mix.blue)
                Button {
                    edit(title(for: filter)) { $0.use(filter) }
                } label: {
                    HStack(spacing: 4) {
                        Circle().fill(swatch(for: filter)).frame(width: 8, height: 8)
                        Text(title(for: filter)).font(.caption).lineLimit(1).minimumScaleFactor(0.82)
                    }
                    .frame(maxWidth: .infinity, minHeight: 23)
                    .background(active ? Color.accentColor.opacity(0.3) : .secondary.opacity(0.12),
                                in: RoundedRectangle(cornerRadius: 5))
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(active ? Color.accentColor : .clear))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }

    private func title(for channel: Filter) -> String {
        switch channel {
        case .neutral: L10n.text("Neutral", en: "Neutral")
        case .red: L10n.text("Rot", en: "Red")
        case .green: L10n.text("Grün", en: "Green")
        case .blue: L10n.text("Blau", en: "Blue")
        case .cyan: L10n.text("Cyan", en: "Cyan")
        case .magenta: L10n.text("Magenta", en: "Magenta")
        case .yellow: L10n.text("Gelb", en: "Yellow")
        case .orange: L10n.text("Orange", en: "Orange")
        case .infrared: L10n.text("IR-Look", en: "IR Look")
        }
    }

    private func swatch(for channel: Filter) -> Color {
        switch channel {
        case .neutral: .gray
        case .red: .red
        case .green: .green
        case .blue: .blue
        case .cyan: .cyan
        case .magenta: .pink
        case .yellow: .yellow
        case .orange: .orange
        case .infrared: .white
        }
    }

    private func channel(
        _ channel: DevelopSettings.CurveChannel, _ range: DevelopSettings.ColorRange, _ value: Double, _ neutral: Double
    ) -> some View {
        DevelopSlider(title: HSLControls.title(for: range), value: value, range: -100...200,
                      neutral: neutral, fractionDigits: 1, tint: HSLControls.color(for: range)) { v in
            edit { $0.balance(channel, to: v) }
        }
    }

    private func slider(_ label: String, _ key: WritableKeyPath<Mix, Double>, _ range: ClosedRange<Double>,
                        _ neutral: Double, ev: Bool = false) -> some View {
        DevelopSlider(title: label, value: mix[keyPath: key], range: range, step: ev ? 0.05 : 1,
                      neutral: neutral, fractionDigits: ev ? 2 : 0, showsSign: ev) { v in
            edit { $0[keyPath: key] = v }
        }
    }

    private var toning: some View {
        let sepia = L10n.text("Sepia", en: "Sepia")
        let cool = L10n.text("Kühl", en: "Cool")
        let split = L10n.text("Kalt / warm", en: "Cool / Warm")
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button(sepia) { tint(sepia, 33, 38) }
                Button(cool) { tint(cool, 225, 209) }
                Button(split) { tint(split, 218, 42) }
            }
            slider(L10n.text("Tiefen", en: "Shadows"), \.shadowTint, 0...100, 0)
            slider(L10n.text("Farbton", en: "Hue"), \.shadowHue, 0...360, 220)
            slider(L10n.text("Lichter", en: "Highlights"), \.highlightTint, 0...100, 0)
            slider(L10n.text("Farbton", en: "Hue"), \.highlightHue, 0...360, 38)
        }.padding(.top, 5)
    }

    private func tint(_ title: String, _ shadows: Double, _ lights: Double) {
        edit(title) {
            $0.shadowHue = shadows
            $0.highlightHue = lights
            $0.shadowTint = 48
            $0.highlightTint = 42
        }
    }
}
