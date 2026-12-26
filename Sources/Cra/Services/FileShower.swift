import AppKit

/// Shows and opens the person's files: a download, a picture, an export, a file the command bar found. In Twofold when
/// it is on the Mac, else in the Finder (CraCore FileViewer).
@MainActor
enum FileShower {
    /// A scenario's copy (CRA_TEST_BACKGROUND) never finds the Mac's own Twofold and opens nothing: it logs what it would.
    /// `cra://debug?twofold=<helper>` gives it a stand-in for the program that searches; "0" takes it away.
    private static let testing = ProcessInfo.processInfo.environment["CRA_TEST_BACKGROUND"] == "1"
    private static var testHelper: URL?

    static func debugTwofold(_ helper: String) {
        guard testing else { return }
        testHelper = helper == "0" ? nil : URL(fileURLWithPath: helper)
    }

    private static var twofold: URL? {
        testing ? testHelper : NSWorkspace.shared.urlForApplication(withBundleIdentifier: Twofold.bundleID)
    }

    /// The app a file's menu names.
    static var viewer: FileViewer { twofold == nil ? .finder : .twofold }

    /// The program that finds files for the command bar, nil without Twofold.
    static var searchHelper: URL? {
        if testing { return testHelper }
        guard let helper = twofold?.appendingPathComponent(Twofold.searchHelper),
              FileManager.default.isExecutableFile(atPath: helper.path) else { return nil }
        return helper
    }

    /// The files selected in their folder. Twofold's service comes first, since it uses a window that shows the folder
    /// already; its link is for when the service is switched off, and the Finder for when both fail.
    static func show(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        if testing {
            CraLog.note("file shown in \(viewer): \(urls.map(\.lastPathComponent).joined(separator: ", "))")
            return
        }
        if let app = twofold {
            if perform(Twofold.showService, urls) { return }
            if let link = Twofold.showLink(urls.map(\.path)) {
                NSWorkspace.shared.open([link], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                    guard let error else { return }
                    CraLog.note("show in Twofold failed: \(error.localizedDescription)")
                    DispatchQueue.main.async { NSWorkspace.shared.activateFileViewerSelecting(urls) }
                }
                return
            }
        }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    /// Whether the Twofold on this Mac has the service. Read from the file each time: Twofold may have been updated since.
    static func offers(_ service: String) -> Bool {
        if testing { return testHelper != nil }
        guard let plist = twofold?.appendingPathComponent("Contents/Info.plist"), let data = try? Data(contentsOf: plist),
              let info = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] else { return false }
        return Twofold.offers(service, info: info)
    }

    /// Runs one of Twofold's services on files. False when macOS couldn't.
    static func perform(_ service: String, _ urls: [URL]) -> Bool {
        if testing {
            for url in urls { CraLog.note("\(service): \(url.lastPathComponent) \((try? Data(contentsOf: url))?.isEmpty == false ? "written" : "empty")") }
            return true
        }
        let board = NSPasteboard(name: NSPasteboard.Name("cra-twofold"))
        board.clearContents()
        return board.writeObjects(urls as [NSURL]) && NSPerformService(service, board)
    }

    /// The file in the app that opens it, as a double-click does.
    static func open(_ path: String) {
        if testing { CraLog.note("file opened: \((path as NSString).lastPathComponent)"); return }
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }
}

/// The icon a file has in the Finder, for the command bar's rows.
@MainActor
enum FileIcons {
    private static let icons: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 200
        return cache
    }()

    /// Nil for a row that isn't a file. The same picture each time, so a row that didn't change isn't drawn again.
    static func image(for row: Suggestion) -> NSImage? {
        guard case .file(let path) = row.kind else { return nil }
        if let known = icons.object(forKey: path as NSString) { return known }
        let icon = NSWorkspace.shared.icon(forFile: path)
        icon.size = NSSize(width: 16, height: 16)
        // A document's white page is its picture, not a white mark to be drawn in the row's colour (#755).
        FaviconMarks.keepAsPicture(icon)
        icons.setObject(icon, forKey: path as NSString)
        return icon
    }
}
