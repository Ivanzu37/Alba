import Foundation

/// The words the wallpaper clock shows for one moment: "21:31", "VIERNES", "11 de diciembre".
public struct ClockText: Equatable, Sendable {
    public let time: String
    public let weekday: String
    public let day: String

    public init(date: Date, locale: Locale = .current, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        time = String(format: "%d:%02d", parts.hour ?? 0, parts.minute ?? 0)

        var style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: timeZone)
        weekday = date.formatted(style.weekday(.wide)).uppercased(with: locale)
        style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: timeZone)
        day = date.formatted(style.day().month(.wide))
    }
}

/// Colors are stored in settings as "#RRGGBB".
public enum Hex {
    public static func rgb(_ text: String) -> (red: Double, green: Double, blue: Double)? {
        let digits = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        return (Double(value >> 16 & 0xFF) / 255, Double(value >> 8 & 0xFF) / 255, Double(value & 0xFF) / 255)
    }

    public static func string(red: Double, green: Double, blue: Double) -> String {
        func byte(_ x: Double) -> Int { Int((min(max(x, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(red), byte(green), byte(blue))
    }
}
