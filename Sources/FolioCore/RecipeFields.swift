import Foundation
import Synchronization

/// One flag per stored recipe. CodingKeys normally hides unrecognized fields.
/// Check each object while decoding it, without converting unknown numbers,
/// arrays or nulls into a second representation.
final class RecipeFields: Sendable {
    static let key = CodingUserInfoKey(rawValue: "Folio.RecipeFields")!
    private let unknown = Mutex(false)

    var needsOriginal: Bool { unknown.withLock { $0 } }

    func preserve() {
        unknown.withLock { $0 = true }
    }
}

private struct Field: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
}

extension Decoder {
    var recipeFields: RecipeFields? { userInfo[RecipeFields.key] as? RecipeFields }

    func recipeContainer<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
        let values = try container(keyedBy: type)
        if let fields = recipeFields, !fields.needsOriginal {
            let keys = try container(keyedBy: Field.self).allKeys
            if keys.contains(where: { Key(stringValue: $0.stringValue) == nil }) { fields.preserve() }
        }
        return values
    }
}

extension KeyedDecodingContainer {
    /// A future mask kind or blend mode has the same risk as a new key.
    func value<T: Decodable & RawRepresentable>(_ key: Key, default fallback: T) -> T where T.RawValue == String {
        if let value = try? decode(T.self, forKey: key) { return value }
        if (try? decode(String.self, forKey: key)) != nil {
            try? superDecoder(forKey: key).recipeFields?.preserve()
        }
        return fallback
    }
}
