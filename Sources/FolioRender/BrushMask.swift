import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import FolioCore
import Foundation

/// Paints the strokes of a brush mask into a picture: white where they painted,
/// black elsewhere and where an erasing stroke went over it afterwards.
enum BrushMask {
    /// The strokes are drawn at most this many pixels along the long edge and then
    /// scaled up; the soft edge hides the difference, and a mask of a 40-megapixel RAW
    /// drawn in full would cost 40 MB for every render.
    static let maximumLongEdge = 2048.0

    /// The mask for a picture covering `extent`, nil if no stroke paints anything.
    /// `feather` (0 … 100) softens the edge by up to half the strokes' width.
    static func image(strokes: [DevelopSettings.BrushStroke], feather: Double, extent: CGRect) -> CIImage? {
        guard strokes.contains(where: { !$0.erases && !$0.points.isEmpty }),
            extent.width >= 1, extent.height >= 1, extent.width.isFinite, extent.height.isFinite
        else { return nil }
        let longEdge = max(extent.width, extent.height)
        let scale = min(1, maximumLongEdge / longEdge)
        let width = max(Int((extent.width * scale).rounded(.up)), 1)
        let height = max(Int((extent.height * scale).rounded(.up)), 1)
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return nil }
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setLineCap(.round)
        context.setLineJoin(.round)
        let drawnLongEdge = Double(max(width, height))
        // The strokes count from the top left, the context from the bottom left.
        func point(_ p: CGPoint) -> CGPoint {
            CGPoint(x: p.x * Double(width), y: (1 - p.y) * Double(height))
        }
        for stroke in strokes where !stroke.points.isEmpty {
            let lineWidth = max(stroke.size * drawnLongEdge, 1)
            let shade: CGFloat = stroke.erases ? 0 : 1
            context.setStrokeColor(gray: shade, alpha: 1)
            context.setFillColor(gray: shade, alpha: 1)
            if stroke.points.count == 1 {
                let centre = point(stroke.points[0])
                context.fillEllipse(
                    in: CGRect(
                        x: centre.x - lineWidth / 2, y: centre.y - lineWidth / 2, width: lineWidth, height: lineWidth))
                continue
            }
            context.setLineWidth(lineWidth)
            context.beginPath()
            context.move(to: point(stroke.points[0]))
            for next in stroke.points.dropFirst() {
                context.addLine(to: point(next))
            }
            context.strokePath()
        }
        guard let drawn = context.makeImage() else { return nil }
        var image = CIImage(cgImage: drawn).transformed(
            by: CGAffineTransform(scaleX: extent.width / Double(width), y: extent.height / Double(height))
                .concatenating(CGAffineTransform(translationX: extent.minX, y: extent.minY)))
        let painting = strokes.filter { !$0.erases }
        let averageWidth = painting.map(\.size).reduce(0, +) / Double(max(painting.count, 1)) * longEdge
        let radius = min(max(feather, 0), 100) / 100 * averageWidth / 4
        if radius >= 0.5 {
            let blur = CIFilter.gaussianBlur()
            blur.inputImage = image.clampedToExtent()
            blur.radius = Float(radius)
            image = blur.outputImage ?? image
        }
        return image.cropped(to: extent)
    }
}
