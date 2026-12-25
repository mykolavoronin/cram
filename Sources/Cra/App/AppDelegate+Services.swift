import AppKit

/// Search with Cra and Open in Cra in other apps' Services menu (Info.plist NSServices, ServiceText). macOS starts Cra
/// when it isn't running and sends the text once `NSApp.servicesProvider` is set, at the end of the launch.
extension AppDelegate {
    @objc func searchWithCra(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        guard let query = ServiceText.query(from: pasteboard.string(forType: .string)) else {
            error.pointee = L10n.tr("There is no text to search for.") as NSString
            return
        }
        CraLog.note("service: search")
        // Never in an incognito window, as a link from another app doesn't open there.
        let window = useNormalWindow()
        store.createTab(url: window.commandBar.engine.searchURL(query), window: window.windowID, fresh: true)
        window.showWindow(nil)
        if !HitchMonitor.background { NSApp.activate(ignoringOtherApps: true) }
    }

    @objc func openInCra(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        guard let address = ServiceText.address(in: pasteboard.string(forType: .string)) else {
            error.pointee = L10n.tr("There is no web address in the selection.") as NSString
            return
        }
        CraLog.note("service: open")
        // As a link clicked in that app: Air Traffic Control picks where.
        openExternalURL(address)
    }
}
