import CoreImage
import CoreImage.CIFilterBuiltins
import FolioCore
import Foundation

extension DevelopPipeline {
    /// Mix in linear light. The filter presets, smart sliders and strength
    /// retain a unit sum. Only brightness deliberately moves neutral greys.
    static func mixed(_ input: CIImage, with mix: DevelopSettings.Monochrome, draft: Bool) -> CIImage {
        guard mix.mode != .off else { return input }
        var grade = ColorGrade()
        grade.hsl = mix.colors
        let color = graded(input, grade: grade, draft: draft)
        let neutral = DevelopSettings.ChannelFilter.neutral.weights
        let strength = max(0, min(mix.intensity, 200)) / 100
        let gain = exp2(min(4, max(-4, mix.brightness)))
        func coefficient(_ value: Double, _ start: Double) -> Double {
            (start + (max(-100, min(200, value)) - start) * strength) * gain / 100
        }
        let filter = CIFilter.colorMatrix()
        filter.inputImage = color
        let vector = CIVector(
            x: coefficient(mix.red, neutral.0), y: coefficient(mix.green, neutral.1),
            z: coefficient(mix.blue, neutral.2), w: 0)
        filter.rVector = vector
        filter.gVector = vector
        filter.bVector = vector
        guard let grey = filter.outputImage else { return input }
        if mix.mode == .luminosity {
            return blended(grey, over: input, mode: .luminosity)
        }
        guard mix.shadowTint > 0 || mix.highlightTint > 0 else { return grey }
        // Two independent tints, weighted by x(1-x)^2 and x^2(1-x).
        // Both vanish at black and paper white. Remove the tint's luminance
        // so that splitting the tone does not introduce an exposure shift.
        func tint(_ hue: Double, _ amount: Double) -> SIMD3<Double> {
            let angle = hue * .pi / 180
            let offset = 2 * Double.pi / 3
            let rgb = SIMD3(cos(angle), cos(angle - offset), cos(angle + offset))
            let y = rgb.x * 0.2126 + rgb.y * 0.7152 + rgb.z * 0.0722
            return (rgb - SIMD3(repeating: y)) * (min(max(amount, 0), 100) / 160)
        }
        let shadow = tint(mix.shadowHue, mix.shadowTint)
        let highlight = tint(mix.highlightHue, mix.highlightTint)
        func curve(_ i: Int) -> CIVector {
            CIVector(x: 0, y: 1 + shadow[i], z: highlight[i] - 2 * shadow[i], w: shadow[i] - highlight[i])
        }
        let tone = CIFilter.colorPolynomial()
        tone.inputImage = grey.applyingFilter("CIColorClamp")
        tone.redCoefficients = curve(0)
        tone.greenCoefficients = curve(1)
        tone.blueCoefficients = curve(2)
        return tone.outputImage ?? grey
    }

    static func blended(_ foreground: CIImage, over base: CIImage, mode: DevelopSettings.Blend) -> CIImage {
        guard mode != .normal else { return foreground }
        let name = mode.rawValue.prefix(1).uppercased() + mode.rawValue.dropFirst()
        return foreground.applyingFilter("CI" + name + "BlendMode", parameters: [kCIInputBackgroundImageKey: base])
            .cropped(to: base.extent)
    }
}
