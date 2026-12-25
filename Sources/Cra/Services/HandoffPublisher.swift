import AppKit

/// Handoff from the Mac (GitHub #745): the front window's page is Cra's current NSUserActivity, so an iPhone's app
/// switcher offers to open it, as it does Safari's, Chrome's and Firefox's. Chrome's own sender (HandoffObserver in
/// its AppController) follows Chrome's browser windows, which Cra never shows, so Cra offers the page itself; which
/// pages go is HandoffPage's call. Pages handed to Cra come in through AppDelegate+Handoff (#254).
@MainActor
final class HandoffPublisher {
    struct Page { let address: String; let title: String; let offTheRecord: Bool }
    /// What the activity carries: the page, and its title for macOS's own lists (a Quick Note's Add Link).
    private struct Offer: Equatable { let url: URL; let title: String }

    /// What the iPhone is offered now, nil for nothing; cra://debug?handoff logs it.
    var offered: URL? { current?.url }
    var offeredTitle: String? { current?.title }
    /// Told when the page offered changes (TabContinuity).
    var changed: (@MainActor () -> Void)?
    private var current: Offer?
    private var activity: NSUserActivity?
    private let page: @MainActor () -> Page?

    /// `page`: the front window's page. A main window's selected tab and its address are observed; which window
    /// is key isn't observable, so a window becoming key looks again.
    init(page: @escaping @MainActor () -> Page?) {
        self.page = page
    }

    func start() {
        observeChanges(of: { [weak self] in self?.look() }) { [weak self] offer in self?.offer(offer ?? nil) }
        NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func refresh() { offer(look()) }

    private func look() -> Offer? {
        page().flatMap { page in
            HandoffPage.url(for: page.address, offTheRecord: page.offTheRecord).map { Offer(url: $0, title: HandoffPage.title(page.title, of: $0)) }
        }
    }

    private func offer(_ offer: Offer?) {
        guard offer != current else { return }
        current = offer
        defer { changed?() }
        guard let offer else {
            activity?.invalidate()
            activity = nil
            return
        }
        let activity = self.activity ?? NSUserActivity(activityType: NSUserActivityTypeBrowsingWeb)
        activity.title = offer.title
        activity.webpageURL = offer.url
        activity.becomeCurrent()
        self.activity = activity
    }
}
