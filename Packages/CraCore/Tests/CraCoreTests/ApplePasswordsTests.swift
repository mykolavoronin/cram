import CoreGraphics
import Foundation
import Testing
@testable import CraCore

/// Apple's Passwords app in Cra: the key's place in a sign-in field, what a build without Apple's entitlement leaves
/// out, and two-factor setup codes.
@Suite struct ApplePasswordsTests {
    // MARK: The key

    /// The page counts from its top left in CSS pixels; its view counts points from the bottom left.
    @Test func theKeySitsWhereThePageSays() {
        let spot = SignInField.Spot(x: 300, y: 100, ratio: 2)
        #expect(spot.frame(side: 22, in: CGSize(width: 800, height: 600), scale: 2) == CGRect(x: 289, y: 489, width: 22, height: 22))
        #expect(spot.frame(side: 22, in: CGSize(width: 800, height: 600), scale: 2, flipped: true) == CGRect(x: 289, y: 89, width: 22, height: 22))
    }

    /// A page zoomed to 150 % on a 2x screen has a pixel ratio of 3.
    @Test func theKeyFollowsThePagesZoom() {
        let spot = SignInField.Spot(x: 300, y: 100, ratio: 3)
        #expect(spot.frame(side: 22, in: CGSize(width: 800, height: 600), scale: 2) == CGRect(x: 439, y: 439, width: 22, height: 22))
    }

    @Test func noKeyHalfOutsideThePage() {
        let size = CGSize(width: 800, height: 600)
        #expect(SignInField.Spot(x: 300, y: 5, ratio: 2).frame(side: 22, in: size, scale: 2) == nil)
        #expect(SignInField.Spot(x: 795, y: 100, ratio: 2).frame(side: 22, in: size, scale: 2) == nil)
        #expect(SignInField.Spot(x: 300, y: 100, ratio: 0).frame(side: 22, in: size, scale: 2) == nil)
    }

    @Test func whatAWatchAnswers() {
        #expect(SignInField.Change(answer: #"{"x":284,"y":15,"ratio":2}"#) == .show(.init(x: 284, y: 15, ratio: 2)))
        #expect(SignInField.Change(answer: "") == .hide)
        #expect(SignInField.Change(answer: "ended") == .ended)
        #expect(SignInField.Change(answer: nil) == .ended, "the document went")
        #expect(SignInField.Change(answer: "{") == .hide)
    }

    /// The last answer goes back in as a string literal, quotes and all.
    @Test func theLastAnswerIsQuoted() {
        #expect(SignInField.watch(last: "").contains(#"const last = "","#))
        #expect(SignInField.watch(last: #"{"x":1}"#).contains(#"const last = "{\"x\":1}","#))
    }

    @Test func theSettingIsOnUntilTurnedOff() throws {
        #expect(AppSettings().passwordsKey)
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8)).passwordsKey)
        var s = AppSettings()
        s.passwordsKey = false
        #expect(try !JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(s)).passwordsKey)
        #expect(UsageStats.reportedSettings.contains("passwordsKey"))
    }

    // MARK: The extension

    /// macOS kills the extension's helper in a browser without the entitlement, so such a build links no manifest for it.
    @Test func onlyAnEntitledBuildReachesTheExtensionsHelper() {
        #expect(ApplePasswords.leftOut(hasEntitlement: true).isEmpty)
        #expect(ApplePasswords.leftOut(hasEntitlement: false) == ["com.apple.passwordmanager.json"])
    }

    /// Without the entitlement the extension can't connect, installed or not: the key always opens macOS's panel.
    @Test(arguments: [true, false], [true, false])
    func aBuildWithoutTheEntitlementNeverOffersTheExtension(installed: Bool, declined: Bool) {
        #expect(ApplePasswords.keyRole(hasEntitlement: false, installed: installed, isOn: installed, canOffer: true, declined: declined) == .panel)
    }

    @Test func anEntitledBuildOffersTheExtensionOnce() {
        func role(installed: Bool = false, isOn: Bool = false, canOffer: Bool = true, declined: Bool = false) -> ApplePasswords.KeyRole {
            ApplePasswords.keyRole(hasEntitlement: true, installed: installed, isOn: isOn, canOffer: canOffer, declined: declined)
        }
        #expect(role() == .offersExtension)
        #expect(role(declined: true) == .panel)
        #expect(role(canOffer: false) == .panel, "a Little Window or incognito")
        #expect(role(installed: true) == .panel, "turned off by the person")
        #expect(role(installed: true, isOn: true) == .none, "it has its own list at the field")
        #expect(role(installed: true, isOn: true, declined: true) == .none)
    }

    @Test func theExtensionsSetupPage() {
        #expect(ApplePasswords.extensionSetupPage() == "chrome-extension://pejdijmoenmkgeppbflobdenhhabjlaj/page_popup.html?popupWindow=1")
    }

    // MARK: Two-factor setup

    @Test func aSetupCodeNamesItsSite() {
        #expect(VerificationCodeSetup("otpauth://totp/GitHub:ada?secret=JBSWY3DPEHPK3PXP&issuer=GitHub")?.name == "GitHub")
        #expect(VerificationCodeSetup("otpauth://totp/Example%20Bank:ada@example.com?secret=JBSWY3DPEHPK3PXP")?.name == "Example Bank")
        #expect(VerificationCodeSetup("otpauth://totp/ada@example.com?secret=JBSWY3DPEHPK3PXP")?.name == "ada@example.com")
        #expect(VerificationCodeSetup("OTPAUTH://TOTP/?secret=JBSWY3DPEHPK3PXP")?.name == "")
    }

    @Test func otherQRCodesAreNoSetup() {
        for text in ["https://example.com/?secret=a", "otpauth://totp/GitHub:ada", "otpauth://totp/GitHub:ada?secret=",
                     "otpauth-migration://offline?data=abc", "WIFI:S:home;;", ""] {
            #expect(VerificationCodeSetup(text) == nil, "\(text)")
        }
    }

    @Test func twoDifferentCodesAreNotGuessedBetween() {
        let one = "otpauth://totp/A:ada?secret=JBSWY3DPEHPK3PXP", two = "otpauth://totp/B:ada?secret=KRSXG5CTMVRXEZLU"
        #expect(VerificationCodeSetup.only(in: ["https://example.com", one])?.name == "A")
        #expect(VerificationCodeSetup.only(in: [one, one])?.name == "A")
        #expect(VerificationCodeSetup.only(in: [one, two]) == nil)
        #expect(VerificationCodeSetup.only(in: []) == nil)
    }
}
