import AppKit
import CraEngine

/// Little Windows brought back and put away together (CraCore LittleWindowReuse, LittleWindowDockRow).
extension AppDelegate {
    /// The ones Show All and Hide All act on: not a Peek, which belongs to its tab, nor an empty card, which goes by
    /// itself, nor one in a full screen of its own, which has nothing to hide behind.
    private var loneLittleWindows: [LittleWindowController] {
        littleWindows.filter { !$0.isPeek && !$0.isCard && $0.window?.styleMask.contains(.fullScreen) == false }
    }

    var littleWindowDockRows: [LittleWindowDockRow] {
        let shown = loneLittleWindows.filter { $0.window?.isVisible == true }.count
        return LittleWindowDockRow.rows(shown: shown, hidden: loneLittleWindows.count - shown)
    }

    func hideLittleWindows() {
        let shown = loneLittleWindows.filter { $0.window?.isVisible == true }
        shown.forEach { $0.putAway() }
        CraLog.note("little windows hidden: \(shown.count)")
    }

    /// The hidden and minimized ones come back, the newest with the keyboard.
    func showLittleWindows() {
        let hidden = loneLittleWindows.filter { $0.window?.isVisible == false }
        guard let front = hidden.last else { return }
        let behind = browserWindowsBehind(fromOtherApp: false)
        hidden.dropLast().forEach { $0.comeBackInBackground() }
        front.comeBack(over: behind)
        CraLog.note("little windows shown: \(hidden.count)")
    }

    /// The Little Window that already has `link`, for a click on it in another app; `space`: the one its route names.
    func littleWindow(having link: String, space: UUID?) -> LittleWindowController? {
        let all = loneLittleWindows.filter { !$0.isHandoff }
        let profile = space.map { store.profileID(space: $0) }
        return LittleWindowReuse.pick(link, in: all.map { w in
            let reach = w.window.map { !$0.isVisible || ($0.isOnActiveSpace && !w.debugOnOtherDesktop) } ?? false
            return .init(opened: w.openedURL, shown: w.currentURL, wentOn: w.state.canGoBack,
                         profileFits: profile.map { $0 == w.state.profileID } ?? true, withinReach: reach)
        }).map { all[$0] }
    }

    /// The link's Little Window comes forward as a new one would, and closes back to the app the link is in.
    func bringBack(_ w: LittleWindowController) {
        w.focusReturn = LittleWindowReturn(app: frontmostApps.returnApp(at: store.clock.now))
        w.comeBack(over: browserWindowsBehind(fromOtherApp: true))
        CraLog.note("little window: the link's window comes forward again")
    }

    /// Where the browser windows were, to put back as a Little Window comes forward (#607): for a link, where they were
    /// before Cra came forward for it. They go back at once.
    func browserWindowsBehind(fromOtherApp: Bool) -> BrowserWindowsBehind {
        let before = fromOtherApp ? beforeComingForward?.forLink(at: store.clock.now, craActive: NSApp.isActive)?.stack : nil
        let behind = BrowserWindowsBehind(mainWindows.compactMap(\.window), stack: before ?? StackedWindow.onScreen())
        behind.putBack(clickedIfKey: false)
        return behind
    }
}

extension LittleWindowController {
    /// Hide All Little Windows: off the screen, its page kept as it is.
    func putAway() {
        tooltipTimer?.invalidate()
        hideTooltip()
        closeCapture()
        closePopup()
        if commandBar.isOpen { commandBar.close() }
        window?.orderOut(nil)
    }

    /// Back on screen behind the one that takes the keyboard.
    func comeBackInBackground() {
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        orderFrontInBackground()
    }

    /// Forward with the keyboard, at the size and place it had, without the way it grows in as it opens.
    func comeBack(over behind: BrowserWindowsBehind) {
        guard let window else { return }
        browsersBehind = behind
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        rejoinPage()
        NSApp.activate(ignoringOtherApps: true)
        if hasPage { focusPage() }
        putBrowserWindowsBackOnceShown()
        cameUp()
    }
}
