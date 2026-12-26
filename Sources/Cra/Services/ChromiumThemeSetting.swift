import AppKit
import CraEngine

/// Gives each loaded Chromium profile the colour of its space (CraCore `ChromiumTheme`), for the dialogs and lists that
/// Chromium draws itself. Written a moment after a space or its colour changes, once, since every open page of the profile
/// hears of it: running through spaces repaints nothing.
@MainActor
enum ChromiumThemeSetting {
    private static var waiting: DispatchWorkItem?
    private static var listening = false

    static func observe(store: SidebarStore) {
        guard !listening else { return }
        listening = true
        observeChanges(of: { [store] in accents(store) }) { [store] _ in
            waiting?.cancel()
            let work = DispatchWorkItem { MainActor.assumeIsolated { apply(store: store) } }
            waiting = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
        }
        ProfileLoads.add { [weak store] _ in if let store { apply(store: store) } }
    }

    static func apply(store: SidebarStore) {
        for (path, hex) in accents(store) {
            let path = path.isEmpty ? nil : path
            guard CraEngineRuntime.loadState(ofProfile: path) == 2, let prefs = ChromiumTheme.preferences(accent: hex) else { continue }
            for (pref, json) in prefs where CraEngineRuntime.preference(pref, forProfile: path) != json {
                CraEngineRuntime.setPreference(pref, json: json, forProfile: path)
            }
        }
    }

    /// Profile folders ("" for Default) and their colours.
    private static func accents(_ store: SidebarStore) -> [String: String] {
        let shown = store.prefs.windows.compactMap(\.focusedSpaceID).filter { !store.isIncognito(space: $0) }
        let all = store.spaceOrder.filter { !store.isIncognito(space: $0) }
        let spaces = ChromiumTheme.spaces(shown: shown, all: all, profile: { store.profileID(space: $0) })
        let dark = SystemAppearance.shared.isDark
        return Dictionary(spaces.compactMap { profile, space in
            store.pageAccent(space: space, systemDark: dark).map { (store.profilePath(profile: profile) ?? "", $0) }
        }, uniquingKeysWith: { a, _ in a })
    }
}
