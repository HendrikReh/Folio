import CoreGraphics
import Foundation
import Testing

@testable import FolioCore

/// Brush masks as settings, and where a point of the picture shown lies in the
/// picture before turning, straightening and cropping, where the strokes are kept.
@Suite struct BrushTests {
    private func close(_ a: CGPoint, _ b: CGPoint) -> Bool {
        abs(a.x - b.x) < 1e-9 && abs(a.y - b.y) < 1e-9
    }

    @Test func strokesAreStoredCompactlyAndReadBack() throws {
        var settings = DevelopSettings()
        var mask = DevelopSettings.LocalAdjustment(kind: .brush)
        mask.exposure = 1
        mask.strokes = [
            .init(points: [CGPoint(x: 0.1, y: 0.2), CGPoint(x: 0.123456, y: 0.25)], size: 0.05),
            .init(points: [CGPoint(x: 0.5, y: 0.5)], size: 0.1, erases: true),
        ]
        settings.masks = [mask]
        let json = settings.json
        #expect(json.contains(#""points":[0.1,0.2,0.1235,0.25]"#))
        #expect(json.contains(#""erases":true"#))

        let back = try #require(DevelopSettings(json: json))
        let strokes = back.masks[0].strokes
        #expect(strokes.count == 2)
        #expect(strokes[0].points == [CGPoint(x: 0.1, y: 0.2), CGPoint(x: 0.1235, y: 0.25)])
        #expect(strokes[0].erases == false)
        #expect(strokes[1] == .init(points: [CGPoint(x: 0.5, y: 0.5)], size: 0.1, erases: true))
        #expect(back.masks[0].kind == .brush)
    }

    @Test func otherMasksStoreNoStrokes() throws {
        var settings = DevelopSettings()
        var mask = DevelopSettings.LocalAdjustment(kind: .linear)
        mask.exposure = -0.5
        settings.masks = [mask]
        #expect(!settings.json.contains("strokes"))
        #expect(DevelopSettings(json: settings.json) == settings)
    }

    @Test func aBrushMaskWithoutPaintChangesNothing() {
        var mask = DevelopSettings.LocalAdjustment(kind: .brush)
        mask.exposure = 1
        #expect(mask.isNeutral)
        mask.strokes = [.init(points: [CGPoint(x: 0.5, y: 0.5)], erases: true)]
        #expect(mask.isNeutral)
        mask.strokes.append(.init(points: [CGPoint(x: 0.5, y: 0.5)]))
        #expect(!mask.isNeutral)
        // Inverted, an empty mask covers everything.
        mask.strokes = []
        mask.invert = true
        #expect(!mask.isNeutral)
    }

    @Test func aPointOfThePictureShownIsFoundBeforeCropAndTurn() {
        let size = CGSize(width: 600, height: 400)
        let point = CGPoint(x: 0.2, y: 0.3)
        #expect(close(DevelopSettings.Crop().sourcePoint(of: point, size: size), point))

        // The middle of the top right quarter.
        let quarter = DevelopSettings.Crop(x: 0.5, y: 0, w: 0.5, h: 0.5)
        #expect(close(quarter.sourcePoint(of: CGPoint(x: 0.5, y: 0.5), size: size), CGPoint(x: 0.75, y: 0.25)))
        #expect(close(quarter.sourcePoint(of: point, size: size, wholeFrame: true), point))

        // A quarter turn clockwise brings the bottom left to the top left.
        let turned = DevelopSettings.Crop(x: 0, y: 0, w: 1, h: 1, turns: 1)
        #expect(close(turned.sourcePoint(of: .zero, size: size), CGPoint(x: 0, y: 1)))
        #expect(close(turned.sourcePoint(of: CGPoint(x: 1, y: 0), size: size), .zero))
        #expect(close(turned.sourcePoint(of: CGPoint(x: 1, y: 1), size: size), CGPoint(x: 1, y: 0)))
        let upsideDown = DevelopSettings.Crop(x: 0, y: 0, w: 1, h: 1, turns: 2)
        #expect(close(upsideDown.sourcePoint(of: point, size: size), CGPoint(x: 0.8, y: 0.7)))

        // Straightening turns about the middle, which stays where it is.
        let straightened = DevelopSettings.Crop(x: 0, y: 0, w: 1, h: 1, angle: 10)
        let middle = CGPoint(x: 0.5, y: 0.5)
        #expect(close(straightened.sourcePoint(of: middle, size: size), middle))
        // The picture was turned clockwise, so a point right of the middle comes from
        // above it... and lies within the picture, since the frame is inside it.
        let right = straightened.sourcePoint(of: CGPoint(x: 0.9, y: 0.5), size: size)
        #expect(right.x > 0.5 && right.y < 0.5)
        for corner in [CGPoint.zero, CGPoint(x: 1, y: 0), CGPoint(x: 0, y: 1), CGPoint(x: 1, y: 1)] {
            let found = straightened.sourcePoint(of: corner, size: size)
            #expect((-1e-9...1 + 1e-9).contains(found.x) && (-1e-9...1 + 1e-9).contains(found.y))
        }
    }
}
