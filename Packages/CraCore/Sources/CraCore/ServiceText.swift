import Foundation

/// Cra's rows in other apps' Services menu (Info.plist NSServices): Search with Cra on any selected text, and Open in Cra
/// where macOS sees a web address in it.
public enum ServiceText {
    /// Selected text as Open in Cra opens it: the first web address in it, nil when there is none. A host with no scheme
    /// (`example.org/a`) counts, as macOS offers the row for one; a mail address or a file doesn't.
    public static func address(in text: String?) -> String? {
        guard let text, let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        // An address is near the start of what macOS offers the row for; a whole selected book isn't read for one.
        let part = String(text.prefix(4096))
        var found: String?
        detector.enumerateMatches(in: part, range: NSRange(part.startIndex..., in: part)) { match, _, stop in
            guard let url = match?.url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
                  url.host?.isEmpty == false else { return }
            found = url.absoluteString
            stop.pointee = true
        }
        return found
    }

    /// Selected text as Search with Cra searches for it: one line, no longer than an address bar takes.
    public static func query(from text: String?) -> String? {
        PasteAndGo.line(text.map { String($0.prefix(2048)) })
    }
}
