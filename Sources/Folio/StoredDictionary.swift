import SwiftUI

/// A small dictionary kept as JSON in the user defaults, such as saved mixes. What
/// cannot be read counts as empty, and what cannot be written leaves the stored one.
@propertyWrapper
struct StoredDictionary<Value: Codable>: DynamicProperty {
    @AppStorage private var data: Data

    init(_ key: String, store: UserDefaults? = nil) {
        _data = AppStorage(wrappedValue: Data(), key, store: store)
    }

    var wrappedValue: [String: Value] {
        get { (try? JSONDecoder().decode([String: Value].self, from: data)) ?? [:] }
        nonmutating set { data = (try? JSONEncoder().encode(newValue)) ?? data }
    }
}
