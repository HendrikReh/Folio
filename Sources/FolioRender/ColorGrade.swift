import FolioCore
import Foundation

/// The part of the develop settings that changes a pixel by its colour alone, whatever
/// lies around it: whites, blacks, contrast, the curves, HSL, vibrance and saturation.
/// All of it goes into one colour lookup table, so a picture costs the same however
/// many of these controls are set.
struct ColorGrade: Equatable, Sendable {
    var contrast = 0.0
    /// Only the part above zero: darkening highlights is done by a local operator.
    var highlights = 0.0
    var whites = 0.0
    var blacks = 0.0
    var vibrance = 0.0
    var saturation = 0.0
    var curve = DevelopSettings.Curves()
    var hsl = DevelopSettings.HSL()

    init() {}

    init(_ settings: DevelopSettings) {
        contrast = settings.tone.contrast / 100
        highlights = max(settings.tone.highlights, 0) / 100
        whites = settings.tone.whites / 100
        blacks = settings.tone.blacks / 100
        vibrance = settings.tone.vibrance / 100
        saturation = settings.tone.saturation / 100
        curve = settings.curve
        hsl = settings.hsl
    }

    /// The grade of a local adjustment: contrast and saturation only.
    init(contrast: Double, saturation: Double) {
        self.contrast = contrast / 100
        self.saturation = saturation / 100
    }

    var isNeutral: Bool { self == ColorGrade() }

    var changesColor: Bool { vibrance != 0 || saturation != 0 || !hsl.isNeutral }

    // MARK: Tone

    /// What the tone controls make of a channel value, both 0 … 1 in the encoded
    /// (gamma) space, without the curves.
    func tone(_ value: Double) -> Double {
        var v = value
        // Blacks and whites pull at the two ends and leave the middle alone.
        v += blacks * 0.15 * pow(1 - v, 4)
        v += whites * 0.15 * pow(v, 4)
        v += highlights * 0.12 * 6.75 * v * v * (1 - v)
        v = min(max(v, 0), 1)
        if contrast > 0 {
            let s = v * v * (3 - 2 * v)
            v += (s - v) * contrast * 0.7
        } else if contrast < 0 {
            v = 0.5 + (v - 0.5) * (1 + contrast * 0.6)
        }
        return min(max(v, 0), 1)
    }

    /// The tables a channel value runs through: tone and the curve for all channels,
    /// then the channel's own curve.
    func channelTables(size: Int = 1024) -> [[Double]] {
        let luma = Spline(points: curve.luma)
        var toned = (0..<size).map { index in tone(Double(index) / Double(size - 1)) }
        // Controls at opposite extremes can bend the tone back on itself near the
        // ends. A brighter tone must never come out darker than a darker one.
        for index in 1..<size { toned[index] = max(toned[index], toned[index - 1]) }
        let base = toned.map { luma.value(at: $0) }
        return [curve.red, curve.green, curve.blue].map { points in
            guard !points.isEmpty else { return base }
            let spline = Spline(points: points)
            return base.map { spline.value(at: $0) }
        }
    }

    // MARK: Colour

    /// The centres of the HSL colour ranges as hue angles in Oklch, in degrees.
    static let hueCentres: [Double] = [29, 58, 105, 142, 195, 264, 300, 335]

    /// The shift that applies to a hue: the two neighbouring ranges, blended.
    func shift(atHue hue: Double) -> DevelopSettings.HSLShift {
        let centres = ColorGrade.hueCentres
        let ranges = DevelopSettings.ColorRange.allCases
        var lower = centres.count - 1
        for index in centres.indices where hue >= centres[index] { lower = index }
        if hue < centres[0] { lower = centres.count - 1 }
        let upper = (lower + 1) % centres.count
        var span = centres[upper] - centres[lower]
        if span <= 0 { span += 360 }
        var offset = hue - centres[lower]
        if offset < 0 { offset += 360 }
        let t = smoothstep(0, 1, offset / span)
        let a = hsl[ranges[lower]]
        let b = hsl[ranges[upper]]
        return DevelopSettings.HSLShift(
            hue: a.hue + (b.hue - a.hue) * t,
            saturation: a.saturation + (b.saturation - a.saturation) * t,
            luminance: a.luminance + (b.luminance - a.luminance) * t)
    }

    /// What HSL, vibrance and saturation make of a colour in Oklab.
    func color(_ lab: (l: Double, a: Double, b: Double)) -> (l: Double, a: Double, b: Double) {
        var lightness = lab.l
        var chroma = (lab.a * lab.a + lab.b * lab.b).squareRoot()
        var hue = atan2(lab.b, lab.a) * 180 / .pi
        if hue < 0 { hue += 360 }

        if !hsl.isNeutral {
            // Greys have no hue to speak of: they stay as they are.
            let weight = smoothstep(0, 0.05, chroma)
            let shift = shift(atHue: hue)
            hue += shift.hue / 100 * 30 * weight
            chroma *= max(0, 1 + shift.saturation / 100 * weight)
            lightness *= 1 + shift.luminance / 100 * 0.35 * weight
        }
        if vibrance > 0 {
            // Pale colours gain most, strong ones hardly anything.
            chroma *= 1 + vibrance * (1 - smoothstep(0, 0.28, chroma))
        } else if vibrance < 0 {
            chroma *= 1 + vibrance * 0.7
        }
        chroma *= max(0, 1 + saturation)

        let radians = hue * .pi / 180
        return (lightness, chroma * cos(radians), chroma * sin(radians))
    }
}

func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
    let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
    return t * t * (3 - 2 * t)
}

/// A smooth curve through points that never overshoots: between two points it stays
/// between their values (monotone cubic interpolation after Fritsch and Carlson).
/// Left of the first and right of the last point it is flat.
struct Spline: Sendable {
    private let xs: [Double]
    private let ys: [Double]
    private let tangents: [Double]

    init(points: [DevelopSettings.CurvePoint]) {
        var sorted = points.sorted { $0.x < $1.x }
        // Two points at the same place have no slope between them.
        var seen = Set<Double>()
        sorted.removeAll { !seen.insert($0.x).inserted }
        if sorted.count < 2 { sorted = DevelopSettings.Curves.straight }
        xs = sorted.map(\.x)
        ys = sorted.map { min(max($0.y, 0), 1) }

        let count = xs.count
        var slopes = [Double](repeating: 0, count: count - 1)
        for i in 0..<(count - 1) { slopes[i] = (ys[i + 1] - ys[i]) / (xs[i + 1] - xs[i]) }
        var m = [Double](repeating: 0, count: count)
        m[0] = slopes[0]
        m[count - 1] = slopes[count - 2]
        if count > 2 {
            for i in 1..<(count - 1) {
                m[i] = slopes[i - 1] * slopes[i] <= 0 ? 0 : (slopes[i - 1] + slopes[i]) / 2
            }
        }
        for i in 0..<(count - 1) {
            if slopes[i] == 0 {
                m[i] = 0
                m[i + 1] = 0
                continue
            }
            let a = m[i] / slopes[i]
            let b = m[i + 1] / slopes[i]
            let length = a * a + b * b
            if length > 9 {
                let scale = 3 / length.squareRoot()
                m[i] = scale * a * slopes[i]
                m[i + 1] = scale * b * slopes[i]
            }
        }
        tangents = m
    }

    func value(at x: Double) -> Double {
        guard x > xs[0] else { return ys[0] }
        guard x < xs[xs.count - 1] else { return ys[ys.count - 1] }
        var i = 0
        while i < xs.count - 2, x > xs[i + 1] { i += 1 }
        let width = xs[i + 1] - xs[i]
        let t = (x - xs[i]) / width
        let t2 = t * t
        let t3 = t2 * t
        let value =
            (2 * t3 - 3 * t2 + 1) * ys[i] + (t3 - 2 * t2 + t) * width * tangents[i]
            + (-2 * t3 + 3 * t2) * ys[i + 1] + (t3 - t2) * width * tangents[i + 1]
        return min(max(value, 0), 1)
    }
}

/// Conversions between encoded Display P3 and Oklab, the perceptual space the colour
/// controls work in.
enum ColorSpaceMath {
    /// The transfer function Display P3 shares with sRGB.
    static func decode(_ v: Double) -> Double {
        v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }

    static func encode(_ v: Double) -> Double {
        let c = min(max(v, 0), 1)
        return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055
    }

    /// Linear Display P3 to Oklab.
    static func oklab(r: Double, g: Double, b: Double) -> (l: Double, a: Double, b: Double) {
        // Linear Display P3 to linear sRGB, which Oklab is defined on.
        let sr = 1.2249401763 * r - 0.2249401763 * g
        let sg = -0.0420569547 * r + 1.0420569547 * g
        let sb = -0.0196375546 * r - 0.0786360456 * g + 1.0982736002 * b
        let l = cbrt(0.4122214708 * sr + 0.5363325363 * sg + 0.0514459929 * sb)
        let m = cbrt(0.2119034982 * sr + 0.6806995451 * sg + 0.1073969566 * sb)
        let s = cbrt(0.0883024619 * sr + 0.2817188376 * sg + 0.6299787005 * sb)
        return (
            0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        )
    }

    /// Oklab to linear Display P3. Colours outside the gamut come back outside 0 … 1.
    static func linearP3(_ lab: (l: Double, a: Double, b: Double)) -> (r: Double, g: Double, b: Double) {
        let l0 = lab.l + 0.3963377774 * lab.a + 0.2158037573 * lab.b
        let m0 = lab.l - 0.1055613458 * lab.a - 0.0638541728 * lab.b
        let s0 = lab.l - 0.0894841775 * lab.a - 1.2914855480 * lab.b
        let l = l0 * l0 * l0
        let m = m0 * m0 * m0
        let s = s0 * s0 * s0
        let sr = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
        let sg = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
        let sb = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
        return (
            0.8224621 * sr + 0.1775380 * sg,
            0.0331941 * sr + 0.9668058 * sg,
            0.0170827 * sr + 0.0723974 * sg + 0.9105199 * sb
        )
    }
}

/// Builds the colour lookup table of a grade: for a grid of colours in encoded
/// Display P3 the colour each becomes.
enum ColorCube {
    /// What the grade makes of one colour, all values 0 … 1.
    static func apply(_ grade: ColorGrade, tables: [[Double]], r: Double, g: Double, b: Double)
        -> (r: Double, g: Double, b: Double)
    {
        var rgb = (lookup(tables[0], r), lookup(tables[1], g), lookup(tables[2], b))
        if grade.changesColor {
            let lab = ColorSpaceMath.oklab(
                r: ColorSpaceMath.decode(rgb.0), g: ColorSpaceMath.decode(rgb.1), b: ColorSpaceMath.decode(rgb.2))
            let linear = ColorSpaceMath.linearP3(grade.color(lab))
            rgb = (ColorSpaceMath.encode(linear.r), ColorSpaceMath.encode(linear.g), ColorSpaceMath.encode(linear.b))
        }
        return rgb
    }

    static func apply(_ grade: ColorGrade, r: Double, g: Double, b: Double) -> (r: Double, g: Double, b: Double) {
        apply(grade, tables: grade.channelTables(), r: r, g: g, b: b)
    }

    /// The table as Core Image wants it: 32-bit float RGBA, red changing fastest.
    static func data(for grade: ColorGrade, dimension: Int) -> Data {
        let tables = grade.channelTables()
        let count = dimension * dimension * dimension * 4
        var values = [Float](repeating: 1, count: count)
        let step = 1 / Double(dimension - 1)
        values.withUnsafeMutableBufferPointer { buffer in
            // Each slice of blue writes its own part of the table.
            nonisolated(unsafe) let pointer = buffer.baseAddress!
            DispatchQueue.concurrentPerform(iterations: dimension) { blue in
                var offset = blue * dimension * dimension * 4
                for green in 0..<dimension {
                    for red in 0..<dimension {
                        let color = apply(
                            grade, tables: tables,
                            r: Double(red) * step, g: Double(green) * step, b: Double(blue) * step)
                        pointer[offset] = Float(color.r)
                        pointer[offset + 1] = Float(color.g)
                        pointer[offset + 2] = Float(color.b)
                        offset += 4
                    }
                }
            }
        }
        return values.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    private static func lookup(_ table: [Double], _ value: Double) -> Double {
        let position = min(max(value, 0), 1) * Double(table.count - 1)
        let index = min(Int(position), table.count - 2)
        let fraction = position - Double(index)
        return table[index] + (table[index + 1] - table[index]) * fraction
    }
}

/// The shape of a point curve, for drawing it.
public enum CurveShape {
    /// The curve's value at `count` evenly spaced places from 0 to 1.
    public static func samples(of points: [DevelopSettings.CurvePoint], count: Int = 128) -> [Double] {
        let spline = Spline(points: points)
        return (0..<count).map { spline.value(at: Double($0) / Double(max(count - 1, 1))) }
    }
}
