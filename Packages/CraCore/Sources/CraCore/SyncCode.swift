import Foundation

/// The sync code: 128 random bits as text a person copies from one Mac to the other, so passwords and history leave a Mac
/// only encrypted. Made by Cra, never chosen, since whoever has the sync folder could try a chosen one as often as they
/// like. The last two characters check the rest, so a slip is caught.
public enum SyncCode {
    public static let byteCount = 16
    /// Crockford's base32: no I, L, O or U.
    private static let digits = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

    /// "XXXX-XXXX-…", seven groups. `check`: a hash of the bytes.
    public static func text(_ bytes: [UInt8], check: ([UInt8]) -> [UInt8]) -> String {
        var out = "", buffer = 0, bits = 0
        for byte in bytes + check(bytes).prefix(1) {
            buffer = (buffer << 8 | Int(byte)) & 0xFFFF
            bits += 8
            while bits >= 5 {
                bits -= 5
                out.append(digits[(buffer >> bits) & 31])
            }
        }
        if bits > 0 { out.append(digits[(buffer << (5 - bits)) & 31]) }
        return stride(from: 0, to: out.count, by: 4).map { String(out.dropFirst($0).prefix(4)) }.joined(separator: "-")
    }

    /// The bytes of a code as typed: any case, with or without dashes and spaces, O for 0 and I or L for 1. nil when it isn't one.
    public static func bytes(_ text: String, check: ([UInt8]) -> [UInt8]) -> [UInt8]? {
        var out: [UInt8] = [], buffer = 0, bits = 0, count = 0
        for character in text.uppercased() where !character.isWhitespace && !"-–—".contains(character) {
            let c: Character = character == "O" ? "0" : character == "I" || character == "L" ? "1" : character
            guard let value = digits.firstIndex(of: c) else { return nil }
            count += 1
            buffer = (buffer << 5 | value) & 0xFFFF
            bits += 5
            if bits >= 8 {
                bits -= 8
                out.append(UInt8((buffer >> bits) & 0xFF))
            }
        }
        guard count == ((byteCount + 1) * 8 + 4) / 5, out.count == byteCount + 1, buffer & ((1 << bits) - 1) == 0 else { return nil }
        let bytes = Array(out.dropLast())
        return check(bytes).first == out.last ? bytes : nil
    }
}
