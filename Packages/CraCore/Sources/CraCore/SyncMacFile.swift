import Foundation

/// What syncs between Macs beside the bundle, each Mac in a file of its own (`mac-<kind>-<device>.json`), as each iPhone
/// has for its pins (PhonePins): two Macs never write the same file, so a provider has nothing to keep two copies of. Every
/// Mac reads the others' and merges them into its own. No file is in the bundle's manifest: an older Cra and the iPhone,
/// which take only a bundle whose every file they know, see nothing of them.
public enum SyncMacFile: String, CaseIterable, Sendable {
    case boosts, archive
    /// Encrypted with the sync code (SyncCode).
    case passwords, history

    /// The kinds that leave a Mac only encrypted.
    public static let encrypted: [SyncMacFile] = [.passwords, .history]

    public func name(device: String) -> String { "mac-\(rawValue)-\(device).json" }

    /// The kind and the Mac of a name in the sync folder; nil for any other name.
    public static func parse(_ name: String) -> (kind: SyncMacFile, device: String)? {
        guard name.hasPrefix("mac-"), name.hasSuffix(".json") else { return nil }
        let core = name.dropFirst(4).dropLast(5)
        guard let dash = core.firstIndex(of: "-"), let kind = SyncMacFile(rawValue: String(core[..<dash])) else { return nil }
        let device = String(core[core.index(after: dash)...])
        guard !device.isEmpty, device.count <= 64, device.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }) else { return nil }
        return (kind, device)
    }

    /// Whose file of its own a path beside the bundle is, for CloudKit, which carries each as a record of that device's
    /// (CloudSyncMirror); nil for the bundle's files and any other. The iPhone's pins have a way of their own (PhonePins).
    public static func deviceOfOwnFile(_ path: String) -> String? { parse(path)?.device }

    /// Every path `device` may have a file of its own at.
    public static func ownFiles(of device: String) -> [String] { allCases.map { $0.name(device: device) } }

    /// The file an iCloud placeholder (`.<name>.icloud`) stands for.
    public static func name(placeholder: String) -> String? {
        guard placeholder.hasPrefix("."), placeholder.hasSuffix(".icloud") else { return nil }
        let name = String(placeholder.dropFirst().dropLast(7))
        return parse(name) == nil ? nil : name
    }
}
