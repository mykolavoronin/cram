import Foundation

/// An address's path and query as people read them: `uk.wikipedia.org/wiki/%D0%9A%D0%B8%D1%97%D0%B2` reads
/// `uk.wikipedia.org/wiki/Київ`, as Chrome's address bar shows it. Only for text that is shown and searched; what opens,
/// is edited or is copied keeps the address Chromium gave.
///
/// Only letters, their marks and digits outside ASCII are read. An escaped space, slash or `%`, an invisible or
/// direction-changing character, and bytes that aren't UTF-8 stay escaped, so the text can't pass for another address.
public enum ReadableAddress {
    public static func decoded(_ url: String) -> String {
        guard url.utf8.contains(UInt8(ascii: "%")) else { return url }
        let bytes = Array(url.utf8)
        var start = 0
        // The host is IDNDisplay's.
        if let scheme = url.range(of: "://") {
            start = url.utf8.distance(from: url.startIndex, to: scheme.upperBound)
            while start < bytes.count, !"/?#".utf8.contains(bytes[start]) { start += 1 }
        }
        var out = Array(bytes[..<start]), i = start
        while i < bytes.count {
            var run: [UInt8] = [], end = i
            while let byte = escaped(bytes, at: end), byte >= 0x80 { run.append(byte); end += 3 }
            if run.isEmpty {
                out.append(bytes[i])
                i += 1
                continue
            }
            if let text = String(validatingUTF8: run.map { CChar(bitPattern: $0) } + [0]) {
                var at = i, lettersBefore = false
                for scalar in text.unicodeScalars {
                    let width = 3 * String(scalar).utf8.count
                    let mark = isMark(scalar)
                    if mark ? lettersBefore : isLetter(scalar) {
                        out += Array(String(scalar).utf8)
                        lettersBefore = true
                    } else {
                        out += bytes[at..<(at + width)]
                        lettersBefore = false
                    }
                    at += width
                }
            } else {
                out += bytes[i..<end]
            }
            i = end
        }
        return String(decoding: out, as: UTF8.self)
    }

    private static func escaped(_ bytes: [UInt8], at i: Int) -> UInt8? {
        guard i + 2 < bytes.count, bytes[i] == UInt8(ascii: "%"), let high = hex(bytes[i + 1]), let low = hex(bytes[i + 2]) else { return nil }
        return high << 4 | low
    }

    private static func hex(_ byte: UInt8) -> UInt8? {
        switch byte {
        case 0x30...0x39: byte - 0x30
        case 0x41...0x46: byte - 0x41 + 10
        case 0x61...0x66: byte - 0x61 + 10
        default: nil
        }
    }

    private static func isLetter(_ scalar: Unicode.Scalar) -> Bool {
        guard !scalar.properties.isDefaultIgnorableCodePoint else { return false }
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter, .decimalNumber: return true
        default: return false
        }
    }

    private static func isMark(_ scalar: Unicode.Scalar) -> Bool {
        guard !scalar.properties.isDefaultIgnorableCodePoint else { return false }
        switch scalar.properties.generalCategory {
        case .nonspacingMark, .spacingMark: return true
        default: return false
        }
    }
}
