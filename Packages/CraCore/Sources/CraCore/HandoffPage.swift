import Foundation

/// The page Cra offers to the user's other devices through Handoff (GitHub #745): the front window's page, which
/// an iPhone's app switcher shows as a suggestion to open in its browser, as Safari, Chrome and Firefox offer theirs.
/// Only web addresses go (http, https with a host): an iPhone can't open chrome://, cra://, file: or data: pages.
/// An incognito window offers nothing, as Chrome's doesn't.
public enum HandoffPage {
    public static func url(for address: String, offTheRecord: Bool) -> URL? {
        guard !offTheRecord, let url = SerializedURL.parse(address), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", let host = url.host, !host.isEmpty else { return nil }
        return url
    }

    /// The page another device hands to Cra: a browsing activity's web address, nil for anything else.
    public static func received(activityType: String, webpage: URL?) -> URL? {
        guard activityType == NSUserActivityTypeBrowsingWeb, let webpage, let scheme = webpage.scheme?.lowercased(),
              scheme == "http" || scheme == "https", let host = webpage.host, !host.isEmpty else { return nil }
        return webpage
    }

    /// The page's title for the activity, which macOS shows where it lists the page (a Quick Note's Add Link, a
    /// reminder made from it): the tab's own, or the site when it has none.
    public static func title(_ title: String, of url: URL) -> String {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? url.host ?? url.absoluteString : title
    }
}
