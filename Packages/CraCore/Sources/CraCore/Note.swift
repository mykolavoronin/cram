import Foundation

/// A note (not in Arc any more, whose Notes ended with 1.172; after Dia's): a page of text in a tab or a split pane.
/// Each is one Markdown file, `Notes/<id>.md` in the data folder, so any editor can read it; the sidebar row only
/// points at it.
public enum Note {
    /// The address a note's tab holds: `note://<id>`. The page area shows the note there.
    public static let scheme = "note"
    public static let folderName = "Notes"
    /// The SF Symbol its row shows where a page's has its icon.
    public static let symbol = "note.text"

    public static func url(_ id: UUID) -> String { "\(scheme)://\(id.uuidString)" }

    public static func id(fromURL url: String) -> UUID? {
        guard url.hasPrefix("\(scheme)://") else { return nil }
        return UUID(uuidString: String(url.dropFirst(scheme.count + 3)))
    }

    public static func fileName(_ id: UUID) -> String { "\(id.uuidString).md" }

    /// The note a file in `Notes` holds; nil for anything else someone put there.
    public static func id(fromFileName name: String) -> UUID? {
        guard name.hasSuffix(".md") else { return nil }
        return UUID(uuidString: String(name.dropLast(3)))
    }

    /// The most characters of a note's first line its row shows.
    public static let titleLimit = 80

    /// A note is named by its first line with words in it, without its Markdown marks.
    public static func title(of markdown: String) -> String {
        for line in markdown.split(whereSeparator: \.isNewline) {
            // A table gives its first filled row's words.
            let isRow = NoteTable.bars(of: String(line)) != nil
            if isRow, NoteTable.isRule(String(line)) { continue }
            let words = isRow ? line.split { $0 == "|" || $0 == " " }.joined(separator: " ") : String(line)
            var text = Substring(words).drop { " \t#>".contains($0) }
            for mark in ["- [ ]", "- [x]", "- [X]", "- ", "* ", "+ "] where text.hasPrefix(mark) {
                text = text.dropFirst(mark.count)
                break
            }
            let plain = text.filter { !"*`".contains($0) }.trimmingCharacters(in: .whitespaces)
            if !plain.isEmpty { return String(plain.prefix(titleLimit)) }
        }
        return L10n.tr("Untitled Note")
    }
}

/// A note's page, in points: a column of text on paper with a faint grid of dots.
public enum NoteLook {
    public static let columnWidth: Double = 640, sideInset: Double = 28, topInset: Double = 60, bottomInset: Double = 80
    public static let title: Double = 20, headings: [Double] = [18, 16, 14], body: Double = 14
    public static let lineSpacing: Double = 5, paragraphSpacing: Double = 4, headingSpacing: Double = 12
    public static let dotPitch: Double = 24, dotSize: Double = 1.5, dotAlpha: Double = 0.12
    public static let box: Double = 16
    /// Between edits and the file being written.
    public static let saveDelay: Double = 0.4
    /// The paper, as the toolbar above it takes it too.
    public static func paper(dark: Bool) -> String { dark ? "#1E1E1E" : "#FFFFFF" }

    /// A heading's size: the note's first line is its title.
    public static func heading(_ level: Int) -> Double { headings[min(max(level, 1), headings.count) - 1] }

    /// The text column's inset from each side in a page `width` wide.
    public static func inset(width: Double) -> Double { max(sideInset, (width - columnWidth) / 2) }
}
