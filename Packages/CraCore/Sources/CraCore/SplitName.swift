import Foundation

/// The name a split without one is offered when it is renamed: what is in it, "Trip + Flights" (not in Arc, which offers
/// "2 Tabs"). The row itself shows the panes until a name is given.
public enum SplitName {
    /// A pane's part of the name, cut at a word.
    static let partLength = 18

    /// From the panes' titles in order: the first two, then how many more. nil when none has a title.
    public static func offered(_ titles: [String]) -> String? {
        let parts = titles.map(part).filter { !$0.isEmpty }
        guard !parts.isEmpty else { return nil }
        let rest = parts.count - 2
        return parts.prefix(2).joined(separator: " + ") + (rest > 0 ? " + \(rest)" : "")
    }

    static func part(_ title: String) -> String {
        let words = title.split(whereSeparator: \.isWhitespace)
        guard var name = words.first.map(String.init) else { return "" }
        for word in words.dropFirst() {
            guard name.count + 1 + word.count <= partLength else { break }
            name += " " + word
        }
        // A cut can end on a dash or a comma, and one long word is cut inside.
        let loose = CharacterSet(charactersIn: "-–—|·•,:;").union(.whitespaces)
        return String(name.prefix(partLength)).trimmingCharacters(in: loose)
    }
}
