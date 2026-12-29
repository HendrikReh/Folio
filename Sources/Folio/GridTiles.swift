import CoreGraphics
import FolioCore
import Foundation

/// How the grid divides its visible area into tiles, and what the slider below it stands for.
///
/// The setting is the width wanted for a tile, in points. The grid fills whole rows, so it
/// takes the number of columns that comes closest. At the slider's right end two columns
/// and two rows fill the grid, whatever size the window has.
enum GridTiles {
    static let smallest: CGFloat = 96
    /// The slider's right end. It is no width of its own but more than any window has, so
    /// the grid still shows four photos after the window has grown.
    static let largest: CGFloat = 10_000

    /// What a tile keeps free around its photo for the frame, the name and the stars, see
    /// `ThumbnailItem.loadView`.
    static let margin = CGSize(width: 12, height: 41)

    /// Two rows always fit. Without that a photo would get smaller again on the last step
    /// of the slider in a wide window, where the tiles have to become low.
    static func size(in area: CGSize, preferred: CGFloat) -> CGSize {
        let columns = max(2, (area.width / max(smallest, preferred)).rounded())
        let width = floor((area.width + 1) / columns) - 1
        let half = floor((area.height + 1) / 2) - 1
        let height = isLargest(preferred, in: area.width) ? half : min(width, half)
        return CGSize(width: max(1, width), height: max(smallest, height))
    }

    /// The pixels a photo needs along its long edge to look sharp in a tile, at two pixels
    /// for each point. Nil if the thumbnail will do. Only a few sizes, so that dragging
    /// the slider does not decode every photo over and over.
    static func pixels(for tile: CGSize) -> Int? {
        let edge = max(tile.width - margin.width, tile.height - margin.height) * 2
        guard edge > CGFloat(PreviewStore.thumbnailPixelSize) * 1.5 else { return nil }
        let full = PreviewStore.standardPixelSize
        return [full / 4, full / 2].first { CGFloat($0) >= edge } ?? full
    }

    // MARK: The slider

    /// Where a tile width stands on the slider, from 0 to 1. Equal ways on the slider
    /// enlarge the photos by equal factors, or a large window would leave the small sizes
    /// next to no room.
    static func position(of preferred: CGFloat, in width: CGFloat) -> Double {
        guard !isLargest(preferred, in: width) else { return 1 }
        return min(1, max(0, log(preferred / smallest) / log(limit(in: width) / smallest)))
    }

    static func preferred(at position: Double, in width: CGFloat) -> CGFloat {
        position >= 1 ? largest : smallest * pow(limit(in: width) / smallest, max(0, position))
    }

    private static func isLargest(_ preferred: CGFloat, in width: CGFloat) -> Bool {
        preferred >= limit(in: width)
    }

    /// The width from which on the grid shows four photos.
    private static func limit(in width: CGFloat) -> CGFloat { max(width / 2, smallest * 1.5) }
}
