import Foundation

/// Which Chrome extensions also run in Safari's engine, where the streaming services play (docs/protected-media.md,
/// "Extensions"). WebKit runs a second copy of the extension from the same folder, with storage of its own, so a password
/// manager signs in there once more. webkit-extensions.json keeps the person's choices; without one only the extensions
/// known to fill in WebKit run there.
public struct WebKitExtensionChoices: Codable, Equatable, Sendable {
    /// Extension IDs turned on and off by hand.
    public var on: [String]
    public var off: [String]

    public init(on: [String] = [], off: [String] = []) {
        self.on = on
        self.off = off
    }

    private enum CodingKeys: String, CodingKey { case on, off }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        on = try c.decodeIfPresent([String].self, forKey: .on) ?? []
        off = try c.decodeIfPresent([String].self, forKey: .off) ?? []
    }

    /// On without being asked: Bitwarden, whose autofill other WebKit browsers' users confirm. 1Password stays off: nothing
    /// confirms it there, and its popup from Chromium, already signed in, still opens to copy a login.
    public static let builtIn: Set<String> = ["nngceckbapebfimnlniiiahkandclblb"]

    public func runs(_ id: String) -> Bool { on.contains(id) || (Self.builtIn.contains(id) && !off.contains(id)) }

    /// `id` turned on or off; a choice that is the default anyway isn't kept.
    public func choosing(_ runs: Bool, for id: String) -> WebKitExtensionChoices {
        var next = self
        next.on.removeAll { $0 == id }
        next.off.removeAll { $0 == id }
        if runs != Self.builtIn.contains(id) {
            if runs { next.on.append(id) } else { next.off.append(id) }
        }
        return next
    }
}

public enum WebKitExtensionPlan {
    /// An extension as WebKit loads it. Any difference, a new version or other site access, loads it again.
    public struct Item: Equatable, Sendable {
        public let id: String
        public let version: String
        public let folder: String
        /// Site access in Chrome is "On All Sites" (nothing withheld): only then WebKit's copy gets the sites its manifest
        /// asks for. Otherwise it reaches a page when its button is clicked, as in Chrome.
        public let grantsSites: Bool

        public init(id: String, version: String, folder: String, grantsSites: Bool) {
            self.id = id
            self.version = version
            self.folder = folder
            self.grantsSites = grantsSites
        }

        /// `settings`: the extension's entry in Chromium's extensions.settings.
        public static func grantsSites(settings: [String: Any]?) -> Bool {
            (settings?["withholding_permissions"] as? Bool) != true
        }
    }

    /// What to take out of WebKit and what to put in, to go from `loaded` to `wanted`.
    public static func changes(loaded: [Item], wanted: [Item]) -> (unload: [String], load: [Item]) {
        (loaded.filter { !wanted.contains($0) }.map(\.id), wanted.filter { !loaded.contains($0) })
    }

    /// Permissions WebKit's copy never gets. Native messaging reaches apps on the Mac, whose hosts trust the browsers they
    /// know: Cra connects them in Chromium only.
    public static let withheldPermissions: Set<String> = ["nativeMessaging"]

    /// What happens to an address an extension opens from WebKit.
    public enum Opening: Equatable, Sendable {
        /// A page of the extension's own, in a window of its own: only WebKit's copy can show it.
        case ownWindow
        case tab
        case nothing
    }

    /// `used`: the person ran the extension on a WebKit page since launch. Before that a website it opens is its welcome
    /// page, already seen when it was installed in Chromium.
    public static func opening(_ url: URL?, base: URL, used: Bool) -> Opening {
        guard let url, let scheme = url.scheme?.lowercased() else { return .nothing }
        if scheme == base.scheme?.lowercased() { return url.host?.lowercased() == base.host?.lowercased() ? .ownWindow : .nothing }
        return used && (scheme == "https" || scheme == "http") ? .tab : .nothing
    }
}
