import Foundation

/// File types Folio recognises during import.
public enum SupportedFormats {
    public static let raw: Set<String> = [
        "arw", "cr2", "cr3", "dng", "nef", "orf", "raf", "rw2",
    ]
    public static let raster: Set<String> = [
        "heic", "jpeg", "jpg", "png", "tif", "tiff",
    ]
    public static let all = raw.union(raster)

    public static func isSupported(_ url: URL) -> Bool {
        all.contains(url.pathExtension.lowercased())
    }

    public static func isRaw(_ url: URL) -> Bool {
        raw.contains(url.pathExtension.lowercased())
    }
}
