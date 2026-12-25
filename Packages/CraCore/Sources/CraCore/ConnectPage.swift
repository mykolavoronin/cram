import Foundation

/// Connect Your Apps (not in Arc; after Dia's page of connected tools): what its rows say and offer, and how the cards of the
/// connected apps fan out over them. The connections themselves are `ConnectedAppsService`.
public enum ConnectPage {
    /// The address its tab holds. The page area shows it there, as a note's or a chat's.
    public static let address = "connect://apps"
    public static let actionID = "connectApps"
    /// The SF Symbol its row in the sidebar shows.
    public static let symbol = "powerplug"
    public static var title: String { L10n.tr("Connect Your Apps") }

    public static func isPage(_ url: String) -> Bool { url == address }

    // MARK: A row

    /// The button at a row's end.
    public enum Offer: Equatable, Sendable {
        case connect, tryAgain, signIn
        /// Being looked at: a spinner, no button.
        case wait
        /// Connected, and disconnected by a click.
        case disconnect

        public var title: String {
            switch self {
            case .connect: L10n.tr("Connect")
            case .tryAgain: L10n.tr("Try Again")
            case .signIn: L10n.tr("Sign In")
            case .wait: L10n.tr("Connecting…")
            case .disconnect: L10n.tr("Disconnect")
            }
        }
    }

    public struct Row: Equatable, Sendable {
        public var offer: Offer
        /// What the button says while the pointer is elsewhere.
        public var word: String
        /// The line under the name: what Cram can see, or what is in the way.
        public var line: String
    }

    public static func row(_ app: ConnectedApp, _ state: ConnectedAppsService.State) -> Row {
        func row(_ offer: Offer, word: String? = nil, line: String? = nil) -> Row { .init(offer: offer, word: word ?? offer.title, line: line ?? app.sees) }
        switch state {
        case .off: return row(.connect)
        case .connecting: return row(.wait)
        case .on: return row(.disconnect, word: L10n.tr("Connected"))
        case .onByItself: return row(.disconnect, word: L10n.tr("Connected for You"))
        case .needsSignIn: return row(.signIn, line: L10n.tr("Sign in on its own site. It connects once you’re in."))
        case .failed(let why): return row(.tryAgain, line: why)
        }
    }

    public static func isOn(_ state: ConnectedAppsService.State) -> Bool { state == .on || state == .onByItself }

    /// What the switch does and what leaves the Mac. `tool`: the one that answers chats, nil until one is picked.
    public static func explanation(tool: String?) -> String {
        guard let tool else {
            return L10n.tr("Cram reads an app here, on the site you’re signed in to, and only when a question needs it. What it reads goes to the AI tool that answers you. It never sends or changes anything, and stays out of incognito windows.")
        }
        return L10n.tr("Cram reads an app here, on the site you’re signed in to, and only when a question needs it. What it reads goes to \(tool) to answer you. It never sends or changes anything, and stays out of incognito windows.")
    }

    /// A question to try with what is connected; nil with nothing connected.
    public static func question(_ on: [ConnectedApp.ID]) -> String? {
        if on.contains(.calendar), on.contains(.gmail) { return L10n.tr("What’s on tomorrow, and which mail needs a reply first?") }
        return ConnectedApp.all.first { on.contains($0.id) }.map { app in
            switch app.id {
            case .gmail: L10n.tr("Which mail needs a reply first?")
            case .calendar: L10n.tr("What’s on tomorrow?")
            case .drive: L10n.tr("Which files changed last?")
            case .github: L10n.tr("Which pull requests are waiting?")
            case .jira: L10n.tr("Which issues are assigned to me?")
            case .confluence: L10n.tr("What’s new in our pages?")
            case .telegram: L10n.tr("Who wrote to me last?")
            case .spotify: L10n.tr("What could I listen to now?")
            }
        }
    }

    // MARK: On an answer

    /// The line over an answer: "Read Gmail and Google Calendar". Nil when no app was read for it.
    public static func used(_ apps: [ConnectedApp.ID]) -> String? {
        guard !apps.isEmpty else { return nil }
        let list = ListFormatter()
        list.locale = L10n.locale
        let names = apps.map { ConnectedApp.app($0).name }
        return L10n.tr("Read \(list.string(from: names) ?? names.joined(separator: ", "))")
    }

    public static func reading(_ app: ConnectedApp.ID) -> String { L10n.tr("Reading \(ConnectedApp.app(app).name)…") }

    // MARK: Its look, in points

    public static let cardSide: CGFloat = 44, rowCard: CGFloat = 28, headHeight: CGFloat = 60, titleSize: CGFloat = 24
    public static let rowInset: CGFloat = 12, buttonHeight: CGFloat = 32, buttonInset: CGFloat = 14, gap: CGFloat = 14
    /// How much green is in a connected app's button.
    public static let onTint: CGFloat = 0.16

    /// Where a card stands in the fan, off its middle: x to the right, y down, turned clockwise in degrees.
    public struct Card: Equatable, Sendable { public let x, y, turn: CGFloat }

    public static func fan(_ n: Int, of count: Int) -> Card {
        let off = CGFloat(n) - CGFloat(max(count, 1) - 1) / 2
        return .init(x: off * 38, y: abs(off) * 2, turn: off * 4)
    }

    /// Where a card comes from and goes to: under the fan, small.
    public static let away = Card(x: 0, y: 16, turn: 0), awayScale: CGFloat = 0.6
}

extension ConnectedApp.ID {
    /// Drawn until the site's own icon is on hand: Cram asks no site for it that nobody visited.
    public var symbol: (name: String, color: String) {
        switch self {
        case .gmail: ("envelope.fill", "#B93A2B")
        case .calendar: ("calendar", "#2F66C4")
        case .drive: ("folder.fill", "#2D7D46")
        case .github: ("chevron.left.forwardslash.chevron.right", "#1C2A33")
        case .jira: ("checklist", "#2F66C4")
        case .confluence: ("doc.text.fill", "#3C5FA8")
        case .telegram: ("paperplane.fill", "#2A86B8")
        case .spotify: ("music.note", "#1E7F45")
        }
    }
}

extension MaxChat.Apps {
    public var ids: [ConnectedApp.ID] { list.map(\.id) }
}
