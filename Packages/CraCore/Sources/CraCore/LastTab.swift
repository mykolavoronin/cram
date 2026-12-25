import Foundation

/// "Continue with this tab?" (Elena, 25 Dec 2026, not in Arc): the page a device showed last, for the person's other
/// devices to offer when they come to one of those next. Each device writes only its own `last-tab-<device>.json` beside
/// the Mac's sync bundle, as a phone does its pins (`PhonePins`), so two never write the same file and an older Cra
/// ignores it. Only web pages go, never one in an incognito window or tab.
public struct LastTab: Codable, Equatable, Sendable {
    public enum Device: String, Codable, Sendable { case mac, phone, pad }

    public static let currentVersion = 1
    public static let filePrefix = "last-tab-"

    public var version: Int
    public var url: String
    public var title: String
    public var device: Device
    /// When the page was last in front of someone there.
    public var usedAt: Date

    /// Nil for a page that isn't offered: an incognito one, or one another device can't open (`HandoffPage`).
    public init?(address: String, title: String, device: Device, offTheRecord: Bool, usedAt: Date) {
        guard let url = HandoffPage.url(for: address, offTheRecord: offTheRecord) else { return nil }
        self.init(url: url.absoluteString, title: HandoffPage.title(title, of: url), device: device, usedAt: usedAt)
    }

    private init(url: String, title: String, device: Device, usedAt: Date) {
        version = Self.currentVersion
        self.url = url
        self.title = title
        self.device = device
        self.usedAt = usedAt
    }

    /// Written over the last page when the question is turned off on a device, so the folder keeps no page of it.
    public static func nothing(device: Device, at: Date) -> LastTab { LastTab(url: "", title: "", device: device, usedAt: at) }

    // MARK: The file

    public static func fileName(device: String) -> String { "\(filePrefix)\(device).json" }

    /// Whether a name in the sync folder is a device's file: `last-tab-<letters, digits, dashes>.json`.
    public static func isFileName(_ name: String) -> Bool {
        guard name.hasPrefix(filePrefix), name.hasSuffix(".json") else { return false }
        let device = name.dropFirst(filePrefix.count).dropLast(5)
        return !device.isEmpty && device.count <= 64 && device.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }

    /// The other devices' files among a folder's names, those iCloud hasn't downloaded (`.<name>.icloud`) included.
    public static func others(in names: [String], own device: String) -> [String] {
        let files = names.compactMap { name -> String? in
            let file = name.hasPrefix(".") && name.hasSuffix(".icloud") ? String(name.dropFirst().dropLast(7)) : name
            return isFileName(file) ? file : nil
        }
        return Set(files).subtracting([fileName(device: device)]).sorted()
    }

    /// Nil for a file this Cra can't read, a newer one's, or one that holds no page.
    public init?(file: Data) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let read = try? decoder.decode(LastTab.self, from: file), read.version <= Self.currentVersion,
              HandoffPage.url(for: read.url, offTheRecord: false) != nil else { return nil }
        self = read
    }

    public var file: Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try? encoder.encode(self)
    }

    // MARK: The question

    /// "Continue from your iPhone?", over the page's title on the iPhone's card.
    public var question: String {
        switch device {
        case .mac: L10n.tr("Continue from your Mac?")
        case .phone: L10n.tr("Continue from your iPhone?")
        case .pad: L10n.tr("Continue from your iPad?")
        }
    }

    /// The same with the page's title in it, for the Mac's one-line toast.
    public var sentence: String {
        switch device {
        case .mac: L10n.tr("Continue with “\(shortTitle)” from your other Mac?")
        case .phone: L10n.tr("Continue with “\(shortTitle)” from your iPhone?")
        case .pad: L10n.tr("Continue with “\(shortTitle)” from your iPad?")
        }
    }

    private var shortTitle: String {
        title.count > 40 ? title.prefix(39).trimmingCharacters(in: .whitespaces) + "…" : title
    }
}

/// When a device asks "Continue from your iPhone?": someone has just come to it, and the page they had on another device
/// was in front of them there since they last used this one, not long ago. It never opens a page by itself.
public struct ContinueTabQuestion: Equatable, Sendable {
    /// How long ago the other device may have been used. The person moves within a minute or so; the rest is for a
    /// shared folder, which can take minutes to bring the file.
    public static let recent: TimeInterval = 5 * 60
    /// The other device's clock may run a little ahead.
    static let clockSkew: TimeInterval = 60
    /// A page asked about isn't asked about again for this long, whatever the answer was.
    public static let restsAfterAsking: TimeInterval = 30 * 60
    /// When the other devices' files are looked at after someone came to this one: the file may still be on its way.
    public static let looks: [TimeInterval] = [0, 3, 8, 15, 30]
    /// How long the question stays up unanswered.
    public static let staysUp: TimeInterval = 20
    /// A Mac left with Cra in front: this long with no key, click or scroll, and the next one is someone coming back.
    public static let awayAfter: TimeInterval = 30
    /// A page read without a break is written again this often, so its time stays recent.
    public static let writesAgainAfter: TimeInterval = 2 * 60

    /// When this device was last used, nil since launch.
    private var leftAt: Date?
    private var asked: [String: Date] = [:]

    public init() {}

    public mutating func left(at date: Date) { leftAt = date }

    /// The page to ask about now, nil for none; one returned counts as asked. `showing`: the address in front here.
    public mutating func ask(_ tabs: [LastTab], showing: String?, now: Date) -> LastTab? {
        guard let tab = tabs.max(by: { $0.usedAt < $1.usedAt }), tab.url != showing else { return nil }
        let age = now.timeIntervalSince(tab.usedAt)
        guard age <= Self.recent, age >= -Self.clockSkew else { return nil }
        // Used here after it was used there: they are moving the other way, or only switched apps.
        if let leftAt, tab.usedAt.isAtOrBefore(leftAt) { return nil }
        asked = asked.filter { now.timeIntervalSince($0.value) < Self.restsAfterAsking }
        guard asked[tab.url] == nil else { return nil }
        asked[tab.url] = now
        return tab
    }
}
