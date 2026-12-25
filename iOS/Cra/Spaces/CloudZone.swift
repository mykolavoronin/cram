import CloudKit
import CraCore
import CryptoKit
import Foundation

/// Where the Mac's bundle comes from: CloudKit, a folder shared with the Mac, or one in a UI test.
protocol CloudZoneSource {
    /// The files that are there, by path; one that isn't is left out. Throws when it couldn't be asked.
    func files(_ paths: [String]) async throws -> [String: Data]
    /// This phone's requests, over the ones it saved before.
    func save(_ data: Data, as path: String) async throws
    /// The names of the files there that no manifest lists (`LastTab`), those not on the phone yet included.
    func names() async throws -> [String]
}

/// The phone's copy of the Mac's bundle from the CloudKit zone (`MobileCloudZone` in CraCore), kept in the data folder so
/// the Spaces open on it at once and offline. `refresh` fetches what a Mac saved since and sends this phone's requests.
enum CloudZone {
    /// The folder picked on this phone (`SharedSyncFolder`), else the zone.
    private static var source: CloudZoneSource? { SharedSyncFolder.picked ?? zone }

    /// Nil where CloudKit can't be used: the simulator, a test's own data, a build signed for another account.
    private static let zone: CloudZoneSource? = {
        if let path = LaunchOptions.value("CraZoneDir") { return FolderZone(folder: URL(fileURLWithPath: path, isDirectory: true)) }
        if LaunchOptions.value("CraSyncDir") != nil || LaunchOptions.value("CraDataDir") != nil { return nil }
        #if targetEnvironment(simulator)
        return nil
        #else
        let profile = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision").flatMap { try? Data(contentsOf: $0) }
        return MobileCloudZone.mayUseCloudKit(profile: profile) ? CloudKitZone() : nil
        #endif
    }()

    static var isOn: Bool { source != nil }

    /// The copy, and this phone's requests beside it; nil without a zone.
    static var folder: URL? { source == nil ? nil : copyFolder }
    private static var copyFolder: URL { LaunchOptions.dataDirectory.appendingPathComponent("CloudZone", isDirectory: true) }

    static var hasCopy: Bool {
        folder.map { FileManager.default.fileExists(atPath: $0.appendingPathComponent(SettingsSync.manifestName).path) } ?? false
    }

    /// A shared folder was picked, or let go: what came from the place before goes, and this phone's requests are sent anew.
    /// Main thread only.
    static func sourceChanged() {
        sourceNumber += 1
        answered = false
        try? FileManager.default.removeItem(at: copyFolder)
        UserDefaults.standard.removeObject(forKey: sentKey)
    }

    /// iCloud answered in this run of the app, with a Mac's sidebar or without: this phone is signed in. Main thread only.
    private(set) static var answered = false

    /// Counts the changes of source, so an answer from the one before is dropped. Main thread only.
    private static var sourceNumber = 0
    /// Main thread only.
    private static var running = false
    private static var again = false
    private static var waiting: [(Bool) -> Void] = []

    /// Fetches the Mac's sidebar when it changed and sends this phone's requests; `done`, on the main thread, says whether
    /// the copy changed. A call while one runs gets that one's answer, and one more runs after it: a pin picked meanwhile
    /// still goes out. Main thread only.
    static func refresh(_ done: @escaping (Bool) -> Void = { _ in }) {
        guard let source, let folder else { return done(false) }
        waiting.append(done)
        if running { again = true; return }
        running = true
        let asked = sourceNumber
        Task.detached(priority: .userInitiated) {
            let result = await round(source, folder)
            await MainActor.run {
                running = false
                guard asked == sourceNumber else {
                    // Its files may have landed after the copy was dropped: drop them, and ask the new source for everyone.
                    sourceChanged()
                    let callbacks = waiting
                    waiting = []
                    again = false
                    return refresh { changed in callbacks.forEach { $0(changed) } }
                }
                if let result { answered = result.answered }
                let callbacks = waiting
                waiting = []
                callbacks.forEach { $0(result?.changed ?? false) }
                if again {
                    again = false
                    refresh()
                }
            }
        }
    }

    private struct Round { var changed: Bool; var answered: Bool }

    /// Nil when iCloud couldn't be reached: the copy stays, and so does what is known of the account.
    private static func round(_ source: CloudZoneSource, _ folder: URL) async -> Round? {
        do {
            let changed = try await fetch(source, into: folder)
            if hasCopy { try? await sendRequests(source) }
            return Round(changed: changed, answered: true)
        } catch let error as CKError where error.code == .notAuthenticated {
            // Signed out of iCloud: another person's Mac may be next, and this one's tabs go.
            return Round(changed: forget(folder), answered: false)
        } catch {
            return nil
        }
    }

    private static func fetch(_ source: CloudZoneSource, into folder: URL) async throws -> Bool {
        let copy = folder.appendingPathComponent(SettingsSync.manifestName)
        // A Mac may save between the two requests; its next bundle is asked for then.
        for _ in 0..<3 {
            guard let manifest = try await source.files([SettingsSync.manifestName])[SettingsSync.manifestName] else { return forget(folder) }
            if manifest == (try? Data(contentsOf: copy)) { return false }
            let files = try await source.files(MobileCloudZone.files)
            guard MobileCloudZone.isWhole(manifest: manifest, files: files, hash: hash) else { continue }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (path, data) in files { try data.write(to: folder.appendingPathComponent(path), options: .atomic) }
            // Last, so a write cut short is fetched again.
            try manifest.write(to: copy, options: .atomic)
            return true
        }
        return false
    }

    /// The Mac's sync data is gone from iCloud, or the account is: so is the copy. Whether there was one.
    private static func forget(_ folder: URL) -> Bool {
        guard hasCopy else { return false }
        try? FileManager.default.removeItem(at: folder)
        UserDefaults.standard.removeObject(forKey: sentKey)
        return true
    }

    /// The other devices' `last-tab-<device>.json` files.
    static func lastTabs(except device: String) async -> [Data] {
        guard let source, let names = try? await source.names() else { return [] }
        let others = LastTab.others(in: names, own: device)
        guard !others.isEmpty else { return [] }
        return Array(((try? await source.files(others)) ?? [:]).values)
    }

    static func saveLastTab(_ data: Data, as name: String) async { try? await source?.save(data, as: name) }

    private static let sentKey = "CraPhonePinsSent"

    private static func sendRequests(_ source: CloudZoneSource) async throws {
        let (pins, data) = PhonePinsStore.file(in: SyncedSidebar.folders)
        guard let data else { return }
        let sending = Self.hash(data)
        guard MobileCloudZone.sends(pins, hash: sending, lastSent: UserDefaults.standard.string(forKey: sentKey)) else { return }
        try await source.save(data, as: PhonePins.fileName(device: PhonePinsStore.device))
        UserDefaults.standard.set(sending, forKey: sentKey)
    }

    static func hash(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
}

/// The zone a Mac syncs through (CloudKitSyncTransport on the Mac): the same container, zone, record names and fields.
private struct CloudKitZone: CloudZoneSource {
    private let database = CKContainer(identifier: CloudSync.containerID).privateCloudDatabase
    private let zone = CKRecordZone.ID(zoneName: CloudSync.zoneName, ownerName: CKCurrentUserDefaultName)

    /// A sheet waits for the answer: CloudKit's own patience is a week.
    private static let configuration: CKOperation.Configuration = {
        let configuration = CKOperation.Configuration()
        configuration.qualityOfService = .userInitiated
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 60
        return configuration
    }()

    /// No Mac has synced through the zone, or not this file.
    private static func isMissing(_ error: Error) -> Bool {
        [.unknownItem, .zoneNotFound, .userDeletedZone].contains((error as? CKError)?.code)
    }

    private func id(_ path: String) -> CKRecord.ID {
        CKRecord.ID(recordName: MobileCloudZone.recordName(path, hash: CloudZone.hash), zoneID: zone)
    }

    func files(_ paths: [String]) async throws -> [String: Data] {
        let ids = paths.map(id)
        let results: [CKRecord.ID: Result<CKRecord, Error>]
        do {
            results = try await database.configuredWith(configuration: Self.configuration) { try await $0.records(for: ids) }
        } catch where Self.isMissing(error) {
            return [:]
        }
        var files: [String: Data] = [:]
        for (path, id) in zip(paths, ids) {
            do {
                guard let record = try results[id]?.get(), let url = (record[CloudSync.payloadField] as? CKAsset)?.fileURL else { continue }
                files[path] = try Data(contentsOf: url)
            } catch where Self.isMissing(error) {}
        }
        return files
    }

    /// The devices' last tabs don't go through CloudKit yet: none to name.
    func names() async throws -> [String] { [] }

    func save(_ data: Data, as path: String) async throws {
        guard !LastTab.isFileName(path) else { return }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("cra-pins-\(UUID().uuidString)")
        try data.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let record = CKRecord(recordType: CloudSync.fileRecordType, recordID: id(path))
        record.encryptedValues[CloudSync.pathField] = path as NSString
        record.encryptedValues[CloudSync.hashField] = CloudZone.hash(data) as NSString
        record[CloudSync.payloadField] = CKAsset(fileURL: file)
        // Only this phone writes the record, so its latest always goes over what is there.
        let result = try await database.configuredWith(configuration: Self.configuration) {
            try await $0.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys, atomically: true)
        }
        for (_, saved) in result.saveResults { _ = try saved.get() }
    }
}

/// `-CraZoneDir <folder>`: a folder with a Mac's bundle in place of the zone, for a UI test.
private struct FolderZone: CloudZoneSource {
    let folder: URL

    func files(_ paths: [String]) async throws -> [String: Data] {
        var files: [String: Data] = [:]
        for path in paths { files[path] = try? Data(contentsOf: folder.appendingPathComponent(path)) }
        return files
    }

    func names() async throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: folder.path) }

    func save(_ data: Data, as path: String) async throws { try data.write(to: folder.appendingPathComponent(path), options: .atomic) }
}
