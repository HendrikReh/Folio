import Foundation
import ImageIO

/// Makes sure that a HEIC Folio wrote can be opened.
///
/// Once in 70,000 thumbnails macOS's encoder (27.3) reported success and left a file its own
/// decoder cannot read. The picture was fine, and encoding it again helped.
enum HEICFile {
    private static let attempts = 3

    /// Lets `encode` write the HEIC at `url` until the file can be decoded, three times at
    /// most. False if it never could, or as soon as `encode` says that it failed.
    static func write(to url: URL, encode: () -> Bool) -> Bool {
        for _ in 0..<attempts {
            guard encode() else { return false }
            if canBeDecoded(url) { return true }
        }
        return false
    }

    /// ImageIO hands out an image of the right size also for a file it cannot decode, and
    /// drawing that image does nothing. Only the missing pixels tell. What they show does
    /// not matter: a photo may be black, a PNG transparent.
    private static func canBeDecoded(_ url: URL) -> Bool {
        autoreleasepool {
            let options = [kCGImageSourceShouldCache: false] as CFDictionary
            guard let source = CGImageSourceCreateWithURL(url as CFURL, options),
                let image = CGImageSourceCreateImageAtIndex(source, 0, options)
            else { return false }
            return image.dataProvider?.data != nil
        }
    }
}
