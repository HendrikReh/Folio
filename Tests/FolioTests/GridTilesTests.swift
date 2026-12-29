import CoreGraphics
import Testing
@testable import Folio

@Suite struct GridTilesTests {
    /// Grids of the smallest window, a usual one, a large display, and a narrow, high one.
    static let areas = [
        CGSize(width: 480, height: 440), CGSize(width: 901, height: 703), CGSize(width: 1440, height: 650),
        CGSize(width: 2560, height: 1301), CGSize(width: 500, height: 1200),
    ]

    @Test(arguments: areas)
    func theLastStepShowsFourPhotos(area: CGSize) {
        let tile = GridTiles.size(in: area, preferred: GridTiles.largest)
        // One point lies between the tiles.
        #expect(Int((area.width + 1) / (tile.width + 1)) == 2)
        #expect(Int((area.height + 1) / (tile.height + 1)) == 2)
        #expect(area.width - 2 * tile.width <= 3 && area.height - 2 * tile.height <= 3)
    }

    @Test(arguments: areas)
    func noStepMakesThePhotosSmallerAgain(area: CGSize) {
        var last = CGSize.zero
        for step in 0...100 {
            let tile = GridTiles.size(
                in: area, preferred: GridTiles.preferred(at: Double(step) / 100, in: area.width))
            #expect(tile.width >= last.width && tile.height >= last.height, "step \(step)")
            last = tile
        }
    }

    @Test func theSliderShowsWhereItWasPut() {
        for step in 0...10 {
            let position = Double(step) / 10
            let size = GridTiles.preferred(at: position, in: 1200)
            #expect(abs(GridTiles.position(of: size, in: 1200) - position) < 0.0001)
        }
        // At the end it stays there, however large the window gets.
        #expect(GridTiles.position(of: GridTiles.preferred(at: 1, in: 600), in: 3000) == 1)
        // A width from an earlier version stays the width it was.
        #expect(GridTiles.size(in: CGSize(width: 1200, height: 800), preferred: 140) == CGSize(width: 132, height: 132))
        #expect(GridTiles.position(of: 140, in: 0).isFinite)
    }

    @Test func onlyLargeTilesNeedMoreThanTheThumbnail() {
        #expect(GridTiles.pixels(for: CGSize(width: 140, height: 140)) == nil)
        #expect(GridTiles.pixels(for: CGSize(width: 300, height: 300)) == 640)
        #expect(GridTiles.pixels(for: CGSize(width: 600, height: 400)) == 1280)
        #expect(GridTiles.pixels(for: CGSize(width: 3000, height: 1600)) == 2560)
    }
}
