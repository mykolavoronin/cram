import CryptoKit
import Foundation

/// The key that passwords and history are encrypted with before they leave this Mac (SyncMacFile.encrypted): the sync
/// code (SyncCode), 128 random bits. Each file kind has its own AES-256-GCM key, from the code by HKDF-SHA256, and a file
/// opens only under the name it was sealed for. The code is never in the sync folder nor in iCloud: the person copies it
/// to the other Mac.
struct SyncVault: Equatable, Sendable {
    private let secret: [UInt8]

    /// A new code.
    init() {
        var random = SystemRandomNumberGenerator()
        secret = (0..<SyncCode.byteCount).map { _ in UInt8.random(in: .min ... .max, using: &random) }
    }

    /// A code as typed; nil when it isn't one, or has a slip in it.
    init?(code: String) {
        guard let bytes = SyncCode.bytes(code, check: Self.check) else { return nil }
        secret = bytes
    }

    var code: String { SyncCode.text(secret, check: Self.check) }

    private static func check(_ bytes: [UInt8]) -> [UInt8] { Array(SHA256.hash(data: Data(bytes))) }

    private func key(_ use: String, bytes: Int = 32) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: secret), salt: Data("Cra sync 1".utf8), info: Data(use.utf8), outputByteCount: bytes)
    }

    /// Names the code without telling anything of it, so a Mac can say that another one uses a different code.
    var id: String { key("id", bytes: 8).withUnsafeBytes { $0.map { String(format: "%02x", $0) }.joined() } }

    private struct Envelope: Codable {
        var version = 1
        var key: String
        var box: Data
    }

    /// `name`: the file's, or what the bytes are kept as on this Mac.
    func seal(_ plain: Data, name: String) -> Data? {
        guard let small = try? (plain as NSData).compressed(using: .lzfse) as Data,
              let box = try? AES.GCM.seal(small, using: key(Self.use(name)), authenticating: Data(name.utf8)).combined else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try? encoder.encode(Envelope(key: id, box: box))
    }

    /// nil for another code's file, one that was changed, and one under another name.
    func open(_ data: Data, name: String) -> Data? {
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data), envelope.version == 1, envelope.key == id,
              let box = try? AES.GCM.SealedBox(combined: envelope.box),
              let small = try? AES.GCM.open(box, using: key(Self.use(name)), authenticating: Data(name.utf8)) else { return nil }
        return try? (small as NSData).decompressed(using: .lzfse) as Data
    }

    private static func use(_ name: String) -> String { SyncMacFile.parse(name)?.kind.rawValue ?? name }

    /// Whose code a file was sealed with (`id`); nil when it is no such file.
    static func id(of data: Data) -> String? { (try? JSONDecoder().decode(Envelope.self, from: data))?.key }

    // MARK: On this Mac

    /// Bytes kept in the data folder, sealed with the key this Mac's saved passwords have (SafeStorage.key), so they are
    /// no easier to read there than those.
    static func sealLocally(_ plain: Data, key: Data, name: String) -> Data? {
        try? AES.GCM.seal(plain, using: localKey(key), authenticating: Data(name.utf8)).combined
    }

    static func openLocally(_ data: Data, key: Data, name: String) -> Data? {
        guard let box = try? AES.GCM.SealedBox(combined: data) else { return nil }
        return try? AES.GCM.open(box, using: localKey(key), authenticating: Data(name.utf8))
    }

    private static func localKey(_ key: Data) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: key), salt: Data("Cra sync local 1".utf8), info: Data(), outputByteCount: 32)
    }
}

/// A file of the data folder sealed for this Mac. `keys`: the key it is written with, then ones it may still have (the
/// mock key, on a Mac whose passwords moved to the Keychain since: SafeStorage.prepare).
struct SyncLocalFile: Sendable {
    enum Found: Equatable {
        case none, open(Data)
        /// There, but not with the keys this Mac has.
        case locked
    }

    let url: URL

    func read(keys: [Data]) -> Found {
        guard let data = try? Data(contentsOf: url) else { return FileManager.default.fileExists(atPath: url.path) ? .locked : .none }
        for key in keys {
            if let plain = SyncVault.openLocally(data, key: key, name: url.lastPathComponent) { return .open(plain) }
        }
        return .locked
    }

    @discardableResult
    func write(_ plain: Data, key: Data) -> Bool {
        guard let sealed = SyncVault.sealLocally(plain, key: key, name: url.lastPathComponent) else { return false }
        return Self.write(sealed, to: url)
    }

    static func write(_ data: Data, to url: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            return true
        } catch {
            return false
        }
    }
}
