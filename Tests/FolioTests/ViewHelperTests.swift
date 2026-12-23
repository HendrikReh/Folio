import AppKit
import SwiftUI
import Testing

@testable import Folio

/// Small helpers several views share.
@MainActor @Suite struct ViewHelperTests {
    /// Mixes and brushes saved by earlier versions lie in the defaults as JSON data.
    @Test func aStoredDictionaryReadsAndWritesPlainJSON() throws {
        let name = "folio-tests-\(UUID().uuidString)"
        let store = try #require(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        store.set(Data(#"{"multiply":40}"#.utf8), forKey: "strengths")

        let strengths = StoredDictionary<Double>("strengths", store: store)
        #expect(strengths.wrappedValue == ["multiply": 40])
        strengths.wrappedValue["screen"] = 70
        strengths.wrappedValue["multiply"] = nil
        let written = try #require(store.data(forKey: "strengths"))
        #expect(try JSONDecoder().decode([String: Double].self, from: written) == ["screen": 70])

        // JSON has no word for infinity: what was stored before stays.
        strengths.wrappedValue["screen"] = .infinity
        #expect(strengths.wrappedValue == ["screen": 70])

        store.set(Data("no JSON".utf8), forKey: "strengths")
        #expect(StoredDictionary<Double>("strengths", store: store).wrappedValue.isEmpty)
    }

    @Test func arrowsAndEscapeBrowseByTheirPlaceOnTheKeyboard() throws {
        func command(_ code: UInt16) throws -> PhotoCommand? {
            let event = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code))
            return PhotoCommand.browsing(for: event)
        }
        for code: UInt16 in [123, 126] { #expect(try command(code) == .previous) }
        for code: UInt16 in [124, 125] { #expect(try command(code) == .next) }
        #expect(try command(53) == .showGrid)
        for code: UInt16 in [36, 49, 51, 76, 117] { #expect(try command(code) == nil) }
    }
}
