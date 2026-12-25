import AppKit
import CraCore
import Observation
import SwiftUI

/// The tab's card (after Dia's; not in Arc): what the open tab holds, under its pill or whatever else it hangs from.
@MainActor
final class TabCardController: NSObject, NSPopoverDelegate {
    /// Pages that belong with the tab, by the open tab's id, asked for with Find Related Pages; the button is there only
    /// once this is set. What it answers is offered, never added.
    static var relatedPages: ((UUID) async -> [TabContents.Addition])?

    /// Counts up when a page's new picture has arrived, so the card draws it.
    @Observable final class Pictures { var taken = 0 }
    let pictures = Pictures()

    private var popover: NSPopover?
    var isShown: Bool { popover?.isShown == true }

    func show(owner: MainWindowController, from view: NSView, rect: NSRect) {
        if isShown { return close() }
        ArcTooltipController.shared.dismiss()
        let p = NSPopover()
        p.behavior = .transient
        p.animates = !ReduceMotion.isOn
        p.delegate = self
        p.appearance = NSAppearance(named: SystemAppearance.shared.isDark ? .darkAqua : .aqua)
        let accent = NSColor(hex: owner.focusedSpace.theme.accentSource(systemDark: SystemAppearance.shared.isDark))
        let card = TabCardView(store: owner.store, window: owner.windowID, accent: Color(nsColor: accent),
                               chatReads: KeyBindingRegistry.shared.action("openChat") != nil,
                               favicons: owner.app.favicons, pictures: pictures,
                               open: { [weak self, weak owner] id in self?.close(); owner?.openPane(id) },
                               takeOut: { [weak self, weak owner] id in
                                   guard let owner else { return }
                                   owner.store.separateFromSplit(id)
                                   // Down to one thing the tab has no pill for the card to hang from.
                                   if let now = owner.selectedTabID, owner.store.paneTabIDs(for: now).count < 2 { self?.close() }
                               },
                               add: { [weak self, weak owner, weak view] in
                                   self?.close()
                                   if let owner, let view { owner.showAddMenu(from: view) }
                               })
        let host = NSHostingController(rootView: card)
        host.sizingOptions = .preferredContentSize
        p.contentViewController = host
        popover = p
        p.show(relativeTo: rect, of: view, preferredEdge: view.isFlipped ? .maxY : .minY)
    }

    func close() { popover?.performClose(nil) }

    func popoverDidClose(_ notification: Notification) { popover = nil }
}

extension MainWindowController {
    /// The open tab's card, hung from `view` or a part of it; closes it when it is up.
    func showTabCard(from view: NSView, rect: NSRect? = nil) {
        guard selectedTabID != nil else { return }
        // What is on screen shows as it is now.
        for id in shell.paneIDs { browsers.captureSnapshot(id) { [weak tabCard] in tabCard?.pictures.taken += 1 } }
        tabCard.show(owner: self, from: view, rect: rect ?? view.bounds)
    }

    /// A row of the card: the pane comes back if it is folded, and has the keys.
    fileprivate func openPane(_ id: UUID) {
        guard let open = selectedTabID, open != id else { return }
        if store.minimizedPaneIDs(for: open).contains(id) { restoreSplitPane(id) } else { store.selectTab(id, window: windowID) }
    }

    /// Scenarios: the card opened from the pill ("open") or closed, a tab kept folded in this one by its title ("keep:"), its
    /// color or name set, and what the tab holds then.
    func debugTabCard(_ step: String) -> String {
        guard let open = selectedTabID else { return "no tab" }
        let split = store.splitContaining(open)
        if step == "open" {
            guard let pill = shell.tabPill else { return "no pill" }
            showTabCard(from: pill)
        } else if step == "close" {
            tabCard.close()
        } else if step.hasPrefix("keep:") {
            let title = String(step.dropFirst(5))
            guard let tab = store.tabs(under: focusedSpace.todayContainerID).first(where: { $0.displayTitle.contains(title) }) else { return "no tab named that" }
            store.keep(.init(title: tab.displayTitle, address: tab.tab?.url ?? "", tab: tab.id), in: open, window: windowID)
        } else if step.hasPrefix("color:"), let split {
            store.setSplitColor(GroupColor(rawValue: String(step.dropFirst(6))), for: split.id)
        } else if step.hasPrefix("name:"), let split {
            store.rename(split.id, to: String(step.dropFirst(5)))
        }
        refresh()
        let now = selectedTabID ?? open, contents = store.tabContents(of: now), at = store.splitContaining(now)
        return "\(contents.count) in it, \(contents.filter(\.onScreen).count) on screen, chat reads \(store.chatContents(of: now).count), "
            + "name \(at?.title ?? "-"), color \(at?.split?.color?.rawValue ?? "-"), pill \(shell.tabPill == nil ? "no" : "yes"), "
            + "card \(tabCard.isShown ? "open" : "closed")"
    }
}
