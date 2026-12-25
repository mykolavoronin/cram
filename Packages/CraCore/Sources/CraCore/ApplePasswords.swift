import CoreGraphics
import Foundation

/// Apple's Passwords app in Cra. Two ways lead to it, and a build can lack the first:
///
/// - Apple's iCloud Passwords extension, which lists the site's logins under the field. macOS starts its helper only for
///   a browser on Apple's list or one signed with Apple's managed browser entitlement (`PasskeyAccess`); in any other
///   browser it kills the helper as it starts. A build without the entitlement can't use it. Dia 1.63 is signed with it
///   and leans on this same extension: its app names the extension and its setup page.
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

    /// What the key in a sign-in field is for. A build signed with the entitlement gets Apple's extension by itself; any
    /// other never hears of it, as it couldn't connect there.
    public enum KeyRole: Equatable, Sendable {
        /// A click opens macOS's panel.
        case panel
        /// A click offers the extension, until the person says Not Now.
        case offersExtension
        /// No key: the extension puts its own list at the field.
        case none
    }

    /// `installed` and `isOn`: the extension in the page's profile, an incognito page's counting only where it is allowed.
    /// `canOffer`: a tab of a browser window outside incognito, where the store's page can open.
    public static func keyRole(hasEntitlement: Bool, installed: Bool, isOn: Bool, canOffer: Bool, declined: Bool) -> KeyRole {
        guard hasEntitlement else { return .panel }
        if isOn { return .none }
        return installed || !canOffer || declined ? .panel : .offersExtension
    }

    /// Apple's iCloud Passwords extension in the Chrome Web Store.
    public static let extensionID = "pejdijmoenmkgeppbflobdenhhabjlaj"

    /// The extension's page that asks for the 6-digit code macOS shows, as a page of its own: its toolbar popup closes as
    /// macOS's code comes up. Arc and Dia open the same address.
    public static func extensionSetupPage(id: String = extensionID) -> String {
        "chrome-extension://\(id)/page_popup.html?popupWindow=1"
    }

    /// The key's side in points, and its glyph's size.
    public static let keySide: CGFloat = 22
    public static let glyphSize: CGFloat = 12
}
