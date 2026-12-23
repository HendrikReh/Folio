import CoreGraphics
import Foundation
import Testing

@testable import FolioCore

@Suite struct DevelopSettingsTests {
    @Test func untouchedSettingsAreNeutralAndStoreAlmostNothing() {
        let settings = DevelopSettings()
        #expect(settings.isNeutral)
        #expect(settings.json == #"{"process_version":1}"#)
        #expect(DevelopSettings(json: "{}") == settings)
    }

    @Test func luminositySettingsAreBoundedAndCompatibleWithOlderMasks() throws {
        let settings = try #require(DevelopSettings(json: """
            {"masks":[{"kind":"brush"},{"kind":"luminosity","tones":"midtones","level":999,"invert":true},
                      {"kind":"luminosity","tones":"unknown","level":-3}]}
            """))
        try #require(settings.masks.count == 3)
        #expect(settings.masks[0].kind == .brush)
        #expect(settings.masks[1].kind == .luminosity)
        #expect(settings.masks[1].tones == .midtones)
        #expect(settings.masks[1].invert)
        #expect(settings.masks[1].level == 5)
        #expect(settings.masks[2].tones == .lights)
        #expect(settings.masks[2].level == 1)
        #expect(DevelopSettings(json: settings.json) == settings)
        var legacy = DevelopSettings()
        legacy.masks = [settings.masks[0]]
        #expect(!legacy.json.contains("tones") && !legacy.json.contains("level"))
    }

    @Test func monochromeMixerBalancesAtExtremesAndRoundTrips() throws {
        var settings = DevelopSettings()
        settings.monochrome.mode = .monochrome
        for channel in [DevelopSettings.CurveChannel.red, .green, .blue] {
            for target in [-200.0, -20.0, 0.0, 100.0, 210.0] {
                settings.monochrome.balance(channel, to: target)
                let mix = settings.monochrome
                #expect(abs(mix.red + mix.green + mix.blue - 100) < 0.0001)
                #expect([mix.red, mix.green, mix.blue].allSatisfy { (-100...200).contains($0) })
            }
        }
        settings.monochrome.randomize()
        settings.monochrome.colors[.blue].luminance = -60
        settings.monochrome.shadowTint = 20
        var brush = DevelopSettings.LocalAdjustment(kind: .brush)
        brush.selection.source = .red
        brush.selection.constrain = true
        brush.effect.blend = .softLight
        brush.effect.opacity = 67
        brush.strokes = [.init(points: [.init(x: 0.3, y: 0.5)])]
        brush.strokes[0].tip.hardness = 17
        brush.strokes[0].tip.flow = 12
        brush.strokes[0].tip.opacity = 45
        var zone = DevelopSettings.LocalAdjustment(kind: .luminosity)
        zone.selection.shape = .zone
        zone.selection.other = brush.id
        zone.selection.combine = .subtract
        zone.effect.mix = settings.monochrome
        zone.effect.curve.red = [.init(x: 0, y: 0.1), .init(x: 1, y: 1)]
        zone.effect.fill = .init(red: 0.25, green: 0.5, blue: 1)
        settings.masks = [brush, zone]
        #expect(try #require(DevelopSettings(json: settings.json)) == settings)
    }

    @Test func olderMasksAndMissingMixerFieldsKeepTheirDefaults() throws {
        let json = #"{"masks":[{"kind":"brush","strokes":[{"points":[0.2,0.3]}]}],"monochrome":{"green":"invalid"}}"#
        let settings = try #require(DevelopSettings(json: json))
        #expect(settings.monochrome == .init())
        let old = try #require(settings.masks.first)
        #expect(old.selection == .init() && old.effect == .init())
        #expect(old.strokes.first?.tip == .init())
        for key in ["selection", "tip", "effect", "monochrome"] { #expect(!settings.json.contains(key)) }
    }

    @Test func everyControlSurvivesStoring() throws {
        var settings = DevelopSettings()
        settings.whiteBalance = .init(temperature: 5600, tint: 4, asShotTemperature: 5200, asShotTint: 1)
        settings.tone.exposure = 0.35
        settings.tone.contrast = 12
        settings.tone.highlights = -40
        settings.tone.shadows = 25
        settings.tone.whites = 5
        settings.tone.blacks = -8
        settings.tone.vibrance = 20
        settings.tone.saturation = -10
        settings.curve[.luma] = [.init(x: 0, y: 0), .init(x: 0.25, y: 0.22), .init(x: 0.75, y: 0.8), .init(x: 1, y: 1)]
        settings.curve[.blue] = [.init(x: 0, y: 0.05), .init(x: 1, y: 1)]
        settings.hsl[.blue] = .init(saturation: -15, luminance: -10)
        settings.detail.sharpenAmount = 40
        settings.detail.noiseReduction = 50
        settings.crop = .init(x: 0.05, y: 0.02, w: 0.9, h: 0.93, angle: -1.2, turns: 1)
        var mask = DevelopSettings.LocalAdjustment(kind: .radial)
        mask.exposure = 0.3
        settings.masks = [mask]

        let restored = try #require(DevelopSettings(json: settings.json))
        #expect(restored == settings)
        #expect(!restored.isNeutral)
    }

    /// The example from the specification, with fields Folio does not know (lens) and
    /// a mask kind it does (subject).
    @Test func readsTheSpecificationsExample() throws {
        let json = """
            {
              "process_version": 1,
              "white_balance": {"mode": "custom", "temp": 5600, "tint": 4},
              "tone": {"exposure": 0.35, "contrast": 12, "highlights": -40, "shadows": 25},
              "curve": {"luma": [[0, 0], [0.25, 0.22], [0.75, 0.8], [1, 1]]},
              "hsl": {"blue": {"sat": -15, "lum": -10}},
              "detail": {"sharpen": {"amount": 40, "radius": 1.0}, "denoise": {"ai": true, "strength": 50}},
              "lens": {"profile": "auto", "chromatic_aberration": true},
              "crop": {"x": 0.05, "y": 0.02, "w": 0.9, "h": 0.93, "angle": -1.2}
            }
            """
        let settings = try #require(DevelopSettings(json: json))
        #expect(settings.whiteBalance?.temperature == 5600)
        #expect(settings.tone.exposure == 0.35)
        #expect(settings.tone.shadows == 25)
        #expect(settings.tone.whites == 0)
        #expect(settings.curve.luma.count == 4)
        #expect(settings.hsl[.blue].saturation == -15)
        #expect(settings.hsl[.red] == DevelopSettings.HSLShift())
        #expect(settings.detail.sharpenAmount == 40)
        #expect(settings.detail.noiseReduction == 50)
        #expect(settings.crop?.angle == -1.2)
    }

    @Test func aFieldThatCannotBeReadIsStandardAndTheRestStays() throws {
        let settings = try #require(
            DevelopSettings(json: #"{"tone": {"exposure": "viel", "contrast": 30}, "crop": 7, "hsl": []}"#))
        #expect(settings.tone.exposure == 0)
        #expect(settings.tone.contrast == 30)
        #expect(settings.crop == nil)
        #expect(settings.hsl.isNeutral)
        #expect(DevelopSettings(json: "kein JSON") == nil)
    }

    @Test func aStraightCurveAndAnEmptyShiftAreNotStored() {
        var settings = DevelopSettings()
        settings.curve[.luma] = DevelopSettings.Curves.straight
        settings.hsl[.green] = .init(hue: 10)
        settings.hsl[.green] = .init()
        #expect(settings.isNeutral)
    }

    @Test func cropStaysInsideTheFrame() {
        let crop = DevelopSettings.Crop(x: 0.8, y: -1, w: 0.5, h: 3, angle: 80, turns: 5).normalized
        #expect(crop.x == 0.5)
        #expect(crop.y == 0)
        #expect(crop.h == 1)
        #expect(crop.angle == 45)
        #expect(crop.turns == 1)
    }

    @Test func turningSwapsTheSidesAndStraighteningShrinksTheFrame() {
        let size = CGSize(width: 6000, height: 4000)
        #expect(DevelopSettings.Crop(x: 0, y: 0, w: 1, h: 1, turns: 1).frameSize(for: size) == CGSize(width: 4000, height: 6000))
        #expect(DevelopSettings.Crop(x: 0, y: 0, w: 0.5, h: 0.25).outputSize(for: size) == CGSize(width: 3000, height: 1000))

        let straightened = DevelopSettings.Crop(x: 0, y: 0, w: 1, h: 1, angle: 10).frameSize(for: size)
        #expect(straightened.width < 6000)
        // The frame keeps the proportions of the picture.
        #expect(abs(straightened.width / straightened.height - 1.5) < 0.0001)
        // And its corners lie inside the turned picture: 6000·cos + 4000·sin of the
        // frame must fit into the width.
        let radians = 10 * Double.pi / 180
        #expect(straightened.width * cos(radians) + straightened.height * sin(radians) <= 6000.001)
        #expect(straightened.width * sin(radians) + straightened.height * cos(radians) <= 4000.001)
    }

    @Test func updatingAMaskChangesOnlyTheOneWithItsId() {
        var settings = DevelopSettings()
        settings.masks = [.init(kind: .linear), .init(kind: .brush), .init(kind: .linear)]
        var expected = settings
        expected.masks[1].exposure = 1
        settings.updateMask(settings.masks[1].id) { $0.exposure = 1 }
        #expect(settings == expected)

        // A mask that was deleted meanwhile is no mask to change.
        settings.updateMask(UUID()) { $0.exposure = 2 }
        #expect(settings == expected)
    }

    @Test func askingForTheCropDoesNotStoreOne() {
        var settings = DevelopSettings()
        #expect(settings.cropOrFull == DevelopSettings.Crop())
        #expect(settings.crop == nil && settings.isNeutral)
        settings.crop = .init(x: 0.1, y: 0.1, w: 0.5, h: 0.5)
        #expect(settings.cropOrFull == settings.crop)
    }

    @Test func pastingKeepsTheCropOfThePhotoItGoesTo() {
        var copied = DevelopSettings()
        copied.tone.exposure = 1
        copied.crop = .init(x: 0, y: 0, w: 0.5, h: 0.5)
        var target = DevelopSettings()
        target.crop = .init(x: 0.1, y: 0.1, w: 0.8, h: 0.8)

        let pasted = copied.keepingGeometry(of: target)
        #expect(pasted.tone.exposure == 1)
        #expect(pasted.crop == target.crop)
        #expect(copied.keepingGeometry(of: nil).crop == nil)
        #expect(!target.hasColorChanges)
        #expect(copied.hasColorChanges)
    }
}
