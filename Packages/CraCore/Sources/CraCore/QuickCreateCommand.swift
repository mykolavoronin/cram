import Foundation

/// Arc's "New …" commands for other apps in the command bar (Arc for macOS, 2022): a meeting, an issue, a board or a repl of
/// your own, made on the app's `.new` address in a new tab. The document has a setting of its own (NewDocumentApp).
public enum QuickCreateCommand: String, CaseIterable, Identifiable, Sendable {
    case googleMeet, linearIssue, figJamFile, repl

    /// The command's id: its use count in the bar, and what the bar runs.
    public var id: String { Self.prefix + rawValue }
    private static let prefix = "quickCreate."

    public init?(id: String) {
        guard id.hasPrefix(Self.prefix) else { return nil }
        self.init(rawValue: String(id.dropFirst(Self.prefix.count)))
    }

    /// The command bar's command: "New Google Meet".
    public var name: String {
        switch self {
        case .googleMeet: L10n.tr("New Google Meet")
        case .linearIssue: L10n.tr("New Linear Issue")
        case .figJamFile: L10n.tr("New FigJam File")
        case .repl: L10n.tr("New Repl")
        }
    }

    /// The address the command opens in a new tab.
    public var url: String {
        switch self {
        case .googleMeet: "https://meet.new"
        case .linearIssue: "https://linear.new"
        case .figJamFile: "https://figjam.new"
        case .repl: "https://repl.new"
        }
    }

    /// Other words that find the command in the bar (its name's words already do).
    public var triggers: [String] {
        switch self {
        case .googleMeet: ["new meeting", "video call"]
        case .linearIssue: ["new issue", "new ticket", "new bug"]
        case .figJamFile: ["new whiteboard", "whiteboard"]
        case .repl: ["replit"]
        }
    }

    /// SF Symbol of its row.
    public var symbol: String {
        switch self {
        case .googleMeet: "video.badge.plus"
        case .linearIssue: "checkmark.circle"
        case .figJamFile: "scribble.variable"
        case .repl: "chevron.left.forwardslash.chevron.right"
        }
    }

    /// The commands the bar offers for what is typed. They wait for a word of their own: while only "new" is typed Cra's
    /// New Tab, New Folder and New Window keep the rows. None in an incognito window, which isn't signed in to make
    /// anything.
    public static func offered(typed: String, incognito: Bool) -> [QuickCreateCommand] {
        let q = typed.lowercased().trimmingCharacters(in: .whitespaces)
        return incognito || q.count < 2 || "new".hasPrefix(q) ? [] : allCases
    }

    /// Taken off a command's score, so of two commands the typed text starts, Cra's own comes first: New Folder on "new f",
    /// New Little Window on "new l".
    public static let behindOwnCommands: Double = 5
}
