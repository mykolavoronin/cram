import AppKit
import CraEngine

/// A note's page (not in Arc since 1.172; after Dia's notes): NoteEditorView in a tab or a split pane, as an easel's
/// canvas is (EaselBrowser). The tab's address is `note://<id>` and the note `Notes/<id>.md` in the data folder.
final class NoteBrowser: CraBrowser, NativePage {
    nonisolated func owns(_ url: String) -> Bool { url == address }

    private let container: NSView
    private let editor: NoteEditorView
    private let address: String
    private var closed = false

    override init(frame: NSRect, url: String?, delegate: CraBrowserDelegate?, incognito: Bool, profilePath: String?) {
        container = NSView(frame: frame)
        address = url ?? ""
        let id = url.flatMap(Note.id(fromURL:)) ?? UUID()
        editor = MainActor.assumeIsolated { NoteEditorView(id: id) }
        super.init()
        self.delegate = delegate
        MainActor.assumeIsolated {
            container.wantsLayer = true
            container.autoresizesSubviews = true
            editor.frame = container.bounds
            editor.autoresizingMask = [.width, .height]
            container.addSubview(editor)
            editor.onTitle = { [weak self] title in
                guard let self else { return }
                self.delegate?.browser(self, didChangeTitle: title)
            }
            editor.onAppearanceChange = { [weak self] in self?.probeBackgroundColor() }
        }
        // Like a page, it reports its address and title a turn later, once the tab holds it.
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.closed else { return }
            let title = self.currentTitle
            self.delegate?.browser(self, didChangeURL: self.address)
            self.delegate?.browser(self, didChangeTitle: title)
            self.delegate?.browser?(self, didChangeCommittedLoad: true)
            self.delegate?.browser(self, didChangeLoading: false, canGoBack: false, canGoForward: false)
            self.delegate?.browser(self, didFinishLoadingURL: self.address, title: title, statusCode: 200)
            self.probeBackgroundColor()
        }
    }

    override convenience init(frame: NSRect, url: String?, delegate: CraBrowserDelegate?) {
        self.init(frame: frame, url: url, delegate: delegate, incognito: false, profilePath: nil)
    }

    override convenience init(frame: NSRect, url: String?, delegate: CraBrowserDelegate?, incognito: Bool) {
        self.init(frame: frame, url: url, delegate: delegate, incognito: incognito, profilePath: nil)
    }

    var editorView: NoteEditorView { MainActor.assumeIsolated { editor } }

    override var containerView: NSView { container }
    /// View ▸ Zoom In, Zoom Out and Actual Size size the note's text, by a page's steps.
    override func zoomLevel() -> Double { MainActor.assumeIsolated { editor.zoom } }
    override func setZoomLevel(_ level: Double) { MainActor.assumeIsolated { editor.zoom = level } }
    override var hostWindow: NSWindow? { nil }
    override var currentURL: String { address }
    override var currentTitle: String { MainActor.assumeIsolated { editor.title } }
    override var isLoading: Bool { false }
    override var hasCommittedLoad: Bool { true }
    override var canGoBack: Bool { false }
    override var canGoForward: Bool { false }
    override var isCreated: Bool { !closed }
    override var isClosed: Bool { closed }
    override var hasDevTools: Bool { false }

    /// Another address typed into a note's tab goes to a page of its own, as an easel's does.
    override func loadURL(_ url: String) {
        guard url != address else { return }
        _ = delegate?.browser?(self, handsOffNavigationToURL: url, method: "GET")
    }
    override func reload() {}
    override func reloadIgnoringCache() {}
    override func stopLoading() {}
    override func goBack() {}
    override func goForward() {}
    override func setFocused(_ focused: Bool) {
        MainActor.assumeIsolated { if focused { editor.focus() } }
    }
    override func probeBackgroundColor() {
        let paper = MainActor.assumeIsolated { NoteEditorView.paper }
        delegate?.browser?(self, didReportBackgroundColor: paper)
        delegate?.browser(self, didReportThemeColor: paper)
    }
    override func executeJavaScript(_ script: String) {}
    override func evaluate(inIsolatedWorld world: String, params: String, completion: @escaping (String?, String?) -> Void) {
        DispatchQueue.main.async { completion(nil, "a note has no page") }
    }
    override func sendDevToolsMethod(_ method: String, params: String, completion: @escaping (String?, String?) -> Void) {
        DispatchQueue.main.async { completion(nil, "\(method): a note has no page") }
    }
    override func sslStatus() -> CraSSLStatus? { nil }
    override func print() {}
    override func notifyMoveOrResizeStarted() {}

    override func close() {
        guard !closed else { return }
        closed = true
        MainActor.assumeIsolated {
            editor.saveNow()
            NoteFiles.closed(editor)
            editor.removeFromSuperview()
        }
        DispatchQueue.main.async { [self] in delegate?.browserDidClose(self) }
    }
}

extension NoteBrowser {
    /// A note's address gets its page, any other what it had (EaselBrowser.register, called first).
    static func register() {
        let isOther = PageEngines.isNativePage, other = PageEngines.nativePage
        PageEngines.isNativePage = { Note.id(fromURL: $0) != nil || isOther?($0) ?? false }
        PageEngines.nativePage = { frame, url, delegate, incognito, profilePath in
            guard Note.id(fromURL: url) != nil else { return other?(frame, url, delegate, incognito, profilePath) }
            return NoteBrowser(frame: frame, url: url, delegate: delegate, incognito: incognito, profilePath: profilePath)
        }
    }
}

/// Where notes live: one Markdown file each. A note gets its file with its first words, so New Note opened and closed
/// leaves nothing. Unlike easels they aren't synced between Macs yet.
@MainActor
enum NoteFiles {
    private static var folder: URL { AppPaths.supportDir.appendingPathComponent(Note.folderName, isDirectory: true) }
    private static func file(_ id: UUID) -> URL { folder.appendingPathComponent(Note.fileName(id)) }

    private final class Open { weak var editor: NoteEditorView? }
    private static var open: [UUID: [Open]] = [:]
    /// Notes deleted while a tab still showed them: that tab, closing, must not write one back.
    private static var deleted: Set<UUID> = []

    static func opened(_ editor: NoteEditorView) {
        let entry = Open()
        entry.editor = editor
        open[editor.id] = (open[editor.id] ?? []).filter { $0.editor != nil } + [entry]
        deleted.remove(editor.id)
    }

    static func closed(_ editor: NoteEditorView) {
        open[editor.id]?.removeAll { $0.editor == nil || $0.editor === editor }
        if open[editor.id]?.isEmpty == true { open[editor.id] = nil }
    }

    private static func editors(_ id: UUID) -> [NoteEditorView] { open[id]?.compactMap(\.editor) ?? [] }

    /// The note as it is now. A tab opened beside another shows what that one holds, saved or not.
    static func current(_ id: UUID) -> String {
        editors(id).last?.markdown ?? (try? String(contentsOf: file(id), encoding: .utf8)) ?? ""
    }

    static func load(_ id: UUID) -> String { current(id) }

    /// Writes the note and shows it in its other tabs; false when it couldn't be written, for the next edit to try again.
    static func save(_ markdown: String, of id: UUID, from editor: NoteEditorView) -> Bool {
        guard !deleted.contains(id) else { return true }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(markdown.utf8).write(to: file(id), options: .atomic)
        } catch {
            CraLog.note("note not saved: \(error.localizedDescription)")
            return false
        }
        for other in editors(id) where other !== editor { other.replace(with: markdown) }
        return true
    }

    /// A new note with words in it from elsewhere (a chat's Keep as Note); nil when it couldn't be written.
    static func create(_ markdown: String) -> UUID? {
        let id = UUID()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(markdown.utf8).write(to: file(id), options: .atomic)
            return id
        } catch {
            CraLog.note("note not made: \(error.localizedDescription)")
            return nil
        }
    }

    /// Every note with words in it, newest edit first, for the Add menu.
    static func all() -> [(id: UUID, title: String)] {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        let dated = files.compactMap { url -> (id: UUID, edited: Date)? in
            guard let id = Note.id(fromFileName: url.lastPathComponent) else { return nil }
            return (id, (try? url.resourceValues(forKeys: Set(keys)).contentModificationDate) ?? .distantPast)
        }
        // The menu lists the first few: no need to read every note for it.
        return dated.sorted { $0.edited > $1.edited }.lazy.map { (id: $0.id, text: current($0.id)) }
            .filter { !$0.text.allSatisfy(\.isWhitespace) }.prefix(AddPaneMenu.noteLimit * 4)
            .map { (id: $0.id, title: Note.title(of: $0.text)) }
    }

    /// Delete Note: the tabs showing it close, and its file goes to the Trash, where Put Back brings it back.
    static func delete(_ id: UUID, in store: SidebarStore, close: (UUID) -> Void) {
        for editor in editors(id) { editor.saveNow() }
        deleted.insert(id)
        let url = Note.url(id)
        for tab in store.allTabs() where tab.tab?.url == url { close(tab.id) }
        guard FileManager.default.fileExists(atPath: file(id).path) else { return }
        do { try FileManager.default.trashItem(at: file(id), resultingItemURL: nil) } catch {
            CraLog.note("note not moved to the Trash: \(error.localizedDescription)")
        }
    }
}
