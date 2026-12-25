import AppKit
import CraCore
import UniformTypeIdentifiers

/// Library ▸ Easels ▸ Export All Easels… (CraCore EaselExport): asks where, then makes the zip off the main thread.
@MainActor
enum EaselExportRun {
    /// An easel's drawing, made on the main thread and drawn once on the export's own (EaselThumbnail draws the same way).
    private struct Drawing: @unchecked Sendable {
        let entry: EaselExport.Entry
        let image: NSImage
        /// Its pictures' files.
        let pictures: URL
    }

    /// A scenario (CRA_TEST_EXPORT_DATA) gets easels-export.zip in its own data folder instead of the panel, as Export
    /// Data's does, and easels-export.html, the page in it.
    static func run(over window: NSWindow?, toast: @escaping (String) -> Void) {
        // An empty easel has nothing to keep.
        let easels = EaselFiles.all().map { EaselFiles.current($0.id) }.filter { !$0.items.isEmpty }
        guard !easels.isEmpty else {
            toast(L10n.tr("No Easels to Export"))
            return
        }
        let env = ProcessInfo.processInfo.environment
        if env["CRA_TEST_EXPORT_DATA"] == "1", env["CRA_DATA_DIR"]?.isEmpty == false {
            export(easels, to: AppPaths.file("easels-export.zip"), page: AppPaths.file("easels-export.html"), over: window)
            return
        }
        let panel = NSSavePanel()
        panel.title = L10n.tr("Export All Easels")
        panel.message = L10n.tr("A picture of every Easel, and a page to look through them in any browser.")
        panel.nameFieldStringValue = "\(ProductName.current) Easels.zip"
        panel.allowedContentTypes = [.zip]
        panel.canCreateDirectories = true
        let done: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            export(easels, to: url, page: nil, over: window)
        }
        if let window { panel.beginSheetModal(for: window, completionHandler: done) } else { done(panel.runModal()) }
    }

    private static func export(_ easels: [Easel], to file: URL, page: URL?, over window: NSWindow?) {
        let drawings = zip(EaselExport.entries(easels.map { ($0.id, $0.title) }), easels).map { entry, easel in
            Drawing(entry: entry, image: EaselThumbnail.wholeDrawing(easel, side: EaselExport.longestSide),
                    pictures: EaselFiles.picturesFolder(easel.id))
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try write(drawings, to: file, page: page) }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    switch result {
                    case .success:
                        CraLog.note("easels exported: \(drawings.count) to \(file.lastPathComponent)")
                        if page == nil { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                    case .failure(let error):
                        CraLog.note("easels export failed: \(error.localizedDescription)")
                        AppDialog(error: error).runModal(over: window ?? AppDialog.parentWindow)
                    }
                }
            }
        }
    }

    /// The folder in a temporary place, zipped there and only then put where it goes: a failure leaves a file that was
    /// there before as it was.
    nonisolated private static func write(_ drawings: [Drawing], to zip: URL, page: URL?) throws {
        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let folder = staging.appendingPathComponent(zip.deletingPathExtension().lastPathComponent, isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }
        for d in drawings {
            try autoreleasepool {
                guard let png = EaselThumbnail.png(of: d.image) else { throw CocoaError(.fileWriteUnknown) }
                try png.write(to: folder.appendingPathComponent(d.entry.picture))
                let files = (try? fm.contentsOfDirectory(at: d.pictures, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
                if !files.isEmpty { try fm.copyItem(at: d.pictures, to: folder.appendingPathComponent(d.entry.name, isDirectory: true)) }
            }
        }
        let html = Data(EaselExport.page(drawings.map(\.entry)).utf8)
        try html.write(to: folder.appendingPathComponent(EaselExport.pageName))
        let made = staging.appendingPathComponent("made.zip")
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-c", "-k", "--keepParent", folder.path, made.path]
        let ended = ProcessExit(ditto)
        try ditto.run()
        ended.wait()
        guard ditto.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
        try Data(contentsOf: made, options: .mappedIfSafe).write(to: zip, options: .atomic)
        if let page { try html.write(to: page) }
    }
}
