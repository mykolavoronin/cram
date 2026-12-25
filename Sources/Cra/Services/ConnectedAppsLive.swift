import AppKit

/// The connected apps as Cram runs them (`ConnectedAppsService` holds every decision; docs/connected-apps.md).
extension ConnectedAppsService {
    private static let file = JSONStore<ConnectedApps>("connected-apps.json")
    /// These sites draw their lists long after they load; a chat waits for it.
    private static let timeout: TimeInterval = 25

    static let shared = ConnectedAppsService(file.load(or: { ConnectedApps() }), load: { url, profile, script, isDone in
        guard let store = (NSApp.delegate as? AppDelegate)?.store else { return nil }
        // In the scenarios no site is opened: Spotify is signed out, any other answers.
        if TidyTabsService.fakeModel { return rehearsed(url) }
        // A profile that is gone would load in Default, with someone else's sign-ins.
        guard profile == nil || store.profile(profile) != nil else { return nil }
        return await PageWatchPage.read(url: url, profilePath: store.profilePath(profile: profile), script: script, timeout: timeout, isDone: isDone)
    }, save: { file.save($0, delay: 0) })

    private static func rehearsed(_ url: String) -> String? {
        let answer: [String: Any] = ["url": url, "status": 200, "signedOut": url.contains("spotify"), "text": "Flour comes on Monday", "links": []]
        return (try? JSONSerialization.data(withJSONObject: answer)).flatMap { String(data: $0, encoding: .utf8) }
    }
}

extension AppDelegate {
    func startConnectedApps() {
        store.siteVisited = { url, profile in Task { await ConnectedAppsService.shared.visited(url, profile: profile) } }
    }

    /// The addresses open in `profile`'s normal tabs: which account or company site an app is connected to.
    func openAddresses(profile: UUID?) -> [String] {
        store.allTabs().filter { !store.isIncognito(item: $0.id) && store.container(ofItem: $0.id) == nil && store.profileID(item: $0.id) == profile }
            .compactMap { $0.tab?.url }
    }
}
