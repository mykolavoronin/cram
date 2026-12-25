import Foundation

/// The name the app shows for itself. The code, its text and its translations keep saying "Cra", so a merge from Cra
/// changes no text and needs no new translation; Cram's Info.plist names the product (`CraProductName`, written by
/// scripts/stamp-identity.py), and `L10n` puts that name in place of the word as the text is looked up.
/// Without the key (tests, scripts/dev.sh, the iPhone app) it stays "Cra".
public enum ProductName {
    /// The name in the source and the translations.
    public static let original = "Cra"

    /// The name this app goes by.
    public static let current = (Bundle.main.object(forInfoDictionaryKey: "CraProductName") as? String)
        .flatMap { $0.isEmpty ? nil : $0 } ?? original

    /// Whether this app is Cra itself, and not an app made from it.
    public static let isOriginal = current == original

    /// The texts about Cra itself, which keep its name in an app made from it: links to its help, its Discord, its
    /// repository and its sponsors, and the one line that sends people to Cra's own signed app.
    static let aboutCra: Set<String> = [
        "Cra Help", "Join the Cra Discord…", "Star Cra on GitHub", "Support Cra…", "Sponsor Cra",
        "This copy can’t use the Mac’s passkeys. Cra from crabrowser.app can.",
    ]

    /// `text`, looked up as `key`, under this app's name, unless it's about Cra itself.
    static func apply(_ text: String, key: String, name: String) -> String {
        if key == commandTitle, name != original { return text.replacingOccurrences(of: "cra", with: name.lowercased()) }
        return aboutCra.contains(key) ? text : apply(text, name: name)
    }

    /// Settings ▸ AI ▸ Agents: the one text that names the shell command, "cram" in Cram (MCPCommandLineInstall.commandName).
    static let commandTitle = L10n.key("The cra command")

    /// `text` with the word "Cra" as `name`: "Quit Cra" is "Quit Cram", "Cra.app" is "Cram.app", while "Craft", "CraDev"
    /// and "CRA_DATA_DIR" stay. Turkish joins a suffix to the name's last sound, so the letter that parts two vowels
    /// goes when the name ends in a consonant: "Cra’yı" is "Cram’ı".
    /// Only for the app's own text: never for what a page or a person wrote.
    public static func apply(_ text: String, name: String = current) -> String {
        guard name != original, text.contains(original) else { return text }
        let endsInVowel = name.last.map { "aeıioöuüAEIİOÖUÜ".contains($0) } ?? true
        var out = "", rest = text[...]
        while let found = rest.range(of: original) {
            out += rest[..<found.lowerBound]
            let before = found.lowerBound > text.startIndex ? text[text.index(before: found.lowerBound)] : nil
            rest = text[found.upperBound...]
            guard !(before.map(isWord) ?? false), !(rest.first.map(isWord) ?? false) else { out += original; continue }
            out += name
            guard !endsInVowel, let mark = rest.first, "’'".contains(mark) else { continue }
            let suffix = rest.dropFirst()
            guard let buffer = suffix.first, let after = suffix.dropFirst().first else { continue }
            if "yns".contains(buffer), "aeıiuü".contains(after) || (buffer == "y" && "ls".contains(after)) {
                out.append(mark)
                rest = suffix.dropFirst()
            }
        }
        return out + rest
    }

    private static func isWord(_ c: Character) -> Bool { c == "_" || (c.isASCII && (c.isLetter || c.isNumber)) }
}
