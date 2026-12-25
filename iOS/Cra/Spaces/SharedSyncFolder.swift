import CraCore
import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Sync without Cra's iCloud: the folder a Mac syncs into (Settings ▸ Sync ▸ Use a Folder… there), in iCloud Drive or
/// another app in Files, picked once on the phone. It takes the CloudKit zone's place (`CloudZone`), so it works in a build
/// signed without a paid Apple Developer membership, which Apple gives no iCloud of its own.
struct SharedSyncFolder: CloudZoneSource {
    private struct Kept: Codable, Equatable { var bookmark: Data; var name: String }

    private let kept: Kept

    /// In the data folder, so a test's launch has its own.
    private static var file: URL { LaunchOptions.dataDirectory.appendingPathComponent("sync-folder.json") }

    /// The folder picked, or nil.
    static var picked: SharedSyncFolder? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Kept.self, from: $0) }.map { SharedSyncFolder(kept: $0) }
    }
    static var name: String? { picked?.kept.name }

    private static func keep(_ kept: Kept) throws {
        try FileManager.default.createDirectory(at: LaunchOptions.dataDirectory, withIntermediateDirectories: true)
        try JSONEncoder().encode(kept).write(to: file, options: .atomic)
    }

    enum PickError: Error { case noBundle }

    /// Keeps the folder when a Mac syncs into it. Off the main thread: another app may bring its files down first.
    static func pick(_ url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard bundle(in: url) != nil else { throw PickError.noBundle }
        try keep(Kept(bookmark: url.bookmarkData(), name: url.lastPathComponent))
    }

    static func forget() {
        try? FileManager.default.removeItem(at: file)
    }

    private static func bundle(in picked: URL) -> URL? {
        MobileCloudZone.bundleFolder(picked: picked) { holds(SettingsSync.manifestName, in: $0) }
    }

    /// There, or in iCloud Drive and not on the phone yet.
    private static func holds(_ name: String, in folder: URL) -> Bool {
        [name, SettingsSync.placeholderName(for: name)].contains { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }
    }

    /// Runs `body` on the bundle's folder while the phone may read it; nil when the folder is there and holds no bundle.
    private func inBundle<T>(_ body: (URL) throws -> T) throws -> T? {
        var stale = false
        let url = try URL(resolvingBookmarkData: kept.bookmark, bookmarkDataIsStale: &stale)
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard try url.checkResourceIsReachable() else { throw CocoaError(.fileNoSuchFile) }
        if stale, let fresh = try? url.bookmarkData(), Self.picked?.kept == kept {
            try? Self.keep(Kept(bookmark: fresh, name: kept.name))
        }
        return try Self.bundle(in: url).map(body)
    }

    func files(_ paths: [String]) async throws -> [String: Data] {
        try inBundle { bundle in
            var files: [String: Data] = [:]
            // Reading through the coordinator brings a file down from iCloud Drive; one that can't come now is no answer.
            for path in paths where Self.holds(path, in: bundle) {
                files[path] = try Self.coordinate { try Data(contentsOf: $0) } claim: { coordinator, error, body in
                    coordinator.coordinate(readingItemAt: bundle.appendingPathComponent(path), options: [], error: error, byAccessor: body)
                }
            }
            return files
        } ?? [:]
    }

    /// Asks for the devices' last tabs again, as iCloud Drive may have newer ones than the phone.
    func names() async throws -> [String] {
        try inBundle { bundle in
            let names = try FileManager.default.contentsOfDirectory(atPath: bundle.path)
            for name in LastTab.others(in: names, own: "") {
                try? FileManager.default.startDownloadingUbiquitousItem(at: bundle.appendingPathComponent(name))
            }
            return names
        } ?? []
    }

    func save(_ data: Data, as path: String) async throws {
        let saved: Void? = try inBundle { bundle in
            try Self.coordinate { try data.write(to: $0, options: .atomic) } claim: { coordinator, error, body in
                coordinator.coordinate(writingItemAt: bundle.appendingPathComponent(path), options: .forReplacing, error: error, byAccessor: body)
            }
        }
        if saved == nil { throw CocoaError(.fileNoSuchFile) }
    }

    private static func coordinate<T>(_ body: (URL) throws -> T,
                                      claim: @escaping (NSFileCoordinator, NSErrorPointer, (URL) -> Void) -> Void) throws -> T {
        var error: NSError?
        var result: Result<T, Error>?
        claim(NSFileCoordinator(), &error) { url in result = Result { try body(url) } }
        if let error { throw error }
        guard let result else { throw CocoaError(.fileReadUnknown) }
        return try result.get()
    }
}

/// The system's folder picker, and what to do when the folder isn't one a Mac syncs into.
private struct SyncFolderPicker: ViewModifier {
    @Binding var isPresented: Bool
    let picked: () -> Void
    @State private var browses = false
    @State private var failed = false

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented) { _, asked in
                guard asked else { return }
                isPresented = false
                // `-CraPickSyncFolder <folder>`: the folder a UI test would pick in the system's own picker.
                if let path = LaunchOptions.value("CraPickSyncFolder") { take(URL(fileURLWithPath: path, isDirectory: true)) } else { browses = true }
            }
            .fileImporter(isPresented: $browses, allowedContentTypes: [.folder]) { result in
                if case .success(let url) = result { take(url) }
            }
            .alert(MobileSyncIntro.folderEmptyTitle, isPresented: $failed) {
                Button(L10n.tr("OK"), role: .cancel) {}
            } message: {
                Text(MobileSyncIntro.folderEmptyBody)
            }
    }

    private func take(_ url: URL) {
        DispatchQueue.global(qos: .userInitiated).async {
            let kept = (try? SharedSyncFolder.pick(url)) != nil
            DispatchQueue.main.async {
                guard kept else { return failed = true }
                CloudZone.sourceChanged()
                picked()
            }
        }
    }
}

extension View {
    /// Asks for the folder a Mac syncs into when `isPresented` turns on; `picked` runs once one is kept.
    func syncFolderPicker(isPresented: Binding<Bool>, picked: @escaping () -> Void) -> some View {
        modifier(SyncFolderPicker(isPresented: isPresented, picked: picked))
    }
}
