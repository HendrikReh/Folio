import Foundation

/// The JPEG a camera puts into a RAW next to the RAW data. For a DNG see `DNGInput`.
package enum EmbeddedPicture {
    /// True if the RAW at `url`, whose picture has a long edge of `longEdge`, embeds a JPEG of
    /// that size. ImageIO shows such a JPEG instead of decoding the RAW data, which takes a
    /// fraction of the time. Only known for CR2: false for all others.
    package static func isFullSize(in url: URL, longEdge: Int) -> Bool {
        // The first directory of a CR2 describes its JPEG, that of other RAWs maybe the RAW data.
        guard url.pathExtension.lowercased() == "cr2", longEdge > 0,
            let data = try? Data(contentsOf: url, options: .alwaysMapped), let reader = TIFFReader(data),
            let picture = reader.directory(at: reader.firstDirectoryOffset, selecting: [256, 257], byteLimit: 64),
            let width = picture[256]?.integers.first, let height = picture[257]?.integers.first
        else { return false }
        return max(width, height) * 10 > longEdge * 9
    }
}
