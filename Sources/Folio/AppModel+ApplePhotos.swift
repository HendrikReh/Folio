import AppKit
import FolioCore
import FolioImport
import PhotosUI

/// The way to photos in Apple Photos. The tests put their own in its place.
struct PhotoLibraryAccess {
    var isAvailable: Bool
    var request: () async -> Bool
    /// Lets the user choose in a sheet over the window. Returns what identifies the photos.
    var choose: @MainActor (NSWindow?) async -> [String]
    var photos: @Sendable ([String]) -> [LibraryPhoto]

    @MainActor static let applePhotos = PhotoLibraryAccess(
        isAvailable: ApplePhotos.isAvailable, request: ApplePhotos.requestAccess,
        choose: ApplePhotosPicker.choose, photos: ApplePhotos.photos)
}

extension AppModel {
    /// Lets the user choose photos in Apple Photos and shows their originals to be copied.
    @discardableResult
    func chooseFromApplePhotos() -> Task<Void, Never>? {
        guard catalog != nil, !isImporting, !isChoosingFromLibrary, importPreview == nil else { return nil }
        guard photoLibrary.isAvailable else {
            errorMessage = L10n.text(
                "Auf Apple Fotos kann nur Folio als Programm zugreifen, nicht Folio aus „swift run“.",
                en: "Only Folio as an app can access Apple Photos, not Folio from “swift run”.")
            return nil
        }
        isChoosingFromLibrary = true
        // The question for access takes the focus from it.
        let window = NSApp?.mainWindow
        return Task {
            defer { isChoosingFromLibrary = false }
            guard await photoLibrary.request() else {
                errorMessage = L10n.text(
                    "Folio darf nicht auf Apple Fotos zugreifen. Erlaube es in den Systemeinstellungen unter „Datenschutz & Sicherheit“ > „Fotos“.",
                    en: "Folio may not access Apple Photos. Allow it in System Settings under “Privacy & Security” > “Photos”.")
                return
            }
            let chosen = await photoLibrary.choose(window)
            guard !chosen.isEmpty, let catalog else { return }
            importPreview = ImportPreview(library: { [photos = photoLibrary.photos] in photos(chosen) },
                                          count: chosen.count, catalog: catalog)
        }
    }
}

/// Apple's picker for photos. It runs in a process of its own; Folio learns only what was chosen.
@MainActor
private final class ApplePhotosPicker: NSObject, PHPickerViewControllerDelegate {
    private var chosen: [String] = []
    private var close: () -> Void = {}

    static func choose(over window: NSWindow?) async -> [String] {
        guard let window = window ?? NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }) else { return [] }
        // Without the library the results would not say which photos they are.
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .images
        configuration.selectionLimit = 0
        let picker = PHPickerViewController(configuration: configuration)
        let choice = ApplePhotosPicker()
        picker.delegate = choice
        let sheet = NSWindow(contentViewController: picker)
        sheet.styleMask = [.titled, .resizable]
        let room = window.frame.size
        sheet.setContentSize(NSSize(width: min(1100, max(700, room.width - 100)), height: min(800, max(480, room.height - 120))))
        choice.close = { [weak window, weak sheet] in
            if let window, let sheet { window.endSheet(sheet) }
        }
        // The next sheet can only open once this one is gone.
        await window.beginSheet(sheet)
        return choice.chosen
    }

    nonisolated func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        let identifiers = results.compactMap(\.assetIdentifier)
        MainActor.assumeIsolated {
            chosen = identifiers
            close()
        }
    }
}
