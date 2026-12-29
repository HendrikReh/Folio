import FolioCore
import Foundation

/// How an import names its copies: free text with placeholders, `{date}_Island_{seq}`.
public struct NamePattern: Codable, Sendable, Equatable {
    /// The same names as in an export, see `ExportOptions.nameTemplate`.
    public enum Placeholder: String, Sendable, CaseIterable {
        case name, date, time
        case number = "seq"

        public var token: String { "{\(rawValue)}" }
    }

    public static let starts = 0...999_999
    public static let digitCounts = 1...6

    public var text: String
    /// The first running number.
    public var start: Int { didSet { start = start.clamped(to: Self.starts) } }
    /// Numbers with fewer digits get zeros in front.
    public var digits: Int { didSet { digits = digits.clamped(to: Self.digitCounts) } }

    public init(_ text: String = "{date}_{name}", start: Int = 1, digits: Int = 4) {
        self.text = text
        self.start = start.clamped(to: Self.starts)
        self.digits = digits.clamped(to: Self.digitCounts)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let standard = NamePattern()
        self.init(
            try c.decodeIfPresent(String.self, forKey: .text) ?? standard.text,
            start: try c.decodeIfPresent(Int.self, forKey: .start) ?? standard.start,
            digits: try c.decodeIfPresent(Int.self, forKey: .digits) ?? standard.digits)
    }

    public var isNumbered: Bool { text.contains(Placeholder.number.token) }

    /// True if the copies are called like their sources.
    var keepsNames: Bool { ["", Placeholder.name.token].contains(text.trimmingCharacters(in: .whitespaces)) }

    /// Why the pattern cannot be used: a placeholder that does not exist would end up in every
    /// name.
    public var problem: String? {
        var unknown: [String] = []
        _ = NameTemplate.fill(text) { name in
            if Placeholder(rawValue: name) == nil { unknown.append("{\(name)}") }
            return nil
        }
        guard let first = unknown.first else { return nil }
        let known = Placeholder.allCases.map(\.token).joined(separator: ", ")
        return L10n.text(
            "Unbekannter Platzhalter \(first). Es gibt \(known).", en: "Unknown placeholder \(first). There are \(known).")
    }

    /// What the names of a photo have in common, whatever its number.
    func names(for name: String, day: String, time: String) -> NumberedName {
        // The extension comes from the photo. ".jpg" at the end would be a second one.
        var text = text.trimmingCharacters(in: .whitespaces)
        let end = (text as NSString).pathExtension.lowercased()
        if end == "xmp" || SupportedFormats.all.contains(end) { text = (text as NSString).deletingPathExtension }
        let filled = NameTemplate.clean(
            NameTemplate.fill(text) {
                switch Placeholder(rawValue: $0) {
                case .name: name
                case .date: String(Mark.date.rawValue)
                case .time: String(Mark.time.rawValue)
                case .number: String(Mark.number.rawValue)
                case nil: nil
                }
            })
        let dated = String((filled.isEmpty ? name : filled).flatMap { character in
            switch Mark(rawValue: character) {
            case .date: Array(day)
            case .time: Array(time)
            default: [character]
            }
        })
        return NumberedName(
            pieces: dated.components(separatedBy: String(Mark.number.rawValue)), digits: digits,
            series: series(of: filled))
    }

    /// Stand in for what is filled in last. No file name has these characters.
    private enum Mark: Character {
        case number = "\u{F0000}"
        case date = "\u{F0001}"
        case time = "\u{F0002}"
    }

    /// A regular expression for the names of this pattern on any day: a running number goes on
    /// from one day to the next. The name of the photo is not left open, or "{name}_{seq}"
    /// would take "IMG_4711" for number 4711.
    private func series(of filled: String) -> String {
        var (result, text, hasNumber) = ("^", "", false)
        func literal() -> String { NSRegularExpression.escapedPattern(for: PhotoCopier.key(text)) }
        for character in filled {
            guard let mark = Mark(rawValue: character) else {
                text.append(character)
                continue
            }
            result += literal()
            text = ""
            switch mark {
            case .date: result += #"\d{4}-\d{2}-\d{2}"#
            case .time: result += #"\d{6}"#
            case .number: result += hasNumber ? #"\1"# : #"(\d{\#(digits),9})"#
            }
            if mark == .number { hasNumber = true }
        }
        return result + literal() + "$"
    }
}

/// The names a photo can get: one for every number. Without `{seq}` in the pattern the first is
/// the bare name, and further photos of that name get "-2", "-3".
struct NumberedName: Equatable {
    /// The text around the numbers.
    let pieces: [String]
    let digits: Int
    /// Finds the names of the same pattern among keys, with the number as its first group.
    let series: String
    private let keys: [String]

    init(pieces: [String], digits: Int, series: String) {
        self.pieces = pieces
        self.digits = digits
        self.series = series
        keys = pieces.map(PhotoCopier.key)
    }

    var isNumbered: Bool { pieces.count > 1 }

    func stem(_ number: Int) -> String { Self.join(pieces, number, digits) }

    private static func join(_ pieces: [String], _ number: Int, _ digits: Int) -> String {
        if pieces.count == 1 { return number == 1 ? pieces[0] : "\(pieces[0])-\(number)" }
        let text = String(number)
        return pieces.joined(separator: String(repeating: "0", count: max(0, digits - text.count)) + text)
    }

    /// The highest running number among the names of the pattern, 0 or more. Nil if there is
    /// none.
    func highest(in keys: some Sequence<String>) -> Int? {
        guard isNumbered else { return keys.compactMap(number).max() }
        guard let expression = try? NSRegularExpression(pattern: series) else { return nil }
        return keys.compactMap { key in
            let match = expression.firstMatch(in: key, range: NSRange(key.startIndex..., in: key))
            return match.flatMap { Range($0.range(at: 1), in: key) }.flatMap { Int(key[$0]) }
        }.max()
    }

    /// The number in the name of a file, given as `PhotoCopier.key`. Nil if the name is not one
    /// of these.
    func number(in key: String) -> Int? {
        guard key.hasPrefix(keys[0]) else { return nil }
        var rest = key.dropFirst(keys[0].count)
        if keys.count == 1 {
            if rest.isEmpty { return 1 }
            guard rest.first == "-" else { return nil }
            rest = rest.dropFirst()
        } else if keys.count == 2 {
            guard rest.hasSuffix(keys[1]) else { return nil }
            rest = rest.dropLast(keys[1].count)
        }
        let number = rest.prefix { $0.isASCII && $0.isNumber }
        guard number.count <= 9, let value = Int(number), Self.join(keys, value, digits) == key else { return nil }
        return value
    }
}

/// File names with placeholders in braces, for copies and exports.
enum NameTemplate {
    /// Replaces every `{placeholder}` that `value` knows. What is put in is not looked at again.
    static func fill(_ template: String, _ value: (String) -> String?) -> String {
        var (result, rest) = ("", template[...])
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
            // Of "{{name}" the inner brace counts.
            let start = rest[..<close].lastIndex(of: "{") ?? open
            result += rest[..<start]
            result += value(String(rest[rest.index(after: start)..<close])) ?? String(rest[start...close])
            rest = rest[rest.index(after: close)...]
        }
        return result + rest
    }

    /// Nothing in a name may lead out of the folder or hide the file.
    static func clean(_ name: String) -> String {
        let safe = String(name.map { "/:".contains($0) || $0.isNewline ? "-" : $0 })
        return String(safe.drop { $0 == "." })
    }
}

extension Comparable {
    fileprivate func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
