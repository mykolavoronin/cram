import Foundation
#if canImport(Security)
import Security
#endif

/// Where the keys to the providers' APIs are (`MaxAPI`), and the ChatGPT sign-in: one text for each `MaxEngine`. A key is
/// never part of the settings, so it can't get into iCloud, a backup of the data folder or a log.
public protocol MaxKeyStore: Sendable {
    /// Which ones there are. Reads no key, so it never asks the person for the Keychain.
    func saved() -> Set<MaxEngine>
    func read(_ engine: MaxEngine) throws -> String?
    func save(_ secret: String, for engine: MaxEngine) throws
    func remove(_ engine: MaxEngine) throws
}

#if canImport(Security)
/// This device's Keychain, on the Mac and the iPhone. The items stay on the device: neither iCloud Keychain nor a backup
/// restored on another device has them.
public struct MaxKeychain: MaxKeyStore {
    public struct Failure: Error, Equatable { public let status: OSStatus }

    let service: String

    /// Each app has its own, so a test build never asks for the installed one's keys.
    public init(service: String = "\(Bundle.main.bundleIdentifier ?? "Cra") AI keys") { self.service = service }

    private func query(_ engine: MaxEngine? = nil) -> [CFString: Any] {
        var query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrSynchronizable: false]
        if let engine { query[kSecAttrAccount] = engine.rawValue }
        return query
    }

    public func saved() -> Set<MaxEngine> {
        var query = query()
        query[kSecMatchLimit] = kSecMatchLimitAll
        query[kSecReturnAttributes] = true
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let items = found as? [[CFString: Any]] else { return [] }
        return Set(items.compactMap { ($0[kSecAttrAccount] as? String).flatMap(MaxEngine.init) })
    }

    public func read(_ engine: MaxEngine) throws -> String? {
        var query = query(engine)
        query[kSecReturnData] = true
        var found: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &found)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = found as? Data else { throw Failure(status: status) }
        return String(data: data, encoding: .utf8)
    }

    public func save(_ secret: String, for engine: MaxEngine) throws {
        let value: [CFString: Any] = [kSecValueData: Data(secret.utf8)]
        var status = SecItemUpdate(query(engine) as CFDictionary, value as CFDictionary)
        if status == errSecItemNotFound {
            let new = query(engine).merging(value) { $1 }.merging([kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
                                                                    kSecAttrLabel: "\(service): \(engine.title)"]) { $1 }
            status = SecItemAdd(new as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw Failure(status: status) }
    }

    public func remove(_ engine: MaxEngine) throws {
        let status = SecItemDelete(query(engine) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure(status: status) }
    }
}
#endif

/// Keys in memory, for tests.
public final class MaxKeysInMemory: MaxKeyStore, @unchecked Sendable {
    private let lock = NSLock()
    private var keys: [MaxEngine: String]

    public init(_ keys: [MaxEngine: String] = [:]) { self.keys = keys }

    private func locked<T>(_ body: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return body() }
    public func saved() -> Set<MaxEngine> { locked { Set(keys.keys) } }
    public func read(_ engine: MaxEngine) -> String? { locked { keys[engine] } }
    public func save(_ secret: String, for engine: MaxEngine) { locked { keys[engine] = secret } }
    public func remove(_ engine: MaxEngine) { locked { keys[engine] = nil } }
}
