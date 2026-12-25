import CraCore
import Foundation
import UIKit

/// The Mac's sidebar, as it arrives through sync (Settings ▸ General ▸ Sync there). A Mac saves it as records in the
/// person's own iCloud database, which `CloudZone` keeps a copy of, and, with iCloud Drive on, as `sidebar.json` in a `Cra`
/// folder in its iCloud Documents container; an older Cra writes only there. The phone shows the newer of the two
/// (`MobileCloudZone.source`). `-CraSyncDir <folder>` points a test at a folder instead, `-CraZoneDir` at one for the zone.
enum SyncedSidebar {
    typealias State = MobileSpacesSheet.Read

    /// What the last reads found, so the Spaces sheet opens on it while it reads again (#556).
    /// Main thread only.
    static var sheet = MobileSpacesSheet()

    /// The Mac's sidebar as last read, what its manifest lists as handled, and this phone's pins still waiting, from
    /// which the phone shows the sidebar as it will be (`PhonePins.applied`). Main thread only.
    struct Mac {
        /// Where this phone's pins go: the container's URL is looked up off the main thread, never again on a pick.
        var folders: [URL]
        var document: SidebarDocument
        var handled: Set<UUID>
        var pins: PhonePins
        /// The Mac's Settings ▸ Tabs ▸ "More folder icons", which decides how its folders' icons are drawn (#1446).
        var moreFolderIcons = true
        /// The Mac's Settings ▸ Design ▸ Sidebar ▸ "Space icons": the shapes its spaces' icons are drawn in.
        var spaceIconShape = SpaceIconShape.arc

        var shown: SidebarDocument { pins.applied(to: document, handled: handled, now: Date()) }
    }

    private(set) static var mac: Mac?

    /// Posted on the main thread when a read or a pin picked on the phone changed what the sidebar shows.
    static let changed = Notification.Name("CraSyncedSidebarChanged")

    /// Every folder a Mac's bundle can be in, and this phone's pins beside it. Off the main thread.
    static var folders: [URL] { [folder, CloudZone.folder].compactMap { $0 } }

    /// The iCloud Documents container's folder. `-CraSyncDir demo` keeps its pins in the
    /// launch's data folder.
    private static var folder: URL? {
        if let path = LaunchOptions.value("CraSyncDir") {
            if path == "demo" { return LaunchOptions.dataDirectory.appendingPathComponent("demo-sync", isDirectory: true) }
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return FileManager.default.url(forUbiquityContainerIdentifier: nil)?
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent(SettingsSync.folderName, isDirectory: true)
    }

    /// Reads the synced sidebar off the main thread (finding the iCloud container can take a moment).
    /// When the Mac's file isn't on the phone yet, iCloud is asked for it (a metadata query finds
    /// it, then it is downloaded) and it is read once it arrives, giving up after 30 seconds:
    /// iOS doesn't fetch another device's files until an app asks. The CloudKit zone is asked at the same time, each time:
    /// Spaces already here are shown at once, and `done` comes again when the Mac has changed them. "Nothing synced" is
    /// said only once both have answered.
    static func load(_ done: @escaping (State) -> Void) {
        var shown = false
        let finish = { (found: Found) in
            let state = remember(found)
            sheet.remember(state, askedICloud: true)
            if case .spaces = state { shown = true }
            done(state)
        }
        readOffMain { found in
            var asked = 0
            let answered = { (changed: Bool) in
                asked -= 1
                guard changed || !shown else { return }
                readOffMain { again in
                    if case .spaces = again.state { finish(again) } else if asked == 0 { finish(again) }
                }
            }
            if case .spaces = found.state { finish(found) }
            let asksContainer: Bool
            if case .nothingSynced = found.state { asksContainer = LaunchOptions.value("CraSyncDir") == nil && hasDrive } else { asksContainer = false }
            asked = (asksContainer ? 1 : 0) + (CloudZone.isOn ? 1 : 0)
            if asked == 0, !shown { finish(found) }
            if asksContainer { ICloudFetch.shared.fetch(SettingsSync.sidebarName, timeout: 30) { answered(!shown) } }
            if CloudZone.isOn { CloudZone.refresh(answered) }
        }
    }

    private static func readOffMain(_ done: @escaping (Found) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let found = read()
            DispatchQueue.main.async { done(found) }
        }
    }

    /// iCloud Drive is on for Cra, so the Documents container can be there. Off, or signed out: iOS doesn't say which.
    private static var hasDrive: Bool { FileManager.default.ubiquityIdentityToken != nil }

    /// Whether iCloud is there as far as the phone knows, for App Settings' sync row: iCloud Drive, or CloudKit's answer.
    static var hasICloud: Bool { hasDrive || CloudZone.answered || CloudZone.hasCopy }

    /// What a read found: the state the sheet shows, and the Mac's sidebar with the phone's pins when there is one.
    private struct Found {
        var state: State
        var mac: Mac?
    }

    /// Whether the Mac draws its folders' emoji and Replace Folder, as last read; on until a read says.
    static var moreFolderIcons: Bool { mac?.moreFolderIcons ?? true }

    /// Keeps the read's Mac sidebar and pins; the state to show, with the pins still waiting in it.
    private static func remember(_ found: Found) -> State {
        guard let read = found.mac else { return found.state }
        mac = read
        SpaceIconLook.shared.show(read.spaceIconShape)
        keepSpacesForTheShareSheet(read.document)
        NotificationCenter.default.post(name: changed, object: nil)
        return .spaces(read.shown)
    }

    /// The share extension can't read the Mac's sidebar: the Spaces go into the App Group's inbox for its picker (#829).
    private static func keepSpacesForTheShareSheet(_ document: SidebarDocument) {
        let spaces = MobileSpaces.spaces(in: document).map { MobileShareInbox.MacSpace(id: $0.id, title: $0.title, emoji: $0.emoji, symbol: $0.symbol) }
        DispatchQueue.global(qos: .utility).async {
            guard let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: MobileShareInbox.appGroup) else { return }
            MobileShareInbox.update(in: folder) { (inbox: inout MobileShareInbox) in inbox.macSpaces = spaces }
        }
    }

    /// Pins a page in a Space unless it is pinned there already (a link the share sheet saved to the Space). False
    /// when the Mac has no such Space (or its sidebar wasn't read).
    @discardableResult
    static func pin(url: String, title: String, spaceID: UUID) -> Bool {
        guard let read = mac, let space = MobilePinMenu.menu(for: url, in: read.shown)?.spaces.first(where: { $0.id == spaceID }) else { return false }
        if space.pinnedTab == nil { togglePin(url: url, title: title, spaceID: spaceID, folderID: nil, existing: nil) }
        return true
    }

    /// Pins the page in a Space, or a folder there, or unpins it where `existing` holds it (Arc Search's pin menu).
    /// The sheet and the menu show it at once; a Mac carries it out at its next look.
    static func togglePin(url: String, title: String, spaceID: UUID, folderID: UUID?, existing: UUID?) {
        guard let folders = mac?.folders else { return }
        PhonePinsStore.change(in: folders, { pins in
            pins.toggle(url: url, title: title, spaceID: spaceID, folderID: folderID, existing: existing, now: Date())
        }, done: { pins in
            guard var read = mac else { return }
            read.pins = pins
            mac = read
            sheet.remember(.spaces(read.shown), askedICloud: false)
            NotificationCenter.default.post(name: changed, object: nil)
            CloudZone.refresh()
        })
    }

    /// The Mac's Spaces in its order, as last read: empty while no Mac's sidebar is on the phone.
    static var macSpaceIDs: [UUID] { mac.map { MobileSpaces.spaces(in: $0.document).map(\.id) } ?? [] }

    /// A tab left on the phone, to a Space's Today (`MobileMacToday`): written beside the Mac's bundle with the pins; the
    /// Spaces sheet shows it at once and a Mac carries it out at its next look.
    static func send(_ request: PhonePins.Request) {
        guard let folders = mac?.folders else { return }
        PhonePinsStore.change(in: folders, { $0.requests.append(request) }, done: { pins in
            guard var read = mac else { return }
            read.pins = pins
            mac = read
            sheet.remember(.spaces(read.shown), askedICloud: false)
            NotificationCenter.default.post(name: changed, object: nil)
            CloudZone.refresh()
        })
    }

    /// Whether the Mac's Spaces are on the phone already, without waiting for iCloud. The zone is asked meanwhile, and
    /// `changed` posted when it brings something newer.
    static func hasSpaces(_ done: @escaping (Bool) -> Void) {
        refreshSoon()
        DispatchQueue.global(qos: .utility).async {
            // Without iCloud Drive or a copy of the zone there is nothing to find, and finding the container can take seconds.
            if LaunchOptions.value("CraSyncDir") == nil, !hasDrive, !CloudZone.hasCopy {
                return DispatchQueue.main.async { done(false) }
            }
            let found = read()
            DispatchQueue.main.async {
                let state = remember(found)
                sheet.remember(state, askedICloud: false)
                if case .spaces = state { done(true) } else { done(false) }
            }
        }
    }

    /// The shared folder was let go: the Spaces it brought go too, unless iCloud has them.
    static func stopUsingSharedFolder() {
        SharedSyncFolder.forget()
        CloudZone.sourceChanged()
        mac = nil
        sheet = MobileSpacesSheet()
        lastRefresh = nil
        keepSpacesForTheShareSheet(SidebarDocument(spaceOrder: [], spaces: [], items: []))
        NotificationCenter.default.post(name: changed, object: nil)
        readAhead()
    }

    private static var lastRefresh: Date?

    /// Asks the zone in the background, at most every 30 seconds: search and the tab row both check for Spaces as they open.
    private static func refreshSoon() {
        let now = Date()
        if let last = lastRefresh, now.timeIntervalSince(last) < 30, now.isAtOrAfter(last) { return }
        lastRefresh = now
        CloudZone.refresh { changed in
            guard changed else { return }
            readOffMain { found in sheet.remember(remember(found), askedICloud: false) }
        }
    }

    /// Reads the Mac's Spaces ahead of the sheet's first opening, which then shows them at once
    /// (#556). Called as the tab row, which holds the Spaces button, comes up.
    static func readAhead() {
        guard sheet.opening == nil, !readingAhead else { return }
        readingAhead = true
        hasSpaces { _ in readingAhead = false }
    }

    private static var readingAhead = false

    /// A made-up Mac sidebar for tests and screenshots: "Personal" with a pinned tab, a folder
    /// holding one, and a Today tab; and an empty "Play".
    /// Made once a launch, so a pin picked on it names Spaces and folders the next read still has.
    private static let demoDocument = demo()

    /// A 96 px black ring with a dot, as the Mac stores a Space's picture: a PNG no SF Symbol or emoji looks like.
    private static func demoPicture() -> Data? {
        UIGraphicsImageRenderer(size: CGSize(width: 96, height: 96)).image { context in
            UIColor.black.setStroke()
            UIColor.black.setFill()
            let ring = UIBezierPath(ovalIn: CGRect(x: 12, y: 12, width: 72, height: 72))
            ring.lineWidth = 14
            ring.stroke()
            context.cgContext.fillEllipse(in: CGRect(x: 36, y: 36, width: 24, height: 24))
        }.pngData()
    }

    private static func demo() -> SidebarDocument {
        var document = SidebarDocument.fresh()
        let space = document.spaces[0]
        var inbox = SidebarItem.tab("data:text/html,<title>Inbox</title><h1>Inbox</h1>", title: "Inbox", parent: space.pinnedContainerID)
        inbox.title = "Inbox"
        var work = SidebarItem.folder("Work", parent: space.pinnedContainerID)
        let docs = SidebarItem.tab("https://example.com/docs", title: "Docs", parent: work.id)
        work.children = [docs.id]
        // `-CraDemoFolderIcons YES`: Work wears Arc's star, and an "Ideas" folder a bulb in the folder's place (#1446).
        let folderIcons = LaunchOptions.value("CraDemoFolderIcons") == "YES"
        if folderIcons {
            work.folderSymbol = .star
            // In a punchy one-colour red on Light, which the phone's light sheet washed pale (#1446).
            var red = SpaceTheme(colors: ["#E5383B"], intensity: 0.9, noise: 0, appearance: "light")
            red.solid = true
            document.spaces[0].theme = red
        }
        let story = SidebarItem.tab("https://example.com/story", title: "A Story", parent: space.todayContainerID)
        var ideas = SidebarItem.folder("Ideas", parent: space.pinnedContainerID)
        ideas.folderEmoji = "💡"
        ideas.folderIconReplaces = true
        // And a GitHub live folder, which the Mac draws with GitHub's mark on its front.
        var pulls = SidebarItem.folder("Pull Requests", parent: space.pinnedContainerID)
        var live = LiveFolderData()
        live.source = .plugin
        live.plugin = LiveFolderPluginConfiguration(id: "cra.github", settings: [:], filters: [], sessionOrigins: [])
        pulls.liveFolder = live
        let iconFolders = folderIcons ? [ideas, pulls] : []
        document.items += [inbox, work, docs, story] + iconFolders
        let pinned = [inbox.id, work.id] + iconFolders.map(\.id)
        for (container, children) in [(space.pinnedContainerID, pinned), (space.todayContainerID, [story.id])] {
            if let index = document.items.firstIndex(where: { $0.id == container }) { document.items[index].children = children }
        }
        let playID = UUID()
        let containers = [SidebarItem.container(.favorites(spaceID: playID)), .container(.pinned(spaceID: playID)), .container(.today(spaceID: playID))]
        document.items += containers
        document.spaces.append(Space(id: playID, title: "Play", emoji: "🎮", theme: SpaceTheme.presets[min(2, SpaceTheme.presets.count - 1)],
                                     favoritesContainerID: containers[0].id, pinnedContainerID: containers[1].id,
                                     todayContainerID: containers[2].id, createdAt: Date()))
        document.spaceOrder.append(playID)
        // With the folder icons, Play's icon is a one-colour picture the Mac tints, in place of its emoji.
        if folderIcons, let i = document.spaces.firstIndex(where: { $0.id == playID }) {
            document.spaces[i].emoji = ""
            document.spaces[i].iconImage = demoPicture()
            document.spaces[i].iconImageTinted = true
        }
        // `-CraDemoSpaces <n>`: n more empty Spaces, more than the icon bar can show at once (#885).
        let extra = max(0, LaunchOptions.value("CraDemoSpaces").flatMap(Int.init) ?? 0)
        let emojis = ["🧪", "📚", "🎵", "✈️", "🚌", "🧭", "🛠️", "🌱", "📷", "🍳", "🏠", "🎯"]
        for n in stride(from: 1, through: extra, by: 1) {
            let emoji = emojis[(n - 1) % emojis.count]
            let id = UUID()
            let boxes = [SidebarItem.container(.favorites(spaceID: id)), .container(.pinned(spaceID: id)), .container(.today(spaceID: id))]
            document.items += boxes
            document.spaces.append(Space(id: id, title: "Extra \(n)", emoji: emoji, theme: SpaceTheme.presets[n % SpaceTheme.presets.count],
                                         favoritesContainerID: boxes[0].id, pinnedContainerID: boxes[1].id,
                                         todayContainerID: boxes[2].id, createdAt: Date()))
            document.spaceOrder.append(id)
        }
        return document
    }

    private static func read() -> Found {
        // `-CraSyncDelay <seconds>`: a read as slow as a phone's iCloud can be, for a test.
        if let delay = LaunchOptions.value("CraSyncDelay").flatMap(Double.init) { Thread.sleep(forTimeInterval: delay) }
        let container = folder, zone = CloudZone.folder, folders = [container, zone].compactMap { $0 }
        if LaunchOptions.value("CraSyncDir") == "demo" { return found(demoDocument, handled: [], in: folders, moreFolderIcons: true, spaceIconShape: .arc) }
        let documents = container.flatMap(bundle), fetched = zone.flatMap(bundle)
        let source = MobileCloudZone.source(zone: fetched?.manifest?.writtenAt, documents: documents?.manifest?.writtenAt, hasDocuments: documents != nil)
        guard let shown = source == .zone ? fetched : documents else {
            return Found(state: container != nil || CloudZone.answered ? .nothingSynced : .unavailable)
        }
        // The requests a Mac handled: what either manifest lists, as the older one may be a Mac's that handled it first.
        let handled = [documents, fetched].reduce(into: Set<UUID>()) { $0.formUnion($1?.manifest?.phonePinsHandled.keys.map { $0 } ?? []) }
        return found(shown.document, handled: handled, in: folders, moreFolderIcons: MobileSpaces.macMoreFolderIcons(settings: shown.settings),
                     spaceIconShape: MobileSpaces.macSpaceIconShape(settings: shown.settings))
    }

    private struct MacBundle {
        var document: SidebarDocument
        var manifest: SyncManifest?
        var settings: Data?
    }

    /// A Mac's bundle in a folder, or nil while its sidebar isn't there.
    private static func bundle(in folder: URL) -> MacBundle? {
        let file = folder.appendingPathComponent(SettingsSync.sidebarName)
        let manager = FileManager.default
        // Not downloaded yet: ask for it; the next look finds it.
        let placeholder = folder.appendingPathComponent(SettingsSync.placeholderName(for: SettingsSync.sidebarName))
        if !manager.fileExists(atPath: file.path), manager.fileExists(atPath: placeholder.path) {
            try? manager.startDownloadingUbiquitousItem(at: file)
        }
        guard let data = coordinatedRead(file), let document = MobileSpaces.document(from: data) else { return nil }
        let manifest = coordinatedRead(folder.appendingPathComponent(SettingsSync.manifestName))
            .flatMap { try? manifestDecoder.decode(SyncManifest.self, from: $0) }
        // The Mac's settings.json says how its folders' icons are drawn; asked for when iCloud hasn't brought it yet.
        let settings = folder.appendingPathComponent(SettingsSync.settingsName)
        if !manager.fileExists(atPath: settings.path),
           manager.fileExists(atPath: folder.appendingPathComponent(SettingsSync.placeholderName(for: SettingsSync.settingsName)).path) {
            try? manager.startDownloadingUbiquitousItem(at: settings)
        }
        return MacBundle(document: document, manifest: manifest, settings: coordinatedRead(settings))
    }

    private static func found(_ document: SidebarDocument, handled: Set<UUID>, in folders: [URL], moreFolderIcons: Bool,
                              spaceIconShape: SpaceIconShape) -> Found {
        let pins = PhonePinsStore.pending(in: folders, document: document, handled: handled)
        return Found(state: .spaces(document), mac: Mac(folders: folders, document: document, handled: handled, pins: pins,
                                                        moreFolderIcons: moreFolderIcons, spaceIconShape: spaceIconShape))
    }

    private static func coordinatedRead(_ url: URL) -> Data? {
        var data: Data?
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { url in data = try? Data(contentsOf: url) }
        return data
    }

    private static let manifestDecoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}

/// Asks iCloud for a file in Cra's container that another device wrote: finds it with a
/// metadata query (which also makes iCloud fetch the folder's listing), starts its download, and
/// calls back once it is on the phone, or when time is up.
final class ICloudFetch: NSObject {
    static let shared = ICloudFetch()
    private var query: NSMetadataQuery?
    private var waiting: [() -> Void] = []
    private var deadline: DispatchWorkItem?

    func fetch(_ name: String, timeout: TimeInterval, done: @escaping () -> Void) {
        waiting.append(done)
        guard query == nil else { return }
        let query = NSMetadataQuery()
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K == %@", NSMetadataItemFSNameKey, name)
        NotificationCenter.default.addObserver(self, selector: #selector(changed), name: .NSMetadataQueryDidFinishGathering, object: query)
        NotificationCenter.default.addObserver(self, selector: #selector(changed), name: .NSMetadataQueryDidUpdate, object: query)
        self.query = query
        query.start()
        let deadline = DispatchWorkItem { [weak self] in self?.finish() }
        self.deadline = deadline
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout, execute: deadline)
    }

    @objc private func changed() {
        guard let query else { return }
        query.disableUpdates()
        defer { query.enableUpdates() }
        for case let item as NSMetadataItem in query.results {
            guard let url = item.value(forAttribute: NSMetadataItemURLKey) as? URL else { continue }
            let status = item.value(forAttribute: NSMetadataUbiquitousItemDownloadingStatusKey) as? String
            if status == NSMetadataUbiquitousItemDownloadingStatusCurrent {
                return finish()
            }
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        }
    }

    private func finish() {
        deadline?.cancel()
        deadline = nil
        if let query {
            query.stop()
            NotificationCenter.default.removeObserver(self, name: nil, object: query)
        }
        query = nil
        let callbacks = waiting
        waiting = []
        callbacks.forEach { $0() }
    }
}
