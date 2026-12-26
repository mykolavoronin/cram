import Foundation

/// Export All Easels… (Arc for macOS, Oct 2026: "Your Easels are yours to keep"): a zip with a picture of every easel, the
/// pictures on it as files, and a page to look through them in any browser, without Cra.
public enum EaselExport {
    /// The page that shows them, at the folder's top.
    public static let pageName = "index.html"
    /// The longest side of an easel's picture, in the easel's own points (drawn at 2x).
    public static let longestSide: Double = 3000

    public struct Entry: Equatable, Sendable {
        public var id: UUID
        public var title: String
        /// The easel's picture is `<name>.png`; the pictures on it are in the folder `<name>`.
        public var name: String

        public var picture: String { name + ".png" }
    }

    /// The easels as the export names them, in the order given: by title, without what a file name can't hold, and a
    /// number after a title that comes again. Names that differ only in case are the same file on a Mac.
    public static func entries(_ easels: [(id: UUID, title: String)]) -> [Entry] {
        var taken: Set<String> = []
        return easels.map { easel in
            let title = shown(easel.title)
            let base = fileName(title)
            var name = base, n = 2
            while !taken.insert(name.lowercased()).inserted {
                name = "\(base) \(n)"
                n += 1
            }
            return Entry(id: easel.id, title: title, name: name)
        }
    }

    static func shown(_ title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? L10n.tr("Untitled Easel") : trimmed
    }

    /// A title as a file name on any system: no separators or reserved characters, no leading dot, 80 characters at most.
    static func fileName(_ title: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters).union(.newlines)
        let clean = String(title.unicodeScalars.map { bad.contains($0) ? "-" : Character($0) })
        let trimmed = String(clean.prefix(80)).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        // Never the page's own name, nor nothing.
        return trimmed.isEmpty || trimmed.lowercased() == "index" ? "Easel" : trimmed
    }

    /// The page: every easel's picture under its title, each opening at full size. Nothing on it is loaded from the network.
    public static func page(_ entries: [Entry]) -> String {
        let cards = entries.map { e in
            let file = escaped(path(e.picture))
            return "<a href=\"\(file)\"><img src=\"\(file)\" alt=\"\" loading=\"lazy\"><span>\(escaped(e.title))</span></a>"
        }
        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(escaped(L10n.tr("Easels")))</title>
        <style>
        :root { color-scheme: light dark; }
        body { margin: 0; padding: 32px; font: 15px -apple-system, system-ui, sans-serif; }
        main { display: grid; grid-template-columns: repeat(auto-fill, minmax(260px, 1fr)); gap: 24px; }
        a { color: inherit; text-decoration: none; font-weight: 600; }
        img { display: block; box-sizing: border-box; width: 100%; height: 220px; padding: 12px; margin-bottom: 8px; object-fit: contain; background: #f4f4f4; border-radius: 10px; }
        </style>
        </head>
        <body>
        <h1>\(escaped(L10n.tr("Easels")))</h1>
        <main>
        \(cards.joined(separator: "\n"))
        </main>
        </body>
        </html>

        """
    }

    /// ditto's arguments to zip the folder, without the Mac's own attributes: anywhere but a Mac each would unzip as a
    /// "._" file beside its picture.
    public static func zipArguments(folder: URL, to zip: URL) -> [String] {
        ["-c", "-k", "--norsrc", "--noextattr", "--keepParent", folder.path, zip.path]
    }

    /// A file's name as a relative link: "#", "%" and "?" in a title are part of the name.
    private static func path(_ name: String) -> String {
        "./" + (name.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~"))) ?? name)
    }

    private static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
}
