import CoreImage
import CoreImage.CIFilterBuiltins
import FolioCore
import Foundation
import Synchronization

/// Internal to a Develop session. Export never uses these display transforms.
public enum MaskDisplay: Sendable {
    case grayscale, overlay, sample
}

extension DevelopPipeline {
    static func greyChannel(_ base: CIImage, _ channel: DevelopSettings.ChannelFilter = .neutral) -> CIImage {
        let c = channel.weights
        let filter = CIFilter.colorMatrix()
        filter.inputImage = base
        let v = CIVector(x: c.0 / 100, y: c.1 / 100, z: c.2 / 100, w: 0)
        filter.rVector = v
        filter.gVector = v
        filter.bVector = v
        filter.aVector = CIVector(x: 0, y: 0, z: 0, w: 0)
        filter.biasVector = CIVector(x: 0, y: 0, z: 0, w: 1)
        // The opaque alpha bias extends the matrix beyond the photo. Restrict
        // it before sampling, finding edges, or building a second selection.
        return (filter.outputImage ?? base).cropped(to: base.extent)
            .applyingFilter("CIColorClamp").applyingFilter("CILinearToSRGBToneCurve")
    }

    /// Channel and hue selections keep seeing colour even in a black and white print.
    static func selectionInput(
        _ selection: DevelopSettings.Selection, base: CIImage, color: CIImage, scale: Double
    ) -> CIImage {
        switch selection.source {
        case .luminance: return greyChannel(base)
        case .colorLuminance: return greyChannel(color)
        case .saturation, .vibrance, .hue:
            return ColorSelection.image(color, selection: selection)
        case .edges, .texture:
            let grey = greyChannel(base)
            if selection.source == .edges {
                return grey.clampedToExtent().applyingFilter("CIEdges", parameters: [kCIInputIntensityKey: 3])
                    .cropped(to: base.extent).applyingFilter("CIColorClamp")
            }
            let blur = grey.clampedToExtent().applyingGaussianBlur(sigma: max(1, scale * 5))
            return scaledMask(grey.applyingFilter("CIDifferenceBlendMode", parameters: [
                kCIInputBackgroundImageKey: blur
            ]).cropped(to: base.extent), by: 6)
        default:
            return greyChannel(color, .init(rawValue: selection.source.rawValue) ?? .neutral)
        }
    }

    static func scaledMask(_ image: CIImage, by factor: Double, offset: Double = 0) -> CIImage {
        let f = CIFilter.colorMatrix()
        f.inputImage = image
        f.rVector = CIVector(x: factor, y: 0, z: 0, w: 0)
        f.gVector = CIVector(x: 0, y: factor, z: 0, w: 0)
        f.bVector = CIVector(x: 0, y: 0, z: factor, w: 0)
        f.biasVector = CIVector(x: offset, y: offset, z: offset, w: 0)
        return (f.outputImage ?? image).cropped(to: image.extent).applyingFilter("CIColorClamp")
    }

    private static func eased(_ image: CIImage) -> CIImage {
        let f = CIFilter.colorPolynomial()
        f.inputImage = image
        let curve = CIVector(x: 0, y: 0, z: 3, w: -2)
        f.redCoefficients = curve
        f.greenCoefficients = curve
        f.blueCoefficients = curve
        return f.outputImage ?? image
    }

    static func combined(_ a: CIImage, _ b: CIImage, by operation: DevelopSettings.Combine) -> CIImage {
        let key = kCIInputBackgroundImageKey
        switch operation {
        case .intersect: return a.applyingFilter("CIMultiplyCompositing", parameters: [key: b])
        case .subtract: return combined(a, b.applyingFilter("CIColorInvert"), by: .intersect)
        case .add: return a.applyingFilter("CIScreenBlendMode", parameters: [key: b])
        case .difference: return a.applyingFilter("CIDifferenceBlendMode", parameters: [key: b])
        }
    }

    static func gradient(_ input: CIImage, _ selection: DevelopSettings.Selection) -> CIImage {
        let midpoint = min(95, max(5, selection.midpoint)) / 100
        let ramp = midpoint == 0.5 ? input : input.applyingFilter("CIGammaAdjust", parameters: [
            "inputPower": log(0.5) / log(midpoint)
        ])
        switch selection.gradient {
        case .linear: return ramp
        case .smooth: return eased(ramp)
        case .reflected: return combined(ramp, ramp.applyingFilter("CIColorInvert"), by: .difference)
        case .band:
            return eased(scaledMask(combined(ramp, ramp.applyingFilter("CIColorInvert"), by: .difference), by: -1, offset: 1))
        case .stepped: return ramp.applyingFilter("CIColorPosterize", parameters: ["inputLevels": 5])
        }
    }

    static func shaped(_ input: CIImage, mask: DevelopSettings.LocalAdjustment) -> CIImage {
        let s = mask.selection
        switch s.shape {
        case .series:
            return tonalSeries(input, tones: mask.tones, level: mask.level)
        case .zone:
            let center = min(100, max(0, s.center)) / 100
            let width = min(100, max(1, s.width)) / 100
            let reference = CIImage(color: CIColor(red: center, green: center, blue: center,
                                                  colorSpace: RenderEngine.extendedLinear)!).cropped(to: input.extent)
            return eased(scaledMask(combined(input, reference, by: .difference), by: -1 / width, offset: 1))
        case .range:
            let low = min(100, max(0, min(s.low, s.high))) / 100
            let high = max(0, min(100, max(s.low, s.high))) / 100
            let fade = min(1, max(0.001, s.softness / 100))
            let rising = scaledMask(input, by: 1 / fade, offset: 1 - low / fade)
            let falling = scaledMask(input, by: -1 / fade, offset: 1 + high / fade)
            return eased(combined(rising, falling, by: .intersect))
        }
    }
}

/// A small 3D table in display RGB. Chroma gates the hue mask near the
/// neutral axis, where a hue angle is poorly defined.
private enum ColorSelection {
    private static let size = 32
    private struct Key: Equatable, Sendable {
        let source: DevelopSettings.SelectionSource
        let target: Double
        let radius: Double
    }

    // Four RGB tables at most (2 MiB). Build misses outside the lock so a
    // batch export cannot block an interactive render on the whole loop.
    private static let tables = Mutex<[(Key, Data)]>([])

    static func image(_ color: CIImage, selection: DevelopSettings.Selection) -> CIImage {
        let hue = selection.source == .hue
        let key = Key(source: selection.source, target: hue ? min(360, max(0, selection.hue)) : 0,
                      radius: hue ? min(180, max(5, selection.tolerance)) : 0)
        let cube = CIFilter.colorCube()
        cube.inputImage = color.applyingFilter("CIColorClamp").applyingFilter("CILinearToSRGBToneCurve")
        cube.cubeDimension = Float(size)
        cube.cubeData = tables.withLock { $0.first { $0.0 == key }?.1 } ?? table(for: key)
        return cube.outputImage ?? color
    }

    private static func table(for key: Key) -> Data {
        let target = key.target
        let radius = key.radius
        var table = [Float]()
        table.reserveCapacity(size * size * size * 4)
        for b in 0..<size {
            for g in 0..<size {
                for r in 0..<size {
                    let maximum = max(r, g, b)
                    let delta = maximum - min(r, g, b)
                    let chroma = Double(delta) / Double(size - 1)
                    var w = chroma
                    if key.source == .vibrance {
                        w = 4 * chroma * (1 - chroma)
                    } else if key.source == .hue && delta > 0 {
                        let sector: Double
                        if maximum == r { sector = Double(g - b) / Double(delta) }
                        else if maximum == g { sector = 2 + Double(b - r) / Double(delta) }
                        else { sector = 4 + Double(r - g) / Double(delta) }
                        let hue = (sector * 60 + 360).truncatingRemainder(dividingBy: 360)
                        let distance = abs(hue - target)
                        w = (1 - smoothstep(0, radius, min(distance, 360 - distance))) * smoothstep(0.025, 0.14, chroma)
                    }
                    let f = Float(w)
                    table.append(f)
                    table.append(f)
                    table.append(f)
                    table.append(1)
                }
            }
        }
        let data = table.withUnsafeBytes { Data($0) }
        tables.withLock { entries in
            if !entries.contains(where: { $0.0 == key }) {
                entries.insert((key, data), at: 0)
                if entries.count > 4 { entries.removeLast() }
            }
        }
        return data
    }
}
