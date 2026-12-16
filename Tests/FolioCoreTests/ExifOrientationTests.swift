import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import FolioCore

/// Rectangles between the picture as stored and as shown, for face regions in XMP.
@Suite struct ExifOrientationTests {
    private func close(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 1e-9 && abs(a.minY - b.minY) < 1e-9 && abs(a.width - b.width) < 1e-9
            && abs(a.height - b.height) < 1e-9
    }

    @Test func storedAndShownUndoEachOther() {
        let rect = CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.15)
        for orientation in 1...8 {
            let shown = ExifOrientation.shown(rect, orientation: orientation)
            #expect(close(ExifOrientation.stored(shown, orientation: orientation), rect), "orientation \(orientation)")
        }
        // An orientation outside 1 … 8 changes nothing.
        #expect(ExifOrientation.shown(rect, orientation: 0) == rect)
    }

    @Test func aQuarterTurnSwapsTheSides() {
        let corner = CGRect(x: 0, y: 0, width: 0.2, height: 0.1)
        // 6: turned clockwise, the stored top left goes to the top right.
        #expect(close(ExifOrientation.shown(corner, orientation: 6), CGRect(x: 0.9, y: 0, width: 0.1, height: 0.2)))
        // 8: turned counter-clockwise, it goes to the bottom left.
        #expect(close(ExifOrientation.shown(corner, orientation: 8), CGRect(x: 0, y: 0.8, width: 0.1, height: 0.2)))
        #expect(close(ExifOrientation.shown(corner, orientation: 3), CGRect(x: 0.8, y: 0.9, width: 0.2, height: 0.1)))
    }

    /// The same as ImageIO: a white patch in the stored pixels lies, once ImageIO has
    /// turned the picture by its orientation tag, where `shown` says.
    @Test func agreesWithHowImageIOTurnsAPicture() throws {
        let (width, height) = (60, 40)
        let patch = CGRect(x: 0.05, y: 0.1, width: 0.2, height: 0.25)
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        // Core Graphics counts from the bottom.
        context.fill(
            CGRect(
                x: patch.minX * Double(width), y: (1 - patch.maxY) * Double(height), width: patch.width * Double(width),
                height: patch.height * Double(height)))
        let stored = try #require(context.makeImage())

        for orientation in 1...8 {
            let data = NSMutableData()
            let destination = try #require(
                CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, stored, [kCGImagePropertyOrientation: orientation] as CFDictionary)
            #expect(CGImageDestinationFinalize(destination))
            let source = try #require(CGImageSourceCreateWithData(data, nil))
            let upright = try #require(
                CGImageSourceCreateThumbnailAtIndex(
                    source, 0,
                    [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: 60,
                    ] as CFDictionary))
            let shown = ExifOrientation.shown(patch, orientation: orientation)
            #expect(try brightness(of: upright, at: CGPoint(x: shown.midX, y: shown.midY)) > 200, "orientation \(orientation)")
            // The point opposite the patch stays dark.
            #expect(
                try brightness(of: upright, at: CGPoint(x: 1 - shown.midX, y: 1 - shown.midY)) < 50,
                "orientation \(orientation)")
        }
    }

    /// The brightness of one pixel, the point in shares of the picture from the top left.
    private func brightness(of image: CGImage, at point: CGPoint) throws -> Int {
        let (w, h) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        pixels.withUnsafeMutableBytes { raw in
            let context = CGContext(
                data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        // The buffer starts with the top row.
        let x = min(Int(point.x * Double(w)), w - 1)
        let y = min(Int(point.y * Double(h)), h - 1)
        return Int(pixels[(y * w + x) * 4])
    }
}
