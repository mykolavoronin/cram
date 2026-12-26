import Foundation

/// The iPad app's windows. Each has tabs of its own, as Safari's and the Mac app's do; the archive, the settings and the
/// favorites are everyone's. Arc Search on the iPad was never seen with a second window, so the model is the Mac's.
///
/// One window is the main one: its tabs are `tabs.json`, the file the app has always had, so an iPhone, an iPad with one
/// window and an older build all read the same tabs. The rest are in `windows.json`, with which window is the main one.
///
/// A window that goes puts its tabs in the archive. The last one doesn't: swiping the only window away in the app
/// switcher is how people quit an app, and its tabs are there when it opens again.
///
/// iPadOS doesn't say whether a window that went was closed or only put away to save memory: swiped away, it is
/// disconnected and stays in the system's list, for "Reopen Closed Window" (seen on iPadOS 27.3). So its tabs are parked:
/// in the archive, where they can be found, and back in the window if it returns, less those reopened or removed since.
public struct MobileWindows: Equatable {
    public struct Window: Codable, Equatable, Identifiable {
        /// The system's name for the window (`UISceneSession.persistentIdentifier`).
        public var id: String
        /// Its tabs and which is on screen. The archive in it stays empty: `main` holds the one there is.
        public var document: MobileTabsDocument
        /// While the window is away, its tabs in their order: they are in the archive. Nil for a window that is here.
        public var parked: [UUID]?

        public init(id: String, document: MobileTabsDocument = MobileTabsDocument(), parked: [UUID]? = nil) {
            self.id = id
            self.document = document
            self.parked = parked
        }
    }

    /// The main window's tabs, and the archive.
    public private(set) var main: MobileTabsDocument
    /// The window that shows `main`; nil until one takes it.
    public private(set) var mainWindow: String?
    public private(set) var others: [Window]
    /// The windows here now; none as the app starts. With any, the main one is among them.
    public private(set) var connected: Set<String> = []

    public init(main: MobileTabsDocument = MobileTabsDocument(), file: File = File()) {
        self.main = main
        mainWindow = file.main
        // Two files are never written as one: a tab moved between them just before the app ended is in both.
        let own = Set(main.tabs.map(\.id))
        others = file.others.map { window in
            var window = window
            for tab in window.document.tabs where own.contains(tab.id) { window.document.close(tab.id) }
            return window
        }
    }

    // MARK: Windows coming and going

    /// A window comes on screen: `id`, with the windows the system still has in `known`. One seen before has its tabs
    /// back. A new one starts empty beside others, and takes the main tabs when it is the first: iPadOS can open Cra in a
    /// new window after the only one was swiped away. Windows not here yet are parked until they come.
    /// `single`: a device with one window (an iPhone) always shows the main tabs, whatever its window is called now.
    public mutating func connect(_ id: String, known: Set<String>, single: Bool = false) {
        if single {
            mainWindow = id
            connected = [id]
            return
        }
        close(Set((others.map(\.id) + [mainWindow].compactMap { $0 }).filter { $0 != id && !known.contains($0) }))
        if connected.isEmpty {
            if id != mainWindow, others.contains(where: { $0.id == id }) { makeMain(id) } else { mainWindow = id }
            for index in others.indices { park(index) }
        } else if let index = others.firstIndex(where: { $0.id == id }) {
            others[index].document = unparked(others[index])
            others[index].parked = nil
        } else if id != mainWindow {
            others.append(Window(id: id))
        }
        connected.insert(id)
    }

    /// A window is gone from the screen, closed or put away by the system: its tabs are parked, unless it is the last.
    /// When it is the main one, one of those left is the main one now.
    public mutating func disconnect(_ id: String) {
        guard connected.remove(id) != nil, !connected.isEmpty else { return }
        if id == mainWindow, let next = others.first(where: { connected.contains($0.id) }) { makeMain(next.id) }
        if let index = others.firstIndex(where: { $0.id == id }) { park(index) }
    }

    /// Windows the system has forgotten, which never come back: what they had stays in the archive. The main tabs stay
    /// too, for the next window that opens.
    public mutating func close(_ ids: Set<String>) {
        ids.forEach { disconnect($0) }
        for index in others.indices where ids.contains(others[index].id) { park(index) }
        others.removeAll { ids.contains($0.id) }
        if let mainWindow, ids.contains(mainWindow) { self.mainWindow = nil }
    }

    /// The window `id`, one of `others`, takes the main one's place, and the main one its.
    private mutating func makeMain(_ id: String) {
        guard let index = others.firstIndex(where: { $0.id == id }) else { return }
        let next = unparked(others[index])
        let old = MobileTabsDocument(tabs: main.tabs, selected: main.selected)
        main.tabs = next.tabs
        main.selected = next.selected
        if let mainWindow {
            others[index] = Window(id: mainWindow, document: old)
        } else {
            others.remove(at: index)
            archive(old.tabs)
        }
        mainWindow = id
    }

    /// Puts a window's tabs in the archive, the newest first, remembering which they were.
    private mutating func park(_ index: Int) {
        guard others[index].parked == nil else { return }
        let window = others[index].document.forDisk
        archive(window.tabs)
        others[index].document = MobileTabsDocument()
        others[index].document.selected = window.selected
        others[index].parked = window.tabs.map(\.id)
    }

    /// A window's tabs with the parked ones taken out of the archive again, those still there.
    private mutating func unparked(_ window: Window) -> MobileTabsDocument {
        guard let parked = window.parked else { return window.document }
        let tabs = parked.compactMap { id in main.archived.first { $0.id == id } }
        main.removeArchived(Set(parked))
        let selected = window.document.selected
        return MobileTabsDocument(tabs: tabs, selected: tabs.contains { $0.id == selected } ? selected : tabs.last?.id)
    }

    /// Incognito tabs are never kept: they close with their window.
    private mutating func archive(_ tabs: [MobileTab]) {
        main.archived = tabs.filter { !$0.isIncognito }.sorted { $0.lastActive > $1.lastActive } + main.archived
    }

    // MARK: Tabs

    /// A window's tabs, with the archive all of them share. Changes to a window that isn't here are dropped.
    public subscript(window id: String) -> MobileTabsDocument {
        get {
            if id == mainWindow { return main }
            var document = others.first { $0.id == id }?.document ?? MobileTabsDocument()
            document.archived = main.archived
            return document
        }
        set {
            guard connected.contains(id) else { return }
            if id == mainWindow {
                main = newValue
            } else if let index = others.firstIndex(where: { $0.id == id }) {
                main.archived = newValue.archived
                others[index].document = newValue
                others[index].document.archived = []
            }
        }
    }

    /// Moves a tab to the window `id` and shows it there, picked: "Open in New Window", or a tab dragged out to the
    /// screen's edge. The window it leaves shows the tab beside it, as when it closes.
    /// Returns whether it moved.
    @discardableResult
    public mutating func move(_ tab: UUID, to id: String, now: Date) -> Bool {
        guard connected.contains(id), let from = window(of: tab), from != id,
              var moved = self[window: from].tabs.first(where: { $0.id == tab }) else { return false }
        self[window: from].close(tab)
        moved.lastActive = now
        moved.lastPicked = now
        self[window: id].open(moved)
        return true
    }

    /// The window a tab is open in.
    public func window(of tab: UUID) -> String? {
        if main.tabs.contains(where: { $0.id == tab }) { return mainWindow }
        return others.first { $0.document.tabs.contains { $0.id == tab } }?.id
    }

    /// Every window's open tabs, the main window's first.
    public var allTabs: [MobileTab] { main.tabs + others.flatMap(\.document.tabs) }

    /// Export Data: every window's tabs (`MobileTabsDocument.exportText`).
    public var exportText: String { MobileTabsDocument(tabs: allTabs).exportText }

    // MARK: On disk

    /// `windows.json`.
    public struct File: Codable, Equatable {
        public var main: String?
        public var others: [Window]

        public init(main: String? = nil, others: [Window] = []) {
            self.main = main
            self.others = others
        }

        private enum CodingKeys: String, CodingKey { case main, others }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            main = try c.decodeIfPresent(String.self, forKey: .main)
            others = try c.decodeIfPresent([Window].self, forKey: .others) ?? []
        }
    }

    public static let fileName = "windows.json"

    /// What `windows.json` keeps: no incognito tab, as in `tabs.json` (`MobileTabsDocument.forDisk`).
    public var file: File {
        File(main: mainWindow, others: others.map { Window(id: $0.id, document: $0.parked == nil ? $0.document.forDisk : $0.document, parked: $0.parked) })
    }
}

/// What a new window opens on, carried from the window it was asked for in.
public enum MobileNewWindow {
    /// The activity that opens one, after the app's own identifier: Info.plist lists it, which lets a tab dragged to the
    /// screen's edge open a window. It names a tab or a waiting link by its id only, so no address of an incognito tab is
    /// in what iOS keeps.
    public static let activitySuffix = ".new-window"
    public static let idKey = "id"

    public static func activityType(app: String) -> String { app + activitySuffix }

    /// "Open in New Window" on a tab: there have to be windows, and another tab to stay behind, or it would only leave
    /// an empty window.
    public static func offers(windows: Bool, tabs: Int) -> Bool { windows && tabs > 1 }
}
