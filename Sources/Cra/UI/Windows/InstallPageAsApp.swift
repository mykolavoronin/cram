import AppKit
import CraEngine

/// File ▸ Install Page as App… (Discussion #470): the page in front becomes an app of its own, with a window, a Dock
/// icon and a ⌘-Tab entry, on the page's profile. Any site installs, as with Safari's Add to Dock: the engine reads
/// the site's manifest when it has one, and otherwise the page's title and icon. The sheet asks for the name.
@MainActor
extension PageCommands {
    static func installApp(_ host: PageCommandHost) {
        guard let b = host.commandBrowser, let window = host.commandWindow, let page = host.commandPage else { return }
        guard page.url.hasPrefix("http://") || page.url.hasPrefix("https://") else {
            host.showCommandToast(L10n.tr("Only a Website Installs as an App"), action: nil)
            return
        }
        b.prepareAppInstall { [weak host, weak window, weak b] info in
            MainActor.assumeIsolated {
                guard let host, let window, let b else { return }
                guard let info else {
                    CraLog.note("install app: the engine can't install \(page.url)")
                    host.showCommandToast(L10n.tr("This Page Can’t Be Installed"), action: nil)
                    return
                }
                let read = info["name"] as? String ?? page.title
                let suggested = WebAppName.suggested(title: read, url: info["startURL"] as? String ?? page.url)
                CraLog.note("install app: \(info["hasManifest"] as? Bool == true ? "manifest" : "no manifest"), name \"\(read)\" → \"\(suggested)\", scope \(info["scope"] as? String ?? "?")")
                ask(name: suggested, icon: (info["icon"] as? Data).flatMap(NSImage.init(data:)), over: window) { name in
                    b.finishAppInstall(named: name) { appID in
                        MainActor.assumeIsolated {
                            guard let name else { return }
                            CraLog.note("install app: \(appID.map { "installed \($0)" } ?? "failed") as \"\(name)\"")
                            host.showCommandToast(appID == nil ? L10n.tr("Couldn’t Install \(name)") : L10n.tr("Installed \(name)"), action: nil)
                            guard let appID else { return }
                            // Opened at once, as Chrome and Safari open a site they just made an app.
                            _ = CraEngineRuntime.launchApp(appID, profilePath: b.profilePath)
                            InstalledApps.shared.reload()
                        }
                    }
                }
            }
        }
    }

    /// The sheet: the app's icon, its name to edit, Install and Cancel. `done` gets the cleaned name, or nil.
    private static func ask(name: String, icon: NSImage?, over window: NSWindow, done: @escaping (String?) -> Void) {
        let dialog = AppDialog(title: L10n.tr("Install Page as App"),
                               message: L10n.tr("It opens in a window of its own, with its own icon in the Dock and in Applications ▸ Cra Apps."),
                               actions: [DialogAction(L10n.tr("Install")), .cancel], input: name, placeholder: L10n.tr("Name"), requiresInput: true,
                               icon: icon.map { .picture($0) } ?? .application)
        dialog.present(over: window) { [weak dialog] response in
            done(response == .alertFirstButtonReturn ? WebAppName.cleaned(dialog?.input ?? "") : nil)
        }
    }
}
