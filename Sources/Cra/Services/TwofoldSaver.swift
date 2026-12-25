import AppKit

/// Save to Twofold: hands a page or a picture to Twofold (Elena, 25 Dec 2026), which copies it into the folder in front.
/// Its answer comes before it has copied, so the file stays in Cra's data folder for a day.
@MainActor
enum TwofoldSaver {
    /// Whether the Twofold on this Mac has the service: versions up to 1.4 don't.
    static var isOffered: Bool { FileShower.offers(Twofold.saveService) }

    private static let kept = AppPaths.supportDir.appendingPathComponent("Sent to Twofold", isDirectory: true)
    private static let keptFor: TimeInterval = 24 * 60 * 60

    /// True once Twofold has the file. `from`: the page's address, kept on the file as a download's is, which Twofold
    /// shows; nil for a page in an incognito window.
    static func save(_ data: Data, name: String, from: String?) -> Bool {
        removeOld()
        // Each in a folder of its own, so two pages with one title both keep their name.
        let folder = kept.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let file = folder.appendingPathComponent(name)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: file)
        } catch {
            CraLog.note("save to Twofold: the file couldn't be written: \(error.localizedDescription)")
            return false
        }
        if let from { setWhereFroms([from], on: file.path) }
        guard FileShower.perform(Twofold.saveService, [file]) else {
            CraLog.note("save to Twofold: the service couldn't run")
            try? FileManager.default.removeItem(at: folder)
            return false
        }
        return true
    }

    /// Files Twofold has had for a day go: at launch and before each save.
    static func removeOld(now: Date = Date()) {
        let keys: [URLResourceKey] = [.creationDateKey]
        for folder in (try? FileManager.default.contentsOfDirectory(at: kept, includingPropertiesForKeys: keys)) ?? [] {
            guard let made = try? folder.resourceValues(forKeys: Set(keys)).creationDate, now.timeIntervalSince(made) > keptFor else { continue }
            try? FileManager.default.removeItem(at: folder)
        }
    }

    private static func setWhereFroms(_ addresses: [String], on path: String) {
        guard let data = try? PropertyListSerialization.data(fromPropertyList: addresses, format: .binary, options: 0) else { return }
        _ = data.withUnsafeBytes { setxattr(path, "com.apple.metadata:kMDItemWhereFroms", $0.baseAddress, data.count, 0, 0) }
    }
}
