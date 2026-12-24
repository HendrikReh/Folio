import AppKit
import FolioCatalog
import FolioCore

/// Something the user asks for with a key, a click or a menu item. The grid and the
/// loupe translate their events into commands and `AppModel.perform` carries them out.
indirect enum PhotoCommand: Equatable {
    case rate(Int)
    case flag(PhotoFlag)
    case colorLabel(PhotoColor)
    case showLoupe
    case showGrid
    case next
    case previous
    /// Carries out the command and goes on to the next photo.
    case andNext(PhotoCommand)
    /// Takes the photos out of the manual collection that is showing.
    case removeFromCollection
    /// Opens the keyword sheet for the photos.
    case editKeywords
    /// Opens the sheet for title and description.
    case editCaption
    /// Shows every stack as one photo, or all of its photos.
    case toggleStacks
    /// Puts the selected photos into one stack.
    case stack
    /// Dissolves the stacks of the photos.
    case unstack
    /// Opens the develop view on the photo.
    case showDevelop
    case zoom(PhotoZoom)
    case rotate(DevelopSettings.QuarterTurn)
    /// Copies the develop settings of the photo.
    case copySettings
    /// Gives the photos the copied develop settings.
    case pasteSettings
    /// Sets the photos back to how they came.
    case resetSettings
    /// Shows the photos on a map.
    case showMap
    /// Shows the photos that look like the photo.
    case showSimilar
    /// Lists the keyboard shortcuts.
    case showShortcuts

    /// The keys that mean the same in the grid and in the loupe: 0 to 5 set the stars,
    /// P picks, X rejects, U removes the flag, K opens the keywords, T title and
    /// description, S opens and closes the stacks, D opens the develop view, M the map,
    /// ? lists the shortcuts, and the delete key takes photos out of the collection that
    /// is showing.
    ///
    /// These are handled in the views' `keyDown` and are deliberately not menu key
    /// equivalents. A menu would catch them first and swallow digits typed into the
    /// search field.
    ///
    /// After a key that rates or flags, the next photo follows if the user wants that
    /// always (`autoAdvanceKey`) or has Caps Lock on, as in Lightroom.
    static func keyCommand(
        for event: NSEvent, autoAdvance: Bool = UserDefaults.standard.bool(forKey: autoAdvanceKey)
    ) -> PhotoCommand? {
        guard let command = plainKeyCommand(for: event) else { return nil }
        switch command {
        case .rate, .flag:
            return autoAdvance || event.modifierFlags.contains(.capsLock) ? .andNext(command) : command
        default: return command
        }
    }

    static let autoAdvanceKey = "autoAdvance"

    private static func plainKeyCommand(for event: NSEvent) -> PhotoCommand? {
        guard event.hasNoCommandModifiers else { return nil }
        if event.key == .delete || event.key == .forwardDelete { return .removeFromCollection }
        guard let key = event.charactersIgnoringModifiers?.lowercased() else { return nil }
        switch key {
        case "0", "1", "2", "3", "4", "5": return Int(key).map(PhotoCommand.rate)
        case "+", "=": return .zoom(.zoomIn)
        case "-": return .zoom(.out)
        case "p": return .flag(.picked)
        case "x": return .flag(.rejected)
        case "u": return .flag(.unflagged)
        case "k": return .editKeywords
        case "t": return .editCaption
        case "s": return .toggleStacks
        case "d": return .showDevelop
        case "m": return .showMap
        case "?": return .showShortcuts
        default: return nil
        }
    }

    /// What the arrows and Escape do wherever one photo fills the window.
    static func browsing(for event: NSEvent) -> PhotoCommand? {
        switch event.key {
        case .leftArrow, .upArrow: .previous
        case .rightArrow, .downArrow: .next
        case .escape: .showGrid
        default: nil
        }
    }
}

extension NSEvent {
    /// Keys told apart by their place on the keyboard, whatever they type.
    enum Key: UInt16 {
        case rightBracket = 30
        case leftBracket = 33
        case `return` = 36
        case space = 49
        case delete = 51
        case escape = 53
        /// Return on the number pad.
        case enter = 76
        case forwardDelete = 117
        case leftArrow = 123
        case rightArrow = 124
        case downArrow = 125
        case upArrow = 126
    }

    var key: Key? { Key(rawValue: keyCode) }

    /// True for plain keys and Shift. Arrow keys carry `.numericPad` and `.function`,
    /// which do not count.
    var hasNoCommandModifiers: Bool {
        modifierFlags.intersection([.command, .control, .option]).isEmpty
    }
}
