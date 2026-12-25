import Foundation
import Observation

/// Which apps the chat may read, per profile (`connected-apps.json`). Addresses and choices only: nothing read is kept.
public struct ConnectedApps: Codable, Equatable, Sendable {
    public struct Link: Codable, Equatable, Sendable {
        public enum Status: String, Codable, Sendable {
            case on
            /// Disconnected by the person: it doesn't come back by itself.
            case off
            /// The site asked for a sign-in at the last reading.
            case signedOut
        }
        public var app: ConnectedApp.ID
        /// Nil for the Default profile.
        public var profile: UUID?
        public var site: String
        public var status: Status
        /// Connected by the switch, not by hand.
        public var byItself: Bool
    }

    /// Connect the apps the person is signed in to by itself. Off until they turn it on.
    public var isAutomatic = false
    public private(set) var links: [Link] = []

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        isAutomatic = (try? c.decodeIfPresent(Bool.self, forKey: .isAutomatic)) ?? false
        // An app a newer Cram knows is left out, and so is a site that isn't the app's own.
        links = ((try? c.decodeIfPresent([Lenient].self, forKey: .links)) ?? []).compactMap(\.link).filter { ConnectedApp.visited($0.site)?.id == $0.app }
    }

    private struct Lenient: Decodable {
        let link: Link?
        init(from decoder: Decoder) throws { link = try? Link(from: decoder) }
    }

    public func link(_ app: ConnectedApp.ID, profile: UUID?) -> Link? { links.first { $0.app == app && $0.profile == profile } }

    public mutating func set(_ link: Link) {
        links.removeAll { $0.app == link.app && $0.profile == link.profile }
        links.append(link)
    }
}

/// Connects apps and reads them for the chat. The app gives it the page loader, its file and the profiles.
@MainActor
@Observable
public final class ConnectedAppsService {
    public enum State: Equatable, Sendable {
        case off, connecting, on
        /// Connected by the switch.
        case onByItself
        case needsSignIn
        /// Why, in a sentence.
        case failed(String)
    }

    /// Loads an address unseen in a profile and runs a script there until its answer is done; nil when it didn't load.
    public typealias Load = @MainActor (_ url: String, _ profile: UUID?, _ script: String, _ isDone: @escaping @MainActor (String) -> Bool) async -> String?

    public private(set) var apps: ConnectedApps
    private struct Key: Hashable { let app: ConnectedApp.ID; let profile: UUID? }
    private var checking: Set<Key> = []
    private var problems: [Key: String] = [:]
    /// When the switch last looked at an app that turned out not to be signed in.
    @ObservationIgnored private var tried: [Key: Date] = [:]
    static let tryAgainAfter: TimeInterval = 600

    @ObservationIgnored private let load: Load
    @ObservationIgnored private let save: @MainActor (ConnectedApps) -> Void
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar

    public init(_ apps: ConnectedApps, load: @escaping Load, save: @escaping @MainActor (ConnectedApps) -> Void,
                now: @escaping () -> Date = { Date() }, calendar: Calendar = .current) {
        (self.apps, self.load, self.save, self.now, self.calendar) = (apps, load, save, now, calendar)
    }

    private func change(_ edit: (inout ConnectedApps) -> Void) {
        var changed = apps
        edit(&changed)
        guard changed != apps else { return }
        apps = changed
        save(changed)
    }

    // MARK: Connecting

    public func state(_ app: ConnectedApp.ID, profile: UUID?) -> State {
        let key = Key(app: app, profile: profile)
        if checking.contains(key) { return .connecting }
        if let problem = problems[key] { return .failed(problem) }
        guard let link = apps.link(app, profile: profile) else { return .off }
        switch link.status {
        case .on: return link.byItself ? .onByItself : .on
        case .off: return .off
        case .signedOut: return .needsSignIn
        }
    }

    /// Connects `app` by hand: looks once whether its site is signed in. `seen` are addresses open in the profile, which
    /// say which account or company site is meant.
    public func connect(_ app: ConnectedApp.ID, profile: UUID?, seen: [String] = []) async {
        let site = seen.lazy.compactMap(ConnectedApp.visited).first { $0.id == app }?.site
            ?? apps.link(app, profile: profile)?.site ?? ConnectedApp.app(app).usualSite
        guard let site else {
            problems[Key(app: app, profile: profile)] = L10n.tr("Open your company's site in a tab first, then connect it.")
            return
        }
        await check(app, site: site, profile: profile, byItself: false)
    }

    public func disconnect(_ app: ConnectedApp.ID, profile: UUID?) {
        problems[Key(app: app, profile: profile)] = nil
        guard var link = apps.link(app, profile: profile) else { return }
        link.status = .off
        change { $0.set(link) }
    }

    /// The switch. `open` are the addresses open in `profile`, looked at right away. Turning it off keeps what is connected.
    public func setAutomatic(_ on: Bool, open: [String] = [], profile: UUID?) async {
        change { $0.isAutomatic = on }
        guard on else { return }
        tried = [:]
        for url in open { await visited(url, profile: profile) }
    }

    /// The person opened `url` in a normal window. With the switch on, an app whose site it is gets connected when it is signed in.
    public func visited(_ url: String, profile: UUID?) async {
        // They are signing in somewhere: what wasn't signed in may be next.
        if PageWatchPolicy.isSignIn(url) { tried = [:]; return }
        guard let (app, site) = ConnectedApp.visited(url) else { return }
        let link = apps.link(app, profile: profile), key = Key(app: app, profile: profile)
        // One that lost its sign-in comes back however it was connected; one turned off by hand doesn't.
        guard link == nil ? apps.isAutomatic : link?.status == .signedOut else { return }
        if let last = tried[key], now().timeIntervalSince(last) < Self.tryAgainAfter { return }
        await check(app, site: site, profile: profile, byItself: link?.byItself ?? true)
    }

    private func check(_ app: ConnectedApp.ID, site: String, profile: UUID?, byItself: Bool) async {
        let key = Key(app: app, profile: profile)
        guard checking.insert(key).inserted else { return }
        problems[key] = nil
        let before = apps.link(app, profile: profile)
        let reading = await load(ConnectedAppRequest(app), site: site, profile: profile)
        checking.remove(key)
        // Disconnected, or the switch turned off, while the page loaded.
        guard apps.link(app, profile: profile) == before, !byItself || before != nil || apps.isAutomatic else { return }
        func set(_ status: ConnectedApps.Link.Status) {
            change { $0.set(.init(app: app, profile: profile, site: site, status: status, byItself: byItself)) }
        }
        switch reading {
        case .text:
            tried[key] = nil
            set(.on)
        case .signedOut:
            tried[key] = now()
            // Nobody asked for it: an app without a sign-in isn't one to list as wanting one.
            if !byItself || before != nil { set(.signedOut) }
        case .failed:
            tried[key] = now()
            if !byItself { problems[key] = L10n.tr("Its page didn't load. Try again.") }
        }
    }

    // MARK: Reading

    /// What the chat may read in `profile`; nil in an incognito window, and with nothing connected.
    public func source(profile: UUID?, incognito: Bool) -> MaxChat.Apps? {
        let list = incognito ? [] : ConnectedApp.all.filter { apps.link($0.id, profile: profile)?.status == .on }
        guard !list.isEmpty else { return nil }
        return .init(list, now: now(), calendar: calendar) { [weak self] in await self?.read($0, profile: profile) ?? .failed }
    }

    func read(_ request: ConnectedAppRequest, profile: UUID?) async -> ConnectedAppReading {
        // Asked for by a tool: only what is connected at this moment.
        guard var link = apps.link(request.app, profile: profile), link.status == .on else { return .failed }
        let reading = await load(request, site: link.site, profile: profile)
        guard apps.link(request.app, profile: profile) == link else { return .failed }
        if reading == .signedOut {
            link.status = .signedOut
            change { $0.set(link) }
        }
        return reading
    }

    private func load(_ request: ConnectedAppRequest, site: String, profile: UUID?) async -> ConnectedAppReading {
        let app = ConnectedApp.app(request.app)
        var settling = ConnectedAppSettling(app)
        let answer = await load(app.page(request, site: site), profile, app.script(request, now: now(), calendar: calendar)) { settling.isDone($0) }
        return ConnectedAppReading(answer, app: app, site: site, calendar: calendar)
    }
}
