import Foundation

/// The Mac's sidebar on the phone through CloudKit (docs/sync-cloudkit.md, "The iPhone"): a Mac syncs through records in
/// the person's own iCloud private database (CloudSync), which reach a phone with iCloud Drive off on either device. The
/// phone fetches only the records it shows, never the easels, and keeps a copy to open on. It writes one record of its
/// own, its requests (PhonePins), and never the Mac's. Beside the zone it still reads the iCloud Documents container,
/// where an older Cra on a Mac keeps the bundle, and shows the newer of the two.
public enum MobileCloudZone {
    /// The files of the Mac's bundle the phone shows; the manifest is fetched before them.
    public static let files = [SettingsSync.sidebarName, SettingsSync.settingsName]

    /// The name of the record a file of the bundle is in. `hash`: SHA-256 hex, as on the Mac.
    public static func recordName(_ path: String, hash: (Data) -> String) -> String {
        path == SettingsSync.manifestName ? CloudSync.manifestRecordName : CloudSync.recordName(path: path, hash: hash)
    }

    /// Whether `files` are the ones `manifest` names. A Mac may save its next bundle between the phone's two requests, and
    /// a sidebar is never kept beside another bundle's manifest.
    public static func isWhole(manifest: Data, files: [String: Data], hash: (Data) -> String) -> Bool {
        let listed = CloudSync.listedFiles(manifest)
        return self.files.allSatisfy { path in listed[path] != nil && files[path].map(hash) == listed[path] }
    }

    public enum Source: Equatable, Sendable { case zone, documents }

    /// Which copy of the Mac's sidebar the phone shows, by when each was written: nil for a place that holds none.
    /// `hasDocuments`: the container holds a sidebar, though its manifest may not be on the phone yet.
    public static func source(zone: Date?, documents: Date?, hasDocuments: Bool) -> Source? {
        guard let zone else { return hasDocuments ? .documents : nil }
        guard hasDocuments, let documents else { return .zone }
        return zone.isAtOrAfter(documents) ? .zone : .documents
    }

    /// The folder with a Mac's bundle in one picked on the phone: the Mac makes a `Cram` folder in the folder chosen there,
    /// and either may be picked here. Nil when neither `holds` a manifest.
    public static func bundleFolder(picked: URL, holds: (URL) -> Bool) -> URL? {
        [picked.appendingPathComponent(SettingsSync.folderName, isDirectory: true), picked].first(where: holds)
    }

    /// Whether the phone sends its requests: they changed since it last did, and there is something to say. A phone that
    /// never asked for anything makes no record.
    public static func sends(_ pins: PhonePins, hash: String, lastSent: String?) -> Bool {
        hash != lastSent && !(lastSent == nil && pins.requests.isEmpty)
    }

    /// One phone's requests from every folder it keeps them in, each once: a folder that wasn't there at the last write
    /// (iCloud Drive off for a while) adds what only it holds.
    public static func union(_ all: [PhonePins]) -> PhonePins {
        var seen = Set<UUID>()
        return PhonePins(requests: all.flatMap(\.requests).filter { seen.insert($0.id).inserted }.sorted { $0.createdAt < $1.createdAt })
    }

    /// Whether this build may make a CKContainer, which stops the app in one signed without CloudKit. iOS doesn't tell an
    /// app its entitlements, so the profile inside it says (`embedded.mobileprovision`): one made for another account, as
    /// sideloading tools do, grants no container of Cra's. The App Store takes the profile out (nil), and its builds are
    /// signed with iOS/Support/Cra.entitlements.
    public static func mayUseCloudKit(profile: Data?) -> Bool {
        guard let profile else { return true }
        guard let start = profile.range(of: Data("<?xml".utf8)),
              let end = profile.range(of: Data("</plist>".utf8), in: start.lowerBound..<profile.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: profile.subdata(in: start.lowerBound..<end.upperBound), format: nil),
              let entitlements = (plist as? [String: Any])?["Entitlements"] as? [String: Any] else { return false }
        func strings(_ key: String) -> [String] {
            (entitlements[key] as? [String]) ?? (entitlements[key] as? String).map { [$0] } ?? []
        }
        return CloudSync.signedForCloudKit(containers: strings(CloudSync.containersEntitlement), services: strings(CloudSync.servicesEntitlement))
    }
}
