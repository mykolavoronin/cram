import CoreGraphics
import Foundation

/// Apple's Passwords app in Cra. Two ways lead to it, and a build can lack the first:
///
/// - Apple's iCloud Passwords extension, which lists the site's logins under the field. macOS starts its helper only for
///   a browser on Apple's list or one signed with Apple's managed browser entitlement (`PasskeyAccess`); in any other
///   browser it kills the helper as it starts. A build without the entitlement can't use it.
/// - macOS's own Passwords panel (Edit ▸ AutoFill ▸ Passwords…), which needs no entitlement, only an
///   app macOS knows as a browser (scripts/dev.sh's CraDev isn't one, so its password fields get no panel): the person picks a login
///   there and macOS types it into the field, so Cra never sees it. The key in a sign-in field opens it.
public enum ApplePasswords {
    /// macOS's own rows in the Edit menu, by identifier (macOS 27.3): their titles follow the Mac's language.
    public static let autoFillMenuID = "_NSMenuItemAutoFillIdentifier"
    public static let passwordsItemID = "_handleInsertFromPasswordsCommand:"

    public static let appID = "com.apple.Passwords"

    /// The iCloud Passwords extension's native messaging manifest, which macOS keeps in Chrome's system-wide folder.
    public static let extensionHostFile = "com.apple.passwordmanager.json"

    /// Manifests Cra doesn't link: without the entitlement macOS would kill the helper each time the extension connects,
    /// so the extension is told there is none.
    public static func leftOut(hasEntitlement: Bool) -> Set<String> {
        hasEntitlement ? [] : [extensionHostFile]
    }

    /// The key's side in points, and its glyph's size.
    public static let keySide: CGFloat = 22
    public static let glyphSize: CGFloat = 12
}
