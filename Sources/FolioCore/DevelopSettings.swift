import CoreGraphics
import Foundation

/// How a photo is developed: every control of the develop view as one value.
///
/// The catalog stores it as JSON (`edit.settingsJSON`). Every field is optional there:
/// a missing field means "standard", so a new control needs no migration and old
/// catalogs keep loading. Encoding leaves out whatever is standard. `processVersion`
/// says which algorithms apply, so that old edits look the same after an update.
///
/// A new field must be decoded with `value(_:default:)` like the others, or stored
/// edits stop loading.
public struct DevelopSettings: Codable, Sendable, Equatable {
    /// Stored numbers are permanent. A recipe without a version predates
    /// versioning and always uses v1, even after the default changes.
    public enum Process: Int, Sendable {
        case v1 = 1
    }

    public static let currentProcessVersion = Process.v1.rawValue
    public var process: Process? { originalJSON == nil ? Process(rawValue: processVersion) : nil }

    public enum CompatibilityError: LocalizedError, Equatable {
        case unsupportedVersion(Int)
        case unknownFields

        public var errorDescription: String? {
            switch self {
            case .unknownFields:
                L10n.text("Diese Bearbeitung enthält Einstellungen, die Folio nicht unterstützt.",
                          en: "This edit contains settings that Folio does not support.")
            case .unsupportedVersion(0):
                L10n.text("Die Prozessversion dieser Bearbeitung ist ungültig.",
                          en: "The process version of this edit is invalid.")
            case .unsupportedVersion(let version):
                L10n.text("Folio unterstützt die Prozessversion \(version) dieser Bearbeitung nicht.",
                          en: "Folio does not support process version \(version) of this edit.")
            }
        }
    }

    public var compatibilityError: CompatibilityError? {
        if Process(rawValue: processVersion) == nil { return .unsupportedVersion(processVersion) }
        return originalJSON == nil ? nil : .unknownFields
    }

    public func requireSupportedProcess() throws {
        if let compatibilityError { throw compatibilityError }
    }

    private var originalJSON: String?

    // Keep an omitted version distinct from an explicitly saved v1. Both
    // render identically, but Undo must restore the omission as well.
    private var storedProcessVersion: Int? = DevelopSettings.currentProcessVersion
    public var processVersion: Int {
        get { storedProcessVersion ?? Process.v1.rawValue }
        set { storedProcessVersion = newValue }
    }

    public var canRecordVersion: Bool {
        storedProcessVersion == nil && process == .v1 && !isNeutral
    }

    /// Nil keeps the white balance of the camera.
    public var whiteBalance: WhiteBalance?
    public var tone = Tone()
    public var curve = Curves()
    public var hsl = HSL()
    public var monochrome = Monochrome()
    public var detail = Detail()
    /// Nil shows the whole picture.
    public var crop: Crop?
    public var masks: [LocalAdjustment] = []

    public init() {}

    /// True if developing with these settings shows the picture as it came.
    public var isNeutral: Bool {
        guard process != nil else { return false }
        var standard = DevelopSettings()
        standard.storedProcessVersion = storedProcessVersion
        return self == standard
    }

    /// True if nothing but the geometry is set.
    public var hasColorChanges: Bool {
        var plain = self
        plain.crop = nil
        return !plain.isNeutral
    }

    /// These settings with the geometry of `other`. Pasting settings and applying a
    /// preset keep the crop of the photo they go to: a crop belongs to one picture.
    public func keepingGeometry(of other: DevelopSettings?) -> DevelopSettings {
        var result = self
        result.crop = other?.crop
        return result
    }

    /// Pasting or applying a preset never opts a photo into a different
    /// process. New photos start on the current version even with old presets.
    public func applying(to photo: DevelopSettings?) -> DevelopSettings {
        var result = keepingGeometry(of: photo)
        guard compatibilityError == nil else { return result }
        result.storedProcessVersion = (photo ?? Self()).storedProcessVersion
        return result
    }

    /// The crop, or one that shows the whole picture. Changing it means setting `crop`.
    public var cropOrFull: Crop { crop ?? Crop() }

    /// Changes the mask with this id. Does nothing if it is gone.
    public mutating func updateMask(_ id: UUID, _ change: (inout LocalAdjustment) -> Void) {
        guard let index = masks.firstIndex(where: { $0.id == id }) else { return }
        change(&masks[index])
    }

    public enum QuarterTurn: Int, Sendable, CaseIterable {
        case left = -1
        case right = 1
    }

    /// The crop is measured in the turned frame. Carry it around with the
    /// photo, leaving the straightening angle and source-relative masks alone.
    public mutating func rotate(_ direction: QuarterTurn) {
        var next = cropOrFull
        let r = next.rect
        next.rect = direction == .right
            ? CGRect(x: 1 - r.maxY, y: r.minX, width: r.height, height: r.width)
            : CGRect(x: r.minY, y: 1 - r.maxX, width: r.height, height: r.width)
        next.turns += direction.rawValue
        next = next.normalized
        crop = next.isIdentity ? nil : next
    }

    // MARK: Parts

    public struct WhiteBalance: Codable, Sendable, Equatable {
        /// Kelvin.
        public var temperature: Double
        public var tint: Double
        /// What the camera had set, noted when the user first changes the white
        /// balance of a RAW. A source that has the camera's white balance baked in
        /// (a smart preview) is then shifted by the difference.
        public var asShotTemperature: Double?
        public var asShotTint: Double?

        public init(temperature: Double, tint: Double, asShotTemperature: Double? = nil, asShotTint: Double? = nil) {
            self.temperature = temperature
            self.tint = tint
            self.asShotTemperature = asShotTemperature
            self.asShotTint = asShotTint
        }

        enum CodingKeys: String, CodingKey {
            case temperature = "temp"
            case tint
            case asShotTemperature = "as_shot_temp"
            case asShotTint = "as_shot_tint"
        }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.recipeContainer(keyedBy: CodingKeys.self)
            temperature = c.value(.temperature, default: WhiteBalance.daylight)
            tint = c.value(.tint, default: 0)
            asShotTemperature = try? c.decodeIfPresent(Double.self, forKey: .asShotTemperature)
            asShotTint = try? c.decodeIfPresent(Double.self, forKey: .asShotTint)
        }

        /// The white point a picture without a known white balance is taken to have.
        public static let daylight = 6500.0
        public static let temperatureRange = 2000.0...12000.0
        public static let tintRange = -150.0...150.0
    }

    /// Exposure in stops (−5 … +5), everything else −100 … +100.
    public struct Tone: Codable, Sendable, Equatable {
        public var exposure = 0.0
        public var contrast = 0.0
        public var highlights = 0.0
        public var shadows = 0.0
        public var whites = 0.0
        public var blacks = 0.0
        public var vibrance = 0.0
        public var saturation = 0.0

        public init() {}

        enum CodingKeys: String, CodingKey {
            case exposure, contrast, highlights, shadows, whites, blacks, vibrance, saturation
        }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.recipeContainer(keyedBy: CodingKeys.self)
            exposure = c.value(.exposure, default: exposure)
            contrast = c.value(.contrast, default: contrast)
            highlights = c.value(.highlights, default: highlights)
            shadows = c.value(.shadows, default: shadows)
            whites = c.value(.whites, default: whites)
            blacks = c.value(.blacks, default: blacks)
            vibrance = c.value(.vibrance, default: vibrance)
            saturation = c.value(.saturation, default: saturation)
        }

        public func encode(to encoder: any Encoder) throws {
            let standard = Self()
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.put(exposure, .exposure, unless: standard.exposure)
            try c.put(contrast, .contrast, unless: standard.contrast)
            try c.put(highlights, .highlights, unless: standard.highlights)
            try c.put(shadows, .shadows, unless: standard.shadows)
            try c.put(whites, .whites, unless: standard.whites)
            try c.put(blacks, .blacks, unless: standard.blacks)
            try c.put(vibrance, .vibrance, unless: standard.vibrance)
            try c.put(saturation, .saturation, unless: standard.saturation)
        }
    }

    /// A point of a tone curve, both values 0 … 1. In JSON it is the pair `[x, y]`.
    public struct CurvePoint: Codable, Sendable, Equatable {
        public var x: Double
        public var y: Double

        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }

        public init(from decoder: any Decoder) throws {
            var c = try decoder.unkeyedContainer()
            x = try c.decode(Double.self)
            y = try c.decode(Double.self)
            if !c.isAtEnd { decoder.recipeFields?.preserve() }
        }

        public func encode(to encoder: any Encoder) throws {
            var c = encoder.unkeyedContainer()
            try c.encode(x)
            try c.encode(y)
        }
    }

    public enum CurveChannel: String, Codable, Sendable, CaseIterable {
        case luma, red, green, blue
    }

    /// Point curves: one for all channels and one per channel. An empty list is the
    /// straight line.
    public struct Curves: Codable, Sendable, Equatable {
        public var luma: [CurvePoint] = []
        public var red: [CurvePoint] = []
        public var green: [CurvePoint] = []
        public var blue: [CurvePoint] = []

        public init() {}

        public static let straight = [CurvePoint(x: 0, y: 0), CurvePoint(x: 1, y: 1)]

        public subscript(channel: CurveChannel) -> [CurvePoint] {
            get {
                switch channel {
                case .luma: luma
                case .red: red
                case .green: green
                case .blue: blue
                }
            }
            set {
                // A curve that is the straight line again is no curve.
                let points = newValue == Curves.straight ? [] : newValue
                switch channel {
                case .luma: luma = points
                case .red: red = points
                case .green: green = points
                case .blue: blue = points
                }
            }
        }

        enum CodingKeys: String, CodingKey {
            case luma, red, green, blue
        }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.recipeContainer(keyedBy: CodingKeys.self)
            luma = c.value(.luma, default: luma)
            red = c.value(.red, default: red)
            green = c.value(.green, default: green)
            blue = c.value(.blue, default: blue)
        }

        public func encode(to encoder: any Encoder) throws {
            let standard = Self()
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.put(luma, .luma, unless: standard.luma)
            try c.put(red, .red, unless: standard.red)
            try c.put(green, .green, unless: standard.green)
            try c.put(blue, .blue, unless: standard.blue)
        }
    }

    /// The colour ranges of the HSL controls, in the order of the colour wheel.
    public enum ColorRange: String, Codable, Sendable, CaseIterable {
        case red, orange, yellow, green, aqua, blue, purple, magenta
    }

    /// What one colour range is shifted by, each −100 … +100.
    public struct HSLShift: Codable, Sendable, Equatable {
        public var hue = 0.0
        public var saturation = 0.0
        public var luminance = 0.0

        public init(hue: Double = 0, saturation: Double = 0, luminance: Double = 0) {
            self.hue = hue
            self.saturation = saturation
            self.luminance = luminance
        }

        enum CodingKeys: String, CodingKey {
            case hue
            case saturation = "sat"
            case luminance = "lum"
        }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.recipeContainer(keyedBy: CodingKeys.self)
            hue = c.value(.hue, default: hue)
            saturation = c.value(.saturation, default: saturation)
            luminance = c.value(.luminance, default: luminance)
        }

        public func encode(to encoder: any Encoder) throws {
            let standard = Self()
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.put(hue, .hue, unless: standard.hue)
            try c.put(saturation, .saturation, unless: standard.saturation)
            try c.put(luminance, .luminance, unless: standard.luminance)
        }
    }

    /// The HSL shifts per colour range. In JSON an object keyed by the range's name,
    /// holding only the ranges that are shifted.
    public struct HSL: Codable, Sendable, Equatable {
        private var shifts: [ColorRange: HSLShift] = [:]

        public init() {}

        public subscript(range: ColorRange) -> HSLShift {
            get { shifts[range] ?? HSLShift() }
            set { shifts[range] = newValue == HSLShift() ? nil : newValue }
        }

        public var isNeutral: Bool { shifts.isEmpty }

        public init(from decoder: any Decoder) throws {
            let stored = (try? decoder.singleValueContainer().decode([String: HSLShift].self)) ?? [:]
            for (name, shift) in stored {
                guard let range = ColorRange(rawValue: name) else {
                    decoder.recipeFields?.preserve()
                    continue
                }
                if shift != HSLShift() { shifts[range] = shift }
            }
        }

        public func encode(to encoder: any Encoder) throws {
            var c = encoder.singleValueContainer()
            try c.encode(Dictionary(uniqueKeysWithValues: shifts.map { ($0.key.rawValue, $0.value) }))
        }
    }

    /// Sharpening and noise reduction, amounts 0 … 100.
    public struct Detail: Codable, Sendable, Equatable {
        public var sharpenAmount = 0.0
        /// Pixels at full size, 0.5 … 3.
        public var sharpenRadius = 1.0
        public var noiseReduction = 0.0
        public var colorNoiseReduction = 0.0

        public init() {}

        enum CodingKeys: String, CodingKey {
            case sharpen, denoise
        }

        enum SharpenKeys: String, CodingKey {
            case amount, radius
        }

        enum DenoiseKeys: String, CodingKey {
            case strength, color
        }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.recipeContainer(keyedBy: CodingKeys.self)
            if let sharpen = try? c.superDecoder(forKey: .sharpen).recipeContainer(keyedBy: SharpenKeys.self) {
                sharpenAmount = sharpen.value(.amount, default: sharpenAmount)
                sharpenRadius = sharpen.value(.radius, default: sharpenRadius)
            }
            if let denoise = try? c.superDecoder(forKey: .denoise).recipeContainer(keyedBy: DenoiseKeys.self) {
                noiseReduction = denoise.value(.strength, default: noiseReduction)
                colorNoiseReduction = denoise.value(.color, default: colorNoiseReduction)
            }
        }

        public func encode(to encoder: any Encoder) throws {
            let standard = Self()
            var c = encoder.container(keyedBy: CodingKeys.self)
            if sharpenAmount != standard.sharpenAmount || sharpenRadius != standard.sharpenRadius {
                var sharpen = c.nestedContainer(keyedBy: SharpenKeys.self, forKey: .sharpen)
                try sharpen.put(sharpenAmount, .amount, unless: standard.sharpenAmount)
                try sharpen.put(sharpenRadius, .radius, unless: standard.sharpenRadius)
            }
            if noiseReduction != standard.noiseReduction || colorNoiseReduction != standard.colorNoiseReduction {
                var denoise = c.nestedContainer(keyedBy: DenoiseKeys.self, forKey: .denoise)
                try denoise.put(noiseReduction, .strength, unless: standard.noiseReduction)
                try denoise.put(colorNoiseReduction, .color, unless: standard.colorNoiseReduction)
            }
        }
    }

    /// Turning, straightening and cropping, applied in this order.
    ///
    /// The picture is first turned by quarter turns, then rotated by `angle` around its
    /// centre. Straightening leaves empty corners, so the largest upright rectangle of
    /// the picture's proportions that fits inside is taken: the frame. `x`, `y`, `w`
    /// and `h` are the crop inside that frame, 0 … 1, measured from the top left.
    public struct Crop: Codable, Sendable, Equatable {
        public var x = 0.0
        public var y = 0.0
        public var w = 1.0
        public var h = 1.0
        /// Degrees, −45 … +45, positive turns the picture clockwise.
        public var angle = 0.0
        /// Quarter turns clockwise, 0 … 3.
        public var turns = 0

        public init() {}

        public init(x: Double, y: Double, w: Double, h: Double, angle: Double = 0, turns: Int = 0) {
            self.x = x
            self.y = y
            self.w = w
            self.h = h
            self.angle = angle
            self.turns = turns
        }

        enum CodingKeys: String, CodingKey {
            case x, y, w, h, angle, turns
        }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.recipeContainer(keyedBy: CodingKeys.self)
            x = c.value(.x, default: x)
            y = c.value(.y, default: y)
            w = c.value(.w, default: w)
            h = c.value(.h, default: h)
            angle = c.value(.angle, default: angle)
            turns = c.value(.turns, default: turns)
            self = normalized
        }

        public func encode(to encoder: any Encoder) throws {
            let standard = Self()
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.put(x, .x, unless: standard.x)
            try c.put(y, .y, unless: standard.y)
            try c.put(w, .w, unless: standard.w)
            try c.put(h, .h, unless: standard.h)
            try c.put(angle, .angle, unless: standard.angle)
            try c.put(turns, .turns, unless: standard.turns)
        }

        /// The crop as a rectangle inside the frame.
        public var rect: CGRect {
            get { CGRect(x: x, y: y, width: w, height: h) }
            set {
                x = newValue.minX
                y = newValue.minY
                w = newValue.width
                h = newValue.height
            }
        }

        public var isIdentity: Bool { self == Crop() }

        /// The same crop with every value inside its bounds.
        public var normalized: Crop {
            var result = self
            result.turns = ((turns % 4) + 4) % 4
            result.angle = min(max(angle.isFinite ? angle : 0, -45), 45)
            result.w = min(max(w.isFinite ? w : 1, Crop.minimumSide), 1)
            result.h = min(max(h.isFinite ? h : 1, Crop.minimumSide), 1)
            result.x = min(max(x.isFinite ? x : 0, 0), 1 - result.w)
            result.y = min(max(y.isFinite ? y : 0, 0), 1 - result.h)
            return result
        }

        /// A crop keeps at least this share of the frame's side.
        public static let minimumSide = 0.02

        /// The size of the frame for a picture of `size` (upright, before turning):
        /// what remains after turning and straightening.
        public func frameSize(for size: CGSize) -> CGSize {
            let turned = turns % 2 == 0 ? size : CGSize(width: size.height, height: size.width)
            let radians = abs(angle) * .pi / 180
            guard radians > 0, turned.width > 0, turned.height > 0 else { return turned }
            let scale = min(
                turned.width / (turned.width * cos(radians) + turned.height * sin(radians)),
                turned.height / (turned.width * sin(radians) + turned.height * cos(radians)))
            return CGSize(width: turned.width * scale, height: turned.height * scale)
        }

        /// The size of the developed picture for an original of `size`.
        public func outputSize(for size: CGSize) -> CGSize {
            let frame = frameSize(for: size)
            return CGSize(width: frame.width * w, height: frame.height * h)
        }

        /// Where a point of the developed picture lies in the picture before turning,
        /// straightening and cropping, where local adjustments are placed. Both in
        /// shares of their picture from the top left; `size` is the original's,
        /// upright. With `wholeFrame` the point is one of the whole frame, as the crop
        /// tool shows it. The reverse of the pipeline's geometry.
        public func sourcePoint(of point: CGPoint, size: CGSize, wholeFrame: Bool = false) -> CGPoint {
            let crop = normalized
            guard size.width > 0, size.height > 0 else { return point }
            let inFrame =
                wholeFrame ? point : CGPoint(x: crop.x + point.x * crop.w, y: crop.y + point.y * crop.h)
            let frame = crop.frameSize(for: size)
            // From the middle, in pixels, y downwards: straightening turned the picture
            // clockwise by `angle`, so it is turned back.
            var x = (inFrame.x - 0.5) * frame.width
            var y = (inFrame.y - 0.5) * frame.height
            let radians = crop.angle * .pi / 180
            (x, y) = (x * cos(radians) + y * sin(radians), -x * sin(radians) + y * cos(radians))
            // Each turn was a quarter clockwise.
            for _ in 0..<crop.turns {
                (x, y) = (y, -x)
            }
            return CGPoint(x: 0.5 + x / size.width, y: 0.5 + y / size.height)
        }
    }

    /// One stroke of the brush: a line through `points` with round ends, `size` wide
    /// as a share of the picture's long edge. Points are in shares of the picture
    /// before cropping, from the top left, like the other masks' geometry.
    public struct BrushStroke: Codable, Sendable, Equatable {
        public var points: [CGPoint]
        public var size: Double
        /// Takes away what the strokes before it painted.
        public var erases: Bool
        public var tip = BrushTip()

        /// How wide the brush is until the user changes it.
        public static let standardSize = 0.05

        public init(points: [CGPoint] = [], size: Double = standardSize, erases: Bool = false) {
            self.points = points
            self.size = size
            self.erases = erases
        }

        enum CodingKeys: String, CodingKey {
            case points, size, erases, tip
        }

        /// The points as one flat list, x and y in turn, to four places: a stroke
        /// holds hundreds of them, and a ten-thousandth of the picture is finer than a
        /// pixel of a 40-megapixel RAW at the brush sizes there are.
        public func encode(to encoder: any Encoder) throws {
            let standard = Self()
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(points.flatMap { [Self.rounded($0.x), Self.rounded($0.y)] }, forKey: .points)
            try c.encode(Self.rounded(size), forKey: .size)
            try c.put(erases, .erases, unless: standard.erases)
            try c.put(tip, .tip, unless: standard.tip)
        }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.recipeContainer(keyedBy: CodingKeys.self)
            let flat: [Double] = c.value(.points, default: [])
            points = stride(from: 0, to: flat.count - 1, by: 2).map { CGPoint(x: flat[$0], y: flat[$0 + 1]) }
            size = c.value(.size, default: Self.standardSize)
            erases = c.value(.erases, default: false)
            tip = c.value(.tip, default: tip)
        }

        private static func rounded(_ value: Double) -> Double {
            (value * 10_000).rounded() / 10_000
        }
    }

    /// A change that applies to a part of the picture only. Each kind keeps its
    /// geometry in `x1` … `y2`, 0 … 1 inside the developed picture before cropping:
    /// a linear gradient runs from the point 1 (full effect) to the point 2 (none), a
    /// radial one has its centre at point 1 and its radii in `x2` and `y2`. A brush
    /// mask is what its `strokes` paint, in the same coordinates.
    public struct LocalAdjustment: Codable, Sendable, Equatable, Identifiable {
        public enum Kind: String, Codable, Sendable, CaseIterable {
            case linear, radial, subject, sky, brush, luminosity
        }

        public enum Tones: String, Codable, Sendable, CaseIterable {
            case lights, midtones, darks
        }

        public static let luminosityLevels = 1...5
        public var tones = Tones.lights
        /// Each step intersects the previous lights and darks with themselves.
        public var level = 1 {
            didSet { level = Self.bounded(level) }
        }

        private static func bounded(_ value: Int) -> Int {
            min(max(value, luminosityLevels.lowerBound), luminosityLevels.upperBound)
        }

        public var id = UUID()
        public var kind = Kind.linear
        public var invert = false
        public var x1 = 0.5
        public var y1 = 0.0
        public var x2 = 0.5
        public var y2 = 0.5
        /// How soft the edge of a radial, automatic or brush mask is, 0 … 100.
        public var feather = 50.0
        public var exposure = 0.0
        public var contrast = 0.0
        public var saturation = 0.0
        /// Warmer (+) or cooler (−), −100 … +100.
        public var warmth = 0.0
        /// What a brush mask covers: the strokes in the order they were painted, an
        /// erasing one taking away what the ones before it painted.
        public var strokes: [BrushStroke] = []
        public var selection = Selection()
        public var effect = LocalEffect()

        public init(kind: Kind) {
            self.kind = kind
            switch kind {
            case .linear:
                (x1, y1, x2, y2) = (0.5, 0.0, 0.5, 0.5)
            case .radial:
                (x1, y1, x2, y2) = (0.5, 0.5, 0.3, 0.3)
            case .subject, .sky, .brush, .luminosity:
                break
            }
        }

        /// True if the mask changes nothing.
        public var isNeutral: Bool {
            !effect.enabled || effect.opacity <= 0 ||
                (exposure == 0 && contrast == 0 && saturation == 0 && warmth == 0
                    && effect.fill == nil && effect.blend == .normal && !effect.restoreColor
                    && effect.mix.mode == .off && effect.curve == Curves())
                || (kind == .brush && !invert && selection.other == nil && !strokes.contains { !$0.erases })
        }

        enum CodingKeys: String, CodingKey {
            case selection, effect
            case id, kind, tones, level, invert, x1, y1, x2, y2, feather, exposure, contrast, saturation, warmth, strokes
        }

        public func encode(to encoder: any Encoder) throws {
            let standard = LocalAdjustment(kind: kind)
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(id, forKey: .id)
            try c.encode(kind, forKey: .kind)
            try c.put(tones, .tones, unless: standard.tones)
            try c.put(level, .level, unless: standard.level)
            try c.encode(invert, forKey: .invert)
            try c.encode(x1, forKey: .x1)
            try c.encode(y1, forKey: .y1)
            try c.encode(x2, forKey: .x2)
            try c.encode(y2, forKey: .y2)
            try c.encode(feather, forKey: .feather)
            try c.encode(exposure, forKey: .exposure)
            try c.encode(contrast, forKey: .contrast)
            try c.encode(saturation, forKey: .saturation)
            try c.encode(warmth, forKey: .warmth)
            try c.put(strokes, .strokes, unless: standard.strokes)
            try c.put(selection, .selection, unless: standard.selection)
            try c.put(effect, .effect, unless: standard.effect)
        }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.recipeContainer(keyedBy: CodingKeys.self)
            id = c.value(.id, default: id)
            kind = c.value(.kind, default: kind)
            tones = c.value(.tones, default: tones)
            level = Self.bounded(c.value(.level, default: level))
            invert = c.value(.invert, default: invert)
            x1 = c.value(.x1, default: x1)
            y1 = c.value(.y1, default: y1)
            x2 = c.value(.x2, default: x2)
            y2 = c.value(.y2, default: y2)
            feather = c.value(.feather, default: feather)
            exposure = c.value(.exposure, default: exposure)
            contrast = c.value(.contrast, default: contrast)
            saturation = c.value(.saturation, default: saturation)
            warmth = c.value(.warmth, default: warmth)
            strokes = c.value(.strokes, default: strokes)
            selection = c.value(.selection, default: selection)
            effect = c.value(.effect, default: effect)
        }
    }

    // MARK: Coding

    enum CodingKeys: String, CodingKey {
        case processVersion = "process_version"
        case whiteBalance = "white_balance"
        case tone, curve, hsl, monochrome, detail, crop, masks
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.recipeContainer(keyedBy: CodingKeys.self)
        // An explicit unreadable version must never fall back to a known process.
        storedProcessVersion = c.contains(.processVersion) ? c.value(.processVersion, default: 0) : nil
        whiteBalance = try? c.decodeIfPresent(WhiteBalance.self, forKey: .whiteBalance)
        tone = c.value(.tone, default: tone)
        curve = c.value(.curve, default: curve)
        hsl = c.value(.hsl, default: hsl)
        monochrome = c.value(.monochrome, default: monochrome)
        detail = c.value(.detail, default: detail)
        crop = try? c.decodeIfPresent(Crop.self, forKey: .crop)
        if crop?.isIdentity == true { crop = nil }
        masks = c.value(.masks, default: masks)
        if storedProcessVersion == nil && isNeutral { storedProcessVersion = Self.currentProcessVersion }
    }

    public func encode(to encoder: any Encoder) throws {
        let standard = Self()
        // Only the original text can safely represent an opaque recipe.
        if originalJSON != nil, let compatibilityError { throw compatibilityError }
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(storedProcessVersion, forKey: .processVersion)
        try c.encodeIfPresent(whiteBalance, forKey: .whiteBalance)
        try c.put(tone, .tone, unless: standard.tone)
        try c.put(curve, .curve, unless: standard.curve)
        try c.put(hsl, .hsl, unless: standard.hsl)
        try c.put(monochrome, .monochrome, unless: standard.monochrome)
        try c.put(detail, .detail, unless: standard.detail)
        if let crop, !crop.isIdentity { try c.encode(crop, forKey: .crop) }
        try c.put(masks, .masks, unless: standard.masks)
    }

    /// Keep unsupported recipes verbatim, including fields a newer process
    /// might need. Supported recipes use the canonical sorted representation.
    public var json: String {
        if let originalJSON { return originalJSON }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    /// An existing row is never equivalent to a missing edit, even if its
    /// contents cannot be decoded. Keep the text for recovery and block writes.
    public init(storedJSON: String) {
        if let decoded = Self(json: storedJSON) {
            self = decoded
        } else {
            self.init()
            processVersion = 0
            originalJSON = storedJSON
        }
    }

    /// Reads stored settings. Nil if the text is not JSON at all; fields that are
    /// missing or cannot be read are standard.
    public init?(json: String) {
        let fields = RecipeFields()
        let decoder = JSONDecoder()
        decoder.userInfo[RecipeFields.key] = fields
        guard let settings = try? decoder.decode(Self.self, from: Data(json.utf8)) else { return nil }
        self = settings
        if process == nil || fields.needsOriginal { originalJSON = json }
    }
}

extension KeyedDecodingContainer {
    /// The value for `key`, or `fallback` if it is missing or of another type.
    func value<T: Decodable>(_ key: Key, default fallback: T) -> T {
        ((try? decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
    }
}

extension KeyedEncodingContainer {
    /// Writes `value` unless it is the standard.
    mutating func put<T: Encodable & Equatable>(_ value: T, _ key: Key, unless standard: T) throws {
        if value != standard { try encode(value, forKey: key) }
    }
}
