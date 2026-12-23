import SwiftUI
import Testing

@testable import Folio

/// The switch an alert hangs on while a property of the model is set.
@MainActor @Suite struct AlertBindingTests {
    private final class Model {
        var name: String?
    }

    @Test func closingTheAlertClearsTheValueAndOpeningItSetsNone() {
        let model = Model()
        let isPresent = Binding(get: { model.name }, set: { model.name = $0 }).isPresent()
        #expect(!isPresent.wrappedValue)

        model.name = "Anna"
        #expect(isPresent.wrappedValue)
        isPresent.wrappedValue = true
        #expect(model.name == "Anna")

        isPresent.wrappedValue = false
        #expect(model.name == nil)
        isPresent.wrappedValue = true
        #expect(model.name == nil && !isPresent.wrappedValue)
    }
}
