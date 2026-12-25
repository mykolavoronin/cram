import Foundation

/// Text as Cra's searches compare it: without case, accents and typographic variants, so what is quick to type finds
/// what a site wrote. "ecole" finds "École", "елка" finds "Ёлка", "п'ять" finds "п’ять", and full-width "ｇｉｔ" from a
/// Japanese or Chinese keyboard finds "Git".
///
/// Only marks a person leaves out go. Foundation's `.diacriticInsensitive` also drops what makes another letter: the
/// vowel signs of Hindi and Thai, and Japanese "が" becomes "か". Ukrainian and Russian "й" and Ukrainian "ї" have keys
/// of their own, so they stay letters too.
public enum SearchFold {
    public static func fold(_ text: String) -> String {
        let lower = text.lowercased()
        // Nearly every title and address: nothing to fold.
        if lower.utf8.allSatisfy({ $0 < 0x80 }) { return lower }
        var out = String.UnicodeScalarView()
        for scalar in lower.decomposedStringWithCanonicalMapping.unicodeScalars {
            switch scalar.value {
            case 0x0306 where out.last == "\u{438}", 0x0308 where out.last == "\u{456}": out.append(scalar)  // й, ї
            // Combining accents, Hebrew points, Arabic short vowels and hamzas, and the line that stretches a word.
            case 0x0300...0x036F, 0x0591...0x05BD, 0x05BF, 0x05C1...0x05C2, 0x05C4...0x05C5, 0x05C7,
                 0x064B...0x065F, 0x0670, 0x0640: continue
            case 0xFF01...0xFF5E: out.append(Unicode.Scalar(scalar.value - 0xFEE0) ?? scalar)
            case 0x3000, 0x00A0, 0x202F: out.append(" ")
            case 0x2018, 0x2019, 0x02BC: out.append("'")
            case 0x0131: out.append("i")   // Turkish ı
            case 0x0142: out.append("l")   // ł
            case 0x00F8: out.append("o")   // ø
            case 0x0111: out.append("d")   // đ
            case 0x00DF: out.append(contentsOf: "ss".unicodeScalars)
            case 0x00E6: out.append(contentsOf: "ae".unicodeScalars)
            case 0x0153: out.append(contentsOf: "oe".unicodeScalars)
            case 0x03C2: out.append("\u{3C3}")  // Greek ς ends a word, σ stands inside one
            default: out.append(scalar)
            }
        }
        return String(out).precomposedStringWithCanonicalMapping
    }

    /// Whether `text` holds what was typed. `needle` is folded already, once for the whole list.
    public static func contains(_ text: String, _ needle: String) -> Bool { fold(text).contains(needle) }
}
