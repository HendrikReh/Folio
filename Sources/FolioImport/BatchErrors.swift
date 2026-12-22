import FolioCore

/// What went wrong during a run over many photos: how often, and why the first times.
public struct BatchErrors: Sendable, Equatable {
    /// How many messages are kept. A whole folder can fail for the same reason.
    static let maxMessages = 50

    /// All errors, also those whose message was not kept.
    public private(set) var count = 0
    public private(set) var messages: [String] = []

    public init() {}

    public mutating func add(_ message: String) {
        count += 1
        if messages.count < Self.maxMessages { messages.append(message) }
    }

    /// Adds what another run came to.
    public mutating func add(_ other: BatchErrors) {
        count += other.count
        messages += other.messages.prefix(Self.maxMessages - messages.count)
    }

    /// "3 errors" for a summary, nil if there were none.
    public var text: String? {
        guard count > 0 else { return nil }
        return L10n.text("\(count) Fehler", en: count == 1 ? "1 error" : "\(count) errors")
    }
}

/// The result of a run over many photos in which single photos can fail.
public protocol BatchResult {
    var errors: BatchErrors { get }
}

extension BatchResult {
    /// How many photos failed.
    public var failed: Int { errors.count }
    /// Why, for the first of them.
    public var failures: [String] { errors.messages }
}
