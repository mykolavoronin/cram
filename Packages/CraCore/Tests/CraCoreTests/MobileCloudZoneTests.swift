import Foundation
import Testing
@testable import CraCore

/// The Mac's sidebar on the phone through CloudKit (MobileCloudZone): what it fetches, which copy it shows and when it
/// may ask CloudKit at all.
struct MobileCloudZoneTests {
    /// Stands in for SHA-256.
    private static func hash(_ data: Data) -> String { "h" + data.base64EncodedString() }

    private static func manifest(_ files: [String: Data]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(SyncManifest(device: "Studio", deviceID: "studio", writtenAt: Date(timeIntervalSince1970: 0),
                                               files: files.mapValues(hash)))
    }

    @Test func thePhoneAsksForTheRecordsTheMacSaves() {
        for path in MobileCloudZone.files + [SettingsSync.manifestName] {
            let kind: CloudSyncRecord.Kind = path == SettingsSync.manifestName ? .manifest : .file
            let saved = CloudSyncRecord(kind: kind, path: path, hash: "", hashing: Self.hash)
            #expect(MobileCloudZone.recordName(path, hash: Self.hash) == saved.name)
        }
        #expect(!CloudSync.isBundlePath(PhonePins.fileName(device: "a-phone")), "a phone's record is no file of the Mac's bundle, so no Mac deletes it")
    }

    @Test func aSidebarIsKeptOnlyWithItsOwnManifest() throws {
        let files = [SettingsSync.sidebarName: Data("one".utf8), SettingsSync.settingsName: Data("set".utf8), SettingsSync.keybindingsName: Data("k".utf8)]
        let manifest = try Self.manifest(files)
        var fetched = files
        fetched[SettingsSync.keybindingsName] = nil
        #expect(MobileCloudZone.isWhole(manifest: manifest, files: fetched, hash: Self.hash), "the shortcuts aren't fetched, nor waited for")
        fetched[SettingsSync.sidebarName] = Data("two".utf8)
        #expect(!MobileCloudZone.isWhole(manifest: manifest, files: fetched, hash: Self.hash), "the Mac's next sidebar")
        fetched[SettingsSync.sidebarName] = nil
        #expect(!MobileCloudZone.isWhole(manifest: manifest, files: fetched, hash: Self.hash))
        #expect(!MobileCloudZone.isWhole(manifest: Data("{}".utf8), files: files, hash: Self.hash), "a manifest that names nothing")
    }

    @Test func theNewerCopyIsShown() {
        let early = Date(timeIntervalSince1970: 100), late = Date(timeIntervalSince1970: 200)
        let cases: [(zone: Date?, documents: Date?, hasDocuments: Bool, source: MobileCloudZone.Source?)] = [
            (nil, nil, false, nil),
            (nil, late, true, .documents),
            (nil, nil, true, .documents),
            (early, nil, false, .zone),
            (early, nil, true, .zone),
            (early, late, true, .documents),
            (late, early, true, .zone),
            (late, late, true, .zone),
        ]
        for c in cases {
            #expect(MobileCloudZone.source(zone: c.zone, documents: c.documents, hasDocuments: c.hasDocuments) == c.source, "\(c)")
        }
    }

    /// On the Mac a folder is chosen and Cra makes its own inside it; on the phone either may be tapped.
    @Test func eitherTheChosenFolderOrCrasInsideItIsTaken() {
        let chosen = URL(fileURLWithPath: "/Drive/Sync", isDirectory: true), own = chosen.appendingPathComponent(SettingsSync.folderName, isDirectory: true)
        #expect(MobileCloudZone.bundleFolder(picked: chosen) { $0 == own } == own)
        #expect(MobileCloudZone.bundleFolder(picked: own) { $0 == own } == own)
        #expect(MobileCloudZone.bundleFolder(picked: chosen) { _ in false } == nil, "a folder no Mac syncs into")
    }

    @Test func requestsAreSentOnceAndTheLastOneDroppedIsSentToo() {
        let some = PhonePins(requests: [.unpin(tabID: UUID(), at: Date(timeIntervalSince1970: 1))]), none = PhonePins()
        #expect(!MobileCloudZone.sends(none, hash: "none", lastSent: nil), "nothing ever asked: no record")
        #expect(MobileCloudZone.sends(some, hash: "some", lastSent: nil))
        #expect(!MobileCloudZone.sends(some, hash: "some", lastSent: "some"))
        #expect(MobileCloudZone.sends(none, hash: "none", lastSent: "some"), "handled: the record empties")
    }

    @Test func aRequestInTwoFoldersIsOneRequest() {
        let a = PhonePins.Request.unpin(tabID: UUID(), at: Date(timeIntervalSince1970: 1))
        let b = PhonePins.Request.unpin(tabID: UUID(), at: Date(timeIntervalSince1970: 2))
        #expect(MobileCloudZone.union([PhonePins(requests: [b]), PhonePins(requests: [a, b])]).requests == [a, b])
        #expect(MobileCloudZone.union([]).requests.isEmpty)
    }

    @Test func cloudKitOnlyInABuildWhoseProfileGrantsIt() throws {
        func profile(_ entitlements: [String: Any]) throws -> Data {
            let plist = try PropertyListSerialization.data(fromPropertyList: ["Entitlements": entitlements], format: .xml, options: 0)
            // A profile is the plist inside a signature.
            return Data([0x30, 0x80, 0xFF]) + plist + Data([0x00, 0xA0, 0xFE])
        }
        let containers = CloudSync.containersEntitlement, services = CloudSync.servicesEntitlement
        #expect(MobileCloudZone.mayUseCloudKit(profile: nil), "from the App Store")
        #expect(MobileCloudZone.mayUseCloudKit(profile: try profile([containers: [CloudSync.containerID], services: "*"])))
        #expect(MobileCloudZone.mayUseCloudKit(profile: try profile([containers: [CloudSync.containerID], services: ["CloudKit"]])))
        #expect(!MobileCloudZone.mayUseCloudKit(profile: try profile([containers: ["iCloud.someone.else"], services: "*"])), "signed for another account")
        #expect(!MobileCloudZone.mayUseCloudKit(profile: try profile([:])))
        #expect(!MobileCloudZone.mayUseCloudKit(profile: Data("no plist".utf8)))
    }

    /// The iPhone app claims CloudKit beside the Documents container, or its fetches would stop the app.
    @Test func theIPhoneAppIsSignedForCloudKit() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("iOS/Support/Cra.entitlements"))
        let plist = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(CloudSync.signedForCloudKit(containers: plist[CloudSync.containersEntitlement] as? [String] ?? [],
                                            services: plist[CloudSync.servicesEntitlement] as? [String] ?? []))
        #expect((plist[CloudSync.servicesEntitlement] as? [String])?.contains("CloudDocuments") == true, "an older Cra's Mac still syncs there")
    }
}
