import SwiftUI

extension Binding {
    /// Whether there is a value, for an alert that shows while a property is set.
    /// Closing the alert clears the property.
    func isPresent<Wrapped: Sendable>() -> Binding<Bool> where Value == Wrapped? {
        Binding<Bool>(get: { wrappedValue != nil }, set: { if !$0 { wrappedValue = nil } })
    }
}
