import CraCore
import UIKit

/// The devices' `last-tab-<device>.json` files (`LastTab`): this one's written, the others' read, in the folder shared with
/// the Mac or the CloudKit zone (`CloudZone`), and in the iCloud Documents container when a Mac's bundle is there.
enum LastTabFiles {
    /// One write after another, so an older page never lands over a newer one.
    @MainActor private static var writing: Task<Void, Never>?

    /// Finishes when Cra is left right after, as far as iOS lets it.
    @MainActor static func save(_ tab: LastTab) {
        guard let data = tab.file else { return }
        let name = LastTab.fileName(device: PhonePinsStore.device)
        let before = writing
        let background = Background()
        writing = Task.detached(priority: .userInitiated) {
            await before?.value
            if let folder = container { write(data, to: folder.appendingPathComponent(name)) }
            await CloudZone.saveLastTab(data, as: name)
            await background.end()
        }
    }

    /// The other devices' pages, on the main thread.
    static func others(_ done: @escaping ([LastTab]) -> Void) {
        let own = PhonePinsStore.device
        Task.detached(priority: .userInitiated) {
            var files = await CloudZone.lastTabs(except: own)
            if let folder = container {
                let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
                files += LastTab.others(in: names, own: own).compactMap { read(folder.appendingPathComponent($0)) }
            }
            let tabs = files.compactMap(LastTab.init(file:))
            await MainActor.run { done(tabs) }
        }
    }

    /// The Documents container's folder while a Mac's bundle is in it. Off the main thread.
    private static var container: URL? {
        guard let folder = SyncedSidebar.folder else { return nil }
        let names = [SettingsSync.manifestName, SettingsSync.placeholderName(for: SettingsSync.manifestName)]
        return names.contains { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) } ? folder : nil
    }

    private static func read(_ url: URL) -> Data? {
        // The latest one, where iCloud has a newer one than the phone.
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        var data: Data?
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { data = try? Data(contentsOf: $0) }
        return data
    }

    private static func write(_ data: Data, to url: URL) {
        var error: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &error) { try? data.write(to: $0, options: .atomic) }
    }

    /// iOS's leave to finish a write after Cra went to the background.
    @MainActor
    private final class Background {
        private var id = UIBackgroundTaskIdentifier.invalid

        init() {
            id = UIApplication.shared.beginBackgroundTask { [weak self] in MainActor.assumeIsolated { self?.end() } }
        }

        func end() {
            guard id != .invalid else { return }
            UIApplication.shared.endBackgroundTask(id)
            id = .invalid
        }
    }
}
