import Foundation

/// Twofold, Elena's file explorer (Elena, 25 Dec 2026, not in Arc): what Cra asks of it when it is on the Mac. Without it
/// every one of these places keeps using the Finder.
public enum Twofold {
    public static let bundleID = "com.personal.twofold"
    /// Its row in the Services menu, asked by name: it selects the files in a window that shows their folder already.
    public static let showService = "Show in Twofold"
    /// The program inside the app that answers `FileSearch`.
    public static let searchHelper = "Contents/MacOS/twofold-mcp"

    /// A `twofold://show` link takes no more than this, and does nothing at all when one path is past it.
    public static let mostPaths = 200
    public static let mostPathBytes = 1024
    public static let mostLinkBytes = 60_000

    /// The link that selects `paths` in their folder, for when the service is switched off in System Settings. Nil when
    /// Twofold would refuse it, and then the Finder shows them.
    public static func showLink(_ paths: [String]) -> URL? {
        guard !paths.isEmpty, paths.count <= mostPaths, paths.allSatisfy(takes) else { return nil }
        let link = "twofold://show?" + paths.map { "path=" + encoded($0) }.joined(separator: "&")
        guard link.utf8.count <= mostLinkBytes else { return nil }
        return URL(string: link)
    }

    private static func takes(_ path: String) -> Bool {
        path.hasPrefix("/") && path.utf8.count <= mostPathBytes && !path.split(separator: "/").contains("..")
    }

    /// Everything but letters, digits and these is escaped, so a name with & or + in it stays one path.
    private static func encoded(_ path: String) -> String {
        let kept = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~/")
        return path.addingPercentEncoding(withAllowedCharacters: kept) ?? path
    }
}

/// The app that shows a file in its folder: the Finder, or Twofold when it is on the Mac.
public enum FileViewer: Equatable, Sendable {
    case finder, twofold

    /// Its row in a file's menu.
    public var showTitle: String {
        switch self {
        case .finder: L10n.tr("Show in Finder")
        case .twofold: L10n.tr("Show in Twofold")
        }
    }
}
