import Foundation

/// The Air Traffic Control route Cra offers after a person moves a site's tabs to another space, after Dia's Link Rules,
/// which it suggests as tabs move between Profiles. Arc only had the routes, made by hand in Settings.
public struct LinkRuleSuggestion: Hashable, Sendable {
    public let host: String
    public let space: UUID

    /// A longer host is left out: the offer is one line in a toast.
    static let longestHost = 40

    /// The rule to offer once `urls`, the pages that moved, are in `space`; nil for nothing to offer. Every page has to be
    /// on one host, and no route may match any of them yet, whatever it says: the person has decided about that site.
    /// Hosts on this Mac or its network (localhost, .local, an address in numbers) make no rule. `offered`: what was
    /// offered since launch, as each is offered once.
    public static func offer(moved urls: [String], to space: UUID, settings: AppSettings,
                             offered: Set<LinkRuleSuggestion>) -> LinkRuleSuggestion? {
        guard settings.suggestLinkRules, let first = urls.first,
              let host = LinkRedirectRouting.normalizedHost(of: first), host.count <= longestHost, isPublic(host),
              urls.allSatisfy({ LinkRedirectRouting.normalizedHost(of: $0) == host }),
              !urls.contains(where: { url in settings.linkRoutes.contains { $0.matches(url) } }) else { return nil }
        let rule = LinkRuleSuggestion(host: host, space: space)
        return offered.contains(rule) ? nil : rule
    }

    /// The route accepting it adds, after the ones there are.
    public var route: LinkRoute { LinkRoute(match: .host, text: host, destination: .space(space)) }

    static func isPublic(_ host: String) -> Bool {
        guard host.contains("."), !host.contains(":"), !host.allSatisfy({ $0.isNumber || $0 == "." }) else { return false }
        return ![".local", ".localhost", ".test", ".internal"].contains { host.hasSuffix($0) }
    }

    init(host: String, space: UUID) {
        self.host = host
        self.space = space
    }
}
