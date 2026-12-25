import Foundation

/// A site's two-factor setup code: the `otpauth://` address its QR code holds, which macOS hands to the Mac's passwords
/// app. The address holds the secret, so it is never logged or kept.
public struct VerificationCodeSetup: Equatable, Sendable {
    public let url: URL
    /// Whose codes these are, as the address names it: the issuer, or the account without one.
    public let name: String

    public init?(_ text: String) {
        guard let parts = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              parts.scheme?.lowercased() == "otpauth", ["totp", "hotp"].contains(parts.host?.lowercased() ?? ""),
              let url = parts.url, let items = parts.queryItems,
              items.contains(where: { $0.name.lowercased() == "secret" && !($0.value ?? "").isEmpty }) else { return nil }
        let label = parts.path.drop { $0 == "/" }.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        let issuer = items.first { $0.name.lowercased() == "issuer" }?.value?.trimmingCharacters(in: .whitespaces)
        let name = [issuer, label.first, label.last].compactMap { $0 }.first { !$0.isEmpty } ?? ""
        self.url = url
        self.name = String(name.filter { !$0.isNewline }.prefix(60))
    }

    /// The one setup code among what the page's QR codes hold: nil with none, or with two different ones to choose from.
    public static func only(in texts: [String]) -> VerificationCodeSetup? {
        let found = texts.compactMap(VerificationCodeSetup.init)
        guard let first = found.first, found.allSatisfy({ $0 == first }) else { return nil }
        return first
    }
}
