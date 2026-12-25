import AppKit

/// "Continue with this page from your iPhone?" (TabContinuity) in the app: which page is offered, where the question
/// shows and what Open does.
extension AppDelegate {
    func makeContinuity() -> TabContinuity {
        let sync = composition.sync
        return TabContinuity(clock: composition.clock, deviceID: sync.deviceID,
                             folder: { sync.isEnabled ? sync.folder : nil },
                             isOn: { sync.asksToContinue },
                             page: { [weak self] in
                                 self?.handoffPage().map { .init(address: $0.address, title: $0.title, offTheRecord: $0.offTheRecord) }
                             },
                             canAsk: { [weak self] in
                                 // Never over an incognito window, nor in place of a toast someone is reading.
                                 guard let self, let main = self.main, !main.isStandalone, keyLittleWindow == nil, !main.toastIsShown,
                                       let window = main.window else { return false }
                                 return window.isVisible && !window.isMiniaturized && window.attachedSheet == nil
                             },
                             ask: { [weak self] in self?.askToContinue($0) })
    }

    func startContinuity() {
        handoff.changed = { [weak self] in self?.continuity.pageChanged() }
        observeChanges(for: continuity, of: { [sync = composition.sync] _ in sync.asksToContinue }) { [weak self] continuity, on in
            // The first call only says how the switch was at launch.
            if let self, continuityWasOn != nil, continuityWasOn != on { continuity.turned(on: on) }
            self?.continuityWasOn = on
        }
        continuityMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel]) { [weak self] event in
            self?.continuity.input()
            return event
        }
        continuity.start(active: NSApp.isActive)
    }

    func askToContinue(_ tab: LastTab) {
        main?.showQuestionToast(tab.sentence, action: L10n.tr("Open"), staysUp: ContinueTabQuestion.staysUp) { [weak self] in
            self?.openContinued(tab)
        }
    }

    /// The page's own tab when a Space has it already, else a new tab in the window in use.
    private func openContinued(_ tab: LastTab) {
        CraLog.note("continue: opened")
        if let open = store.allTabs().first(where: { $0.tab?.url == tab.url && store.spaceID(ofItem: $0.id).flatMap(openableSpace) != nil }) {
            return openFromSpotlight(.tab(open.id))
        }
        let window = useNormalWindow()
        store.createTab(url: tab.url, title: tab.title, window: window.windowID, fresh: true)
        window.showWindow(nil)
    }
}
