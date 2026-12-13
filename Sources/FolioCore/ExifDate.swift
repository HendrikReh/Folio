import Foundation

/// Parses EXIF timestamps such as `2016:08:14 17:32:05`.
///
/// EXIF stores local camera time without a zone. If the camera also wrote an
/// offset (`+02:00`), it is applied; otherwise the given fallback zone is used.
public enum ExifDate {
    public static func parse(
        _ text: String,
        offset: String? = nil,
        fallbackZone: TimeZone = .current
    ) -> Date? {
        let parts = text.split(whereSeparator: { ":- ".contains($0) }).compactMap { Int($0) }
        guard parts.count >= 6, parts[0] > 0 else { return nil }

        var components = DateComponents()
        components.year = parts[0]
        components.month = parts[1]
        components.day = parts[2]
        components.hour = parts[3]
        components.minute = parts[4]
        components.second = parts[5]

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = offset.flatMap(zone(fromOffset:)) ?? fallbackZone
        return calendar.date(from: components)
    }

    static func zone(fromOffset offset: String) -> TimeZone? {
        let sign: Int
        switch offset.first {
        case "+": sign = 1
        case "-": sign = -1
        default: return nil
        }
        let digits = offset.dropFirst().split(separator: ":").compactMap { Int($0) }
        guard digits.count == 2 else { return nil }
        return TimeZone(secondsFromGMT: sign * (digits[0] * 3600 + digits[1] * 60))
    }
}
