import AppKit
import FolioCatalog

/// Something the user asks for with a key, a click or a menu item. The grid and the
/// loupe translate their events into commands and `AppModel.perform` carries them out.
enum PhotoCommand: Equatable {
    case rate(Int)
    case flag(PhotoFlag)
    case showLoupe
    case showGrid
    case next
    case previous
    /// Takes the photos out of the manual collection that is showing.
    case removeFromCollection
    /// Opens the keyword sheet for the photos.
    case editKeywords

    /// The keys that mean the same in the grid and in the loupe: 0 to 5 set the stars,
    /// P picks, X rejects, U removes the flag, K opens the keywords, and the delete key
    /// takes photos out of the collection that is showing.
    ///
    /// These are handled in the views' `keyDown` and are deliberately not menu key
    /// equivalents. A menu would catch them first and swallow digits typed into the
    /// search field.
    static func keyCommand(for event: NSEvent) -> PhotoCommand? {
        guard event.hasNoCommandModifiers else { return nil }
        // Delete and forward delete.
        if event.keyCode == 51 || event.keyCode == 117 { return .removeFromCollection }
        guard let key = event.charactersIgnoringModifiers?.lowercased() else { return nil }
        switch key {
        case "0", "1", "2", "3", "4", "5": return Int(key).map(PhotoCommand.rate)
        case "p": return .flag(.picked)
        case "x": return .flag(.rejected)
        case "u": return .flag(.unflagged)
        case "k": return .editKeywords
        default: return nil
        }
    }
}

extension NSEvent {
    /// True for plain keys and Shift. Arrow keys carry `.numericPad` and `.function`,
    /// which do not count.
    var hasNoCommandModifiers: Bool {
        modifierFlags.intersection([.command, .control, .option]).isEmpty
    }
}

/// CGImage is immutable, so handing it across threads is safe.
struct DecodedImage: @unchecked Sendable {
    let image: CGImage
}
