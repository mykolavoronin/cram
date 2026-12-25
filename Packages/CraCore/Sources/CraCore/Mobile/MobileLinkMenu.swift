import CoreGraphics
import Foundation

/// The menu a long press on a link opens. Arc Search's help centre ("How Do I Open Links in New
/// Tabs Using Arc Search?") names two of its rows: "Open in New Tab", and on iOS only "Open in
/// Background Tab", which leaves the page on screen and puts the link's tab in the tab row for
/// later (#572). The rest is from a screenshot of Arc Search's menu (#2269): a glass panel headed
/// by the link's address, then Open Link, Open in New Tab, Open in Background Tab, Copy Link and
/// Share Link, each with its symbol on the left, and the page left sharp behind it. "Open in
/// Incognito" is Victor's addition, in the word the search field uses for the mode, after the
/// background tab.
public enum MobileLinkMenu {
    public enum Item: String, CaseIterable {
        case open, openInNewTab, openInBackgroundTab, openInIncognito, copyLink, share

        public var title: String {
            switch self {
            case .open: return L10n.tr("Open Link")
            case .openInNewTab: return L10n.tr("Open in New Tab")
            case .openInBackgroundTab: return L10n.tr("Open in Background Tab")
            case .openInIncognito: return L10n.tr("Open in Incognito")
            case .copyLink: return L10n.tr("Copy Link")
            case .share: return L10n.tr("Share Link")
            }
        }

        /// The SF Symbol left of the title: Arc Search's compass, tab plus, tab with a plus
        /// badge, chain and paper plane (#2269); Cra's eyes for incognito, as the search field's.
        public var symbol: String {
            switch self {
            case .open: return "safari"
            case .openInNewTab: return "plus.square.on.square"
            case .openInBackgroundTab: return "square.badge.plus"
            case .openInIncognito: return "eyes"
            case .copyLink: return "link"
            case .share: return "paperplane"
            }
        }
    }

    /// The rows for a link on a page. On an incognito page every tab a link opens is incognito
    /// already, so "Open in Incognito" is left out; its background tab waits in the private
    /// session (`MobileTabsDocument.addInBackground`).
    public static func items(incognito: Bool) -> [Item] {
        Item.allCases.filter { $0 != .openInIncognito || !incognito }
    }

    /// The menu's header: the link's address as Arc Search writes it, without its scheme, a
    /// leading "www." or a lone trailing slash (`iana.org/help/example-domains`). An address
    /// that isn't a web one (data:, mailto:) is shown whole.
    public static func header(for address: String) -> String {
        guard let components = URLComponents(string: address),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var host = components.host, !host.isEmpty else { return address }
        if host.lowercased().hasPrefix("www.") { host.removeFirst(4) }
        if let port = components.port { host += ":\(port)" }
        var path = components.percentEncodedPath
        if path == "/" { path = "" }
        let query = components.percentEncodedQuery.map { "?" + $0 } ?? ""
        let fragment = components.percentEncodedFragment.map { "#" + $0 } ?? ""
        return host + path + query + fragment
    }

    // MARK: The website preview (Arc Search 1.16: "Long-pressing a link shows a website preview in the popup menu")

    /// Whether the menu shows the page the link goes to. Showing it loads it, so only a web page does, and App Settings ▸
    /// Link Previews turns it off. `isDownload` is a link the page marks as one.
    public static func previews(address: String, enabled: Bool, isDownload: Bool = false) -> Bool {
        guard enabled, !isDownload, let components = URLComponents(string: address), let scheme = components.scheme?.lowercased(),
              scheme == "https" || scheme == "http", components.host?.isEmpty == false else { return false }
        return true
    }

    /// Whether a load inside the preview may go on: the page and its redirects over the web, never another app's address.
    public static func previewLoads(_ address: String) -> Bool {
        let scheme = URL(string: address)?.scheme?.lowercased()
        return scheme == "https" || scheme == "http" || scheme == "about" || scheme == "blob" || scheme == "data"
    }

    /// Arc Search's preview was not seen in any source: this one sits at the panel's top, inset so its corners run with the
    /// panel's, and shows the page as wide as the phone does.
    public static let previewInset: CGFloat = 10
    public static let previewCornerRadius: CGFloat = cornerRadius - previewInset
    public static let previewHeight: CGFloat = 170
    /// Less than this shows nothing of a page: the menu goes without.
    public static let previewLeastHeight: CGFloat = 90
    /// The page is laid out this wide and drawn smaller.
    public static let previewPageWidth: CGFloat = 390

    /// The preview's height with a menu `menuHeight` tall under it in `safe`: whole where it fits, shorter on a short screen,
    /// and 0 where that would leave too little (a phone on its side, or the largest text), so no row is pushed off screen.
    public static func previewHeight(menuHeight: CGFloat, safe: CGRect) -> CGFloat {
        let room = safe.height - 2 * screenMargin - menuHeight - previewInset
        let height = min(previewHeight, room)
        return height >= previewLeastHeight ? height : 0
    }

    // MARK: Layout, measured on the screenshot (924 px across a 402 pt phone, 2.3 px a point)

    /// The panel's width and the radius of its corners.
    public static let width: CGFloat = 256
    public static let cornerRadius: CGFloat = 34
    /// The header's inset from the panel's left and top edges, and the gap under it.
    public static let headerInset = CGPoint(x: 28, y: 20)
    public static let headerGap: CGFloat = 12
    /// A row: at least 44 pt tall, the symbol centred 40 pt in, the title starting at 66 pt.
    public static let rowHeight: CGFloat = 44
    public static let symbolCenterX: CGFloat = 40
    public static let titleX: CGFloat = 66
    /// Below the last row.
    public static let bottomInset: CGFloat = 8
    /// The space kept between the panel and the screen's safe edges, and between it and the link.
    public static let screenMargin: CGFloat = 12
    public static let linkGap: CGFloat = 8

    /// Where the panel of `size` goes for a link at `link` (the press point when the link's own
    /// box wasn't found) inside `safe`, the window's safe area: under the link when it fits there,
    /// else over it, else as low as fits on screen, so it covers the page rather than leaving it;
    /// across, centred on the link and kept on screen.
    public static func frame(size: CGSize, link: CGRect, safe: CGRect) -> CGRect {
        let bounds = safe.insetBy(dx: screenMargin, dy: screenMargin)
        let below = link.maxY + linkGap
        let above = link.minY - linkGap - size.height
        let y: CGFloat
        if below + size.height <= bounds.maxY {
            y = below
        } else if above >= bounds.minY {
            y = above
        } else {
            y = max(bounds.minY, bounds.maxY - size.height)
        }
        let x = min(max(link.midX - size.width / 2, bounds.minX), max(bounds.minX, bounds.maxX - size.width))
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }
}

/// Editing the page's address (#572): a tap on the address in the page menu opens the search
/// sheet with it, and what is typed then loads in the same tab. + still opens a new one.
public enum MobileAddressEdit {
    public enum Target: Equatable { case newTab, currentTab }

    /// What the field holds: the page's address, or the tab's while it hasn't loaded, or a
    /// Browse for Me page's question (it has no address of its own).
    public static func text(tabAddress: String, pageAddress: String?) -> String {
        if let request = MobileBrowseForMe.request(fromTabAddress: tabAddress) { return request.searchQuery }
        if let pageAddress, !pageAddress.isEmpty, pageAddress != "about:blank" { return pageAddress }
        return tabAddress == "about:blank" ? "" : tabAddress
    }

    /// Where a search from the sheet goes. A sheet switched to the other side of incognito than
    /// the tab it edits can't load there (a tab's private data store is fixed): a new tab.
    public static func target(editing: Bool, tabIsIncognito: Bool, sheetIsIncognito: Bool) -> Target {
        editing && tabIsIncognito == sheetIsIncognito ? .currentTab : .newTab
    }
}
