import Foundation

/// Numbers, sizes and short times in Cra's language. They sat in translated sentences the English way: "4.7/24.0 MB ·
/// 1m 5s" in a French or Ukrainian downloads list, and "26,332 règles". English text stays exactly as Arc writes it.
extension L10n {
    /// A whole number with its thousands apart: "26,332", "26 332" in Ukrainian, "26.332" in Turkish.
    public static func number(_ n: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = locale
        return f.string(from: NSNumber(value: n)) ?? String(n)
    }

    /// One decimal: "4.7", "4,7" in French.
    static func oneDecimal(_ value: Double) -> String { String(format: "%.1f", locale: locale, value) }

    /// `amount` in a size's unit, both written: "24.0 MB", "24,0 Mo". `unit` counts from KB.
    static func size(_ amount: String, unit: Int) -> String {
        switch unit {
        case 0: L10n.tr("\(amount) KB")
        case 1: L10n.tr("\(amount) MB")
        case 2: L10n.tr("\(amount) GB")
        default: L10n.tr("\(amount) TB")
        }
    }

    /// Arc's short times, "12s", "1m 5s", "2h", "3d", with the units of Cra's language: "12 с", "5 хв" in Ukrainian.
    /// Parts that are 0 are left out.
    public static func shortTime(days: Int = 0, hours: Int = 0, minutes: Int = 0, seconds: Int = 0) -> String {
        let parts: [(Int, String, Duration.UnitsFormatStyle.Unit, Int)] = [
            (days, "d", .days, 86400), (hours, "h", .hours, 3600), (minutes, "m", .minutes, 60), (seconds, "s", .seconds, 1),
        ]
        var shown = parts.filter { $0.0 > 0 }
        if shown.isEmpty { shown = [parts[3]] }
        let english = language == "en" || catalog.isPseudo
        return shown.map { count, letter, unit, length in
            english ? "\(count)\(letter)"
                : Duration.seconds(count * length).formatted(.units(allowed: [unit], width: .narrow).locale(locale))
        }.joined(separator: " ")
    }

    /// Names one after another, "Work, Home", with the comma of Cra's language ("、" in Chinese and Japanese).
    public static func list(_ names: some Sequence<String>) -> String { names.joined(separator: L10n.tr(", ")) }
}
