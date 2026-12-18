import Foundation

extension DevelopSettings {
    public enum MixMode: String, Codable, Sendable, CaseIterable {
        case off, monochrome, luminosity
    }

    /// The complementary filters pass the other two primaries equally.
    public enum ChannelFilter: String, Codable, Sendable, CaseIterable {
        case neutral, red, green, blue, cyan, magenta, yellow, orange, infrared

        public var weights: (Double, Double, Double) {
            switch self {
            case .neutral: (21.26, 71.52, 7.22)
            case .red: (100, 0, 0)
            case .green: (0, 100, 0)
            case .blue: (0, 0, 100)
            case .cyan: (0, 50, 50)
            case .magenta: (50, 0, 50)
            case .yellow: (50, 50, 0)
            case .orange: (65, 40, -5)
            case .infrared: (15, 120, -35)
            }
        }
    }

    public struct Monochrome: Codable, Equatable, Sendable {
        public var mode = MixMode.off
        public var red = 21.26
        public var green = 71.52
        public var blue = 7.22
        public var intensity = 100.0
        public var brightness = 0.0
        public var colors = HSL()
        public var shadowHue = 220.0
        public var shadowTint = 0.0
        public var highlightHue = 38.0
        public var highlightTint = 0.0

        public init() {}

        public mutating func use(_ filter: ChannelFilter) {
            (red, green, blue) = filter.weights
        }

        /// Distribute the remainder between the other two sliders. Constrain
        /// both together so neutral greys stay neutral at the limits too.
        public mutating func balance(_ channel: CurveChannel, to value: Double) {
            let v = min(200, max(-100, value))
            let rest = 100 - v
            func pair(_ a: Double, _ b: Double) -> (Double, Double) {
                let first = min(200, rest + 100, max(-100, rest - 200, (rest + a - b) / 2))
                return (first, rest - first)
            }
            switch channel {
            case .red: red = v; (green, blue) = pair(green, blue)
            case .green: green = v; (red, blue) = pair(red, blue)
            case .blue: blue = v; (red, green) = pair(red, green)
            case .luma: break
            }
        }

        public mutating func randomize() {
            // Store actual weights so a preset, undo or export is deterministic.
            red = Double(Int.random(in: -30...110))
            green = Double(Int.random(in: 0...100))
            blue = max(-70, 100 - red - green)
            green = 100 - red - blue
        }

        enum CodingKeys: String, CodingKey {
            case mode, red, green, blue, intensity, brightness, colors, shadowHue, shadowTint, highlightHue, highlightTint
        }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            mode = c.value(.mode, default: mode)
            red = c.value(.red, default: red)
            green = c.value(.green, default: green)
            blue = c.value(.blue, default: blue)
            intensity = c.value(.intensity, default: intensity)
            brightness = c.value(.brightness, default: brightness)
            colors = c.value(.colors, default: colors)
            shadowHue = c.value(.shadowHue, default: shadowHue)
            shadowTint = c.value(.shadowTint, default: shadowTint)
            highlightHue = c.value(.highlightHue, default: highlightHue)
            highlightTint = c.value(.highlightTint, default: highlightTint)
        }

        public func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.put(mode, .mode, unless: MixMode.off)
            try c.put(red, .red, unless: 21.26)
            try c.put(green, .green, unless: 71.52)
            try c.put(blue, .blue, unless: 7.22)
            try c.put(intensity, .intensity, unless: 100.0)
            try c.put(brightness, .brightness, unless: 0.0)
            try c.put(colors, .colors, unless: HSL())
            try c.put(shadowHue, .shadowHue, unless: 220.0)
            try c.put(shadowTint, .shadowTint, unless: 0.0)
            try c.put(highlightHue, .highlightHue, unless: 38.0)
            try c.put(highlightTint, .highlightTint, unless: 0.0)
        }
    }

    public enum SelectionSource: String, Codable, Sendable, CaseIterable {
        case luminance, colorLuminance, red, green, blue, cyan, magenta, yellow
        case saturation, vibrance, hue, edges, texture
    }

    public enum SelectionShape: String, Codable, Sendable, CaseIterable {
        case series, zone, range
    }

    public enum Combine: String, Codable, Sendable, CaseIterable {
        case intersect, add, subtract, difference
    }

    public enum GradientShape: String, Codable, Sendable, CaseIterable {
        case linear, smooth, reflected, band, stepped
    }

    public struct Selection: Codable, Equatable, Sendable {
        public var source = SelectionSource.luminance
        public var shape = SelectionShape.series
        public var low = 25.0
        public var high = 75.0
        public var softness = 15.0
        public var center = 50.0
        public var width = 20.0
        public var hue = 210.0
        public var tolerance = 40.0
        public var constrain = false
        public var gradient = GradientShape.linear
        public var midpoint = 50.0
        public var combine = Combine.intersect
        public var other: UUID?
        public var blur = 0.0
        public var gain = 1.0

        public init() {}

        enum CodingKeys: String, CodingKey {
            case source, shape, low, high, softness, center, width, hue, tolerance, constrain, gradient, midpoint, combine, other, blur, gain
        }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            source = c.value(.source, default: source)
            shape = c.value(.shape, default: shape)
            low = c.value(.low, default: low)
            high = c.value(.high, default: high)
            softness = c.value(.softness, default: softness)
            center = c.value(.center, default: center)
            width = c.value(.width, default: width)
            hue = c.value(.hue, default: hue)
            tolerance = c.value(.tolerance, default: tolerance)
            constrain = c.value(.constrain, default: constrain)
            gradient = c.value(.gradient, default: gradient)
            midpoint = c.value(.midpoint, default: midpoint)
            combine = c.value(.combine, default: combine)
            other = try? c.decodeIfPresent(UUID.self, forKey: .other)
            blur = c.value(.blur, default: blur)
            gain = c.value(.gain, default: gain)
        }

        public func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.put(source, .source, unless: SelectionSource.luminance)
            try c.put(shape, .shape, unless: SelectionShape.series)
            try c.put(low, .low, unless: 25.0)
            try c.put(high, .high, unless: 75.0)
            try c.put(softness, .softness, unless: 15.0)
            try c.put(center, .center, unless: 50.0)
            try c.put(width, .width, unless: 20.0)
            try c.put(hue, .hue, unless: 210.0)
            try c.put(tolerance, .tolerance, unless: 40.0)
            try c.put(constrain, .constrain, unless: false)
            try c.put(gradient, .gradient, unless: GradientShape.linear)
            try c.put(midpoint, .midpoint, unless: 50.0)
            try c.put(combine, .combine, unless: Combine.intersect)
            try c.encodeIfPresent(other, forKey: .other)
            try c.put(blur, .blur, unless: 0.0)
            try c.put(gain, .gain, unless: 1.0)
        }
    }

    public enum Blend: String, Codable, Sendable, CaseIterable {
        case normal, multiply, screen, overlay, softLight, hardLight, darken, lighten
        case colorBurn, colorDodge, difference, exclusion, luminosity, color, hue, saturation
    }

    /// Display sRGB components, independent of the screen and appearance.
    public struct FillColor: Codable, Equatable, Sendable {
        public var red: Double
        public var green: Double
        public var blue: Double

        public init(red: Double, green: Double, blue: Double) {
            self.red = red
            self.green = green
            self.blue = blue
        }
    }

    public struct LocalEffect: Codable, Equatable, Sendable {
        public var fill: FillColor?
        public var blend = Blend.normal
        public var opacity = 100.0
        public var enabled = true
        public var restoreColor = false
        public var mix = Monochrome()
        public var curve = Curves()

        public init() {}

        enum CodingKeys: String, CodingKey {
            case blend, opacity, enabled, restoreColor, mix, fill, curve
        }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            blend = c.value(.blend, default: blend)
            opacity = c.value(.opacity, default: opacity)
            enabled = c.value(.enabled, default: enabled)
            restoreColor = c.value(.restoreColor, default: restoreColor)
            mix = c.value(.mix, default: mix)
            curve = c.value(.curve, default: curve)
            fill = try? c.decodeIfPresent(FillColor.self, forKey: .fill)
        }

        public func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.put(blend, .blend, unless: Blend.normal)
            try c.put(opacity, .opacity, unless: 100.0)
            try c.put(enabled, .enabled, unless: true)
            try c.put(restoreColor, .restoreColor, unless: false)
            try c.put(mix, .mix, unless: Monochrome())
            try c.put(curve, .curve, unless: Curves())
            try c.encodeIfPresent(fill, forKey: .fill)
        }
    }

    public struct BrushTip: Codable, Equatable, Sendable {
        public var opacity = 100.0
        public var hardness = 100.0
        public var flow = 100.0

        public init() {}

        enum CodingKeys: String, CodingKey {
            case opacity, hardness, flow
        }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            opacity = c.value(.opacity, default: opacity)
            hardness = c.value(.hardness, default: hardness)
            flow = c.value(.flow, default: flow)
        }

        public func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.put(opacity, .opacity, unless: 100.0)
            try c.put(hardness, .hardness, unless: 100.0)
            try c.put(flow, .flow, unless: 100.0)
        }
    }
}
