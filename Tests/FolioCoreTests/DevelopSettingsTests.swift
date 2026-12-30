import CoreGraphics
import Foundation
import Testing

@testable import FolioCore

@Suite struct DevelopSettingsTests {
    @Test func presetsKeepTheTargetsProcessAndLegacyEditsStayImplicit() throws {
        var legacy = try #require(DevelopSettings(json: #"{"tone":{"exposure":1}}"#))
        legacy.tone.contrast = 12
        #expect(legacy.canRecordVersion)
        #expect(!legacy.json.contains("process_version"))
        let fresh = legacy.applying(to: nil)
        #expect(fresh.json.contains(#""process_version":1"#))
        #expect(fresh.applying(to: legacy) == legacy)
        #expect(legacy.applying(to: fresh) == fresh)
        #expect(!DevelopSettings(storedJSON: #"{"future":true}"#).canRecordVersion)
        #expect(!DevelopSettings(storedJSON: #"{"process_version":9}"#).canRecordVersion)
    }

    @Test func untouchedSettingsAreNeutralAndStoreAlmostNothing() {
        let settings = DevelopSettings()
        #expect(settings.isNeutral)
        #expect(settings.json == #"{"process_version":1}"#)
        #expect(DevelopSettings(json: "{}") == settings)
    }

    @Test func onlyMissingVersionsDefaultToTheOriginalProcess() throws {
        #expect(DevelopSettings(json: "{}")?.process == .v1)
        #expect(DevelopSettings(json: #"{"process_version":1}"#)?.process == .v1)
        for version in ["2", "-1", "0", "null", "true", "1.5", #""1""#] {
            let text = #"{"process_version":\#(version),"future":{"mode":42}}"#
            let recipe = try #require(DevelopSettings(json: text))
            #expect(recipe.process == nil)
            #expect(!recipe.isNeutral)
            #expect(recipe.json == text)
            #expect(throws: DevelopSettings.CompatibilityError.self) { try recipe.requireSupportedProcess() }
        }
    }

    @Test func unknownRecipeFieldsSurviveWithoutReencoding() throws {
        for text in [
            #"{"process_version":1, "future":[null,123456789012345678901234567890,true]}"#,
            #"{"tone":{"exposure":1,"future":false}}"#,
            #"{"detail":{"denoise":{"ai":true}}}"#,
            #"{"hsl":{"infrared":{"hue":1}}}"#,
            #"{"masks":[{"kind":"depth"}]}"#,
            #"{"masks":[{"effect":{"blend":"future"}}]}"#,
            #"{"masks":[{"effect":{"fill":{"red":0,"green":0,"blue":0,"alpha":0.2}}}]}"#,
            #"{"masks":[{"strokes":[{"tip":{"new":null}}]}]}"#,
            #"{"masks":[{"effect":{"mix":{"colors":{"red":{"extra":"ö"}}}}}]}"#,
        ] {
            var recipe = try #require(DevelopSettings(json: text))
            #expect(recipe.compatibilityError == .unknownFields, "\(text)")
            #expect(!recipe.isNeutral)
            recipe.tone.exposure = -1
            #expect(recipe.json == text)
            #expect(throws: DevelopSettings.CompatibilityError.self) { _ = try JSONEncoder().encode(recipe) }
        }
        let known = try #require(DevelopSettings(json: #"{"tone":{"exposure":0}}"#))
        #expect(known.isNeutral && known.compatibilityError == nil)
        #expect(known.json == DevelopSettings().json)
    }

    @Test func luminositySettingsAreBoundedAndCompatibleWithOlderMasks() throws {
        let settings = try #require(DevelopSettings(json: """
            {"masks":[{"id":"00000000-0000-0000-0000-000000000001","kind":"brush"},
                      {"id":"00000000-0000-0000-0000-000000000002","kind":"luminosity","tones":"midtones","level":999,"invert":true},
                      {"id":"00000000-0000-0000-0000-000000000003","kind":"luminosity","tones":"unknown","level":-3}]}
            """))
        try #require(settings.masks.count == 3)
        #expect(settings.masks[0].kind == .brush)
        #expect(settings.masks[1].kind == .luminosity)
        #expect(settings.masks[1].tones == .midtones)
        #expect(settings.masks[1].invert)
        #expect(settings.masks[1].level == 5)
        #expect(settings.masks[2].tones == .lights)
        #expect(settings.masks[2].level == 1)
        #expect(settings.compatibilityError == .unknownFields)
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

    /// The catalog and the sidecars hold this text. It may only change with a reason.
    @Test func everyFieldIsStoredAsBefore() throws {
        let stored = """
            {"crop":{"angle":-1.25,"h":0.93,"turns":1,"w":0.9,"x":0.05,"y":0.02},"curve":{"blue":[[0,0.05],[1,1]],\
            "green":[[0,0],[1,0.9]],"luma":[[0,0],[0.25,0.22],[1,1]],"red":[[0,0.1],[1,1]]},\
            "detail":{"denoise":{"color":15,"strength":50},"sharpen":{"amount":40,"radius":1.5}},\
            "hsl":{"magenta":{"lum":-60},"red":{"hue":3,"lum":5,"sat":-4}},"masks":[{"contrast":7,\
            "effect":{"blend":"softLight","curve":{"blue":[[0,0.05],[1,1]],"green":[[0,0],[1,0.9]],"luma":[[0,0],\
            [0.25,0.22],[1,1]],"red":[[0,0.1],[1,1]]},"enabled":false,"fill":{"blue":0.75,"green":0.5,"red":0.25},\
            "mix":{"blue":10,"brightness":0.5,"colors":{"magenta":{"lum":-60},"red":{"hue":3,"lum":5,"sat":-4}},\
            "green":60,"highlightHue":209,"highlightTint":42,"intensity":80,"mode":"luminosity","red":30,\
            "shadowHue":33,"shadowTint":48},"opacity":67,"restoreColor":true},"exposure":0.3,"feather":61,\
            "id":"00000000-0000-0000-0000-000000000001","invert":true,"kind":"radial","level":3,"saturation":-9,\
            "selection":{"blur":4,"center":40,"combine":"subtract","constrain":true,"gain":2.5,"gradient":"band",\
            "high":90,"hue":120,"low":10,"midpoint":35,"other":"00000000-0000-0000-0000-000000000002",\
            "shape":"range","softness":5,"source":"hue","tolerance":60,"width":30},"strokes":[{"erases":true,\
            "points":[0.2,0.3,0.4,0.5],"size":0.1,"tip":{"flow":12,"hardness":17,"opacity":45}}],"tones":"darks",\
            "warmth":11,"x1":0.25,"x2":0.2,"y1":0.75,"y2":0.4}],"monochrome":{"blue":10,"brightness":0.5,\
            "colors":{"magenta":{"lum":-60},"red":{"hue":3,"lum":5,"sat":-4}},"green":60,"highlightHue":209,\
            "highlightTint":42,"intensity":80,"mode":"luminosity","red":30,"shadowHue":33,"shadowTint":48},\
            "process_version":1,"tone":{"blacks":-8,"contrast":12,"exposure":0.35,"highlights":-40,"saturation":-10,\
            "shadows":25,"vibrance":20,"whites":5},"white_balance":{"as_shot_temp":5200,"as_shot_tint":1,"temp":5600,\
            "tint":4}}
            """
        #expect(try #require(DevelopSettings(json: stored)).json == stored)
    }

    /// Another default would change every photo whose settings leave the field out.
    @Test func aFieldAtItsDefaultIsLeftOut() throws {
        let spelledOut = """
            {"crop":{"angle":0,"h":1,"turns":0,"w":1,"x":0,"y":0},"curve":{"blue":[],"green":[],"luma":[],"red":[]},\
            "detail":{"denoise":{"color":0,"strength":0},"sharpen":{"amount":0,"radius":1}},"hsl":{"red":{"hue":0,\
            "lum":0,"sat":0}},"masks":[{"contrast":0,"effect":{"blend":"normal","curve":{"blue":[],"green":[],\
            "luma":[],"red":[]},"enabled":true,"mix":{"blue":7.22,"brightness":0,"colors":{},"green":71.52,\
            "highlightHue":38,"highlightTint":0,"intensity":100,"mode":"off","red":21.26,"shadowHue":220,\
            "shadowTint":0},"opacity":100,"restoreColor":false},"exposure":0,"feather":50,\
            "id":"00000000-0000-0000-0000-000000000001","invert":false,"kind":"linear","level":1,"saturation":0,\
            "selection":{"blur":0,"center":50,"combine":"intersect","constrain":false,"gain":1,"gradient":"linear",\
            "high":75,"hue":210,"low":25,"midpoint":50,"shape":"series","softness":15,"source":"luminance",\
            "tolerance":40,"width":20},"strokes":[{"erases":false,"points":[0.2,0.3],"size":0.05,"tip":{"flow":100,\
            "hardness":100,"opacity":100}}],"tones":"lights","warmth":0,"x1":0.5,"x2":0.5,"y1":0,"y2":0.5}],\
            "monochrome":{"blue":7.22,"brightness":0,"colors":{},"green":71.52,"highlightHue":38,"highlightTint":0,\
            "intensity":100,"mode":"off","red":21.26,"shadowHue":220,"shadowTint":0},"process_version":1,\
            "tone":{"blacks":0,"contrast":0,"exposure":0,"highlights":0,"saturation":0,"shadows":0,"vibrance":0,\
            "whites":0}}
            """
        let settings = try #require(DevelopSettings(json: spelledOut))
        let stored = """
            {"masks":[{"contrast":0,"exposure":0,"feather":50,"id":"00000000-0000-0000-0000-000000000001",\
            "invert":false,"kind":"linear","saturation":0,"strokes":[{"points":[0.2,0.3],"size":0.05}],"warmth":0,\
            "x1":0.5,"x2":0.5,"y1":0,"y2":0.5}],"process_version":1}
            """
        #expect(settings.json == stored)
        #expect(DevelopSettings(json: stored) == settings)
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
