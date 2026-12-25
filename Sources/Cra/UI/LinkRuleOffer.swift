import AppKit

/// Offers an Air Traffic Control route after a person moves a site's tabs to another space (CraCore LinkRuleSuggestion),
/// in a toast that goes by itself. Its button adds the route, and the next toast's takes it back.
@MainActor
enum LinkRuleOffer {
    private static var offered: Set<LinkRuleSuggestion> = []

    /// Runs `move`, which takes `ids` to the space `sid`, and offers the rule once they are there. An incognito or a
    /// Blank Window's space gets none: it goes with its window.
    static func moving(_ ids: [UUID], toSpace sid: UUID, in store: SidebarStore, over window: NSWindow?, move: @MainActor () -> Void) {
        let leaving = store.isStandalone(space: sid) ? [] : ids.filter { !store.isInSpace($0, sid) && !store.isIncognito(item: $0) }
        let urls = leaving.flatMap { id in store.item(id)?.isTab == true ? [id] : store.tabs(under: id).map(\.id) }
            .compactMap { store.item($0)?.tab?.url }
        move()
        guard !leaving.isEmpty, leaving.allSatisfy({ store.isInSpace($0, sid) }), let space = store.space(sid)?.title,
              let rule = LinkRuleSuggestion.offer(moved: urls, to: sid, settings: store.settings, offered: offered) else { return }
        offered.insert(rule)
        CraLog.note("link rule offered: \(rule.host) in \(space)")
        toast(L10n.tr("Always open \(rule.host) in \(space)?"), button: L10n.tr("Always"), over: window) {
            let route = rule.route
            store.settings.linkRoutes.append(route)
            CraLog.note("link rule added: \(rule.host) in \(space)")
            toast(L10n.tr("\(rule.host) opens in \(space) from now on"), button: L10n.tr("Undo"), over: window) {
                store.settings.linkRoutes.removeAll { $0.id == route.id }
                CraLog.note("link rule taken back: \(rule.host)")
                toast(L10n.tr("Link Rule Removed"), over: window)
            }
        }
    }

    private static func toast(_ text: String, button: String? = nil, over window: NSWindow?, run: @escaping () -> Void = {}) {
        guard let app = NSApp.delegate as? AppDelegate else { return }
        (app.mainWindows.first { $0.window === window } ?? app.main)?
            .showToast(text, action: button.map { ShinyToast.Action(title: $0, run: run) })
    }
}
