import Foundation

/// Cram's own sounds (not in Arc): short recordings of real things, a latch, paper and wood, in resources/sounds. One goes to
/// something that finished or went away and that the person would want to be sure of. The more often it happens, the shorter
/// and quieter it is; opening, switching, typing and menus stay silent.
public enum AppSound: Equatable, Sendable {
    /// A tab closed or a pinned one unloaded: many times a day, so barely there.
    case tabClosed
    case tabPinned
    /// Clear on Today, a tap for each row's icon that lands.
    case todayCleared(rows: Int)
    case tabSnoozed, snoozedTabBack
    /// A split's pane shrank to its picture.
    case paneFolded
    case downloadFinished
    /// The chat's answer. Its caller plays it only when the chat isn't on screen.
    case answerReady
    case appConnected
    case taskDone

    /// The most taps Clear's sound has.
    static let mostTaps = 5

    /// The sound's file in resources/sounds and how many versions of it there are; more than one is named `<file>-1`… .
    var file: (name: String, versions: Int) {
        switch self {
        case .tabClosed: ("close", 4)
        case .tabPinned: ("pin", 1)
        case .todayCleared(let rows): rows < 2 ? AppSound.tabClosed.file : ("clear-\(min(rows, Self.mostTaps))", 1)
        case .tabSnoozed: ("snooze", 1)
        case .snoozedTabBack: ("wake", 1)
        case .paneFolded: ("fold", 1)
        case .downloadFinished: ("download", 1)
        case .answerReady: ("ready", 1)
        case .appConnected: ("connect", 1)
        case .taskDone: ("done", 1)
        }
    }

    /// Every sound file's name, for the test that they are all there.
    static var allFiles: Set<String> {
        let sounds: [AppSound] = [.tabClosed, .tabPinned, .tabSnoozed, .snoozedTabBack, .paneFolded, .downloadFinished, .answerReady,
                                  .appConnected, .taskDone] + (2...mostTaps).map { .todayCleared(rows: $0) }
        return Set(sounds.flatMap { sound in
            let (name, versions) = sound.file
            return versions == 1 ? [name] : (1...versions).map { "\(name)-\($0)" }
        })
    }

    /// `cra://debug?sound=<name>`: the sound's file name, `clear-<rows>` for Clear.
    public init?(debugName name: String) {
        let plain: [AppSound] = [.tabClosed, .tabPinned, .tabSnoozed, .snoozedTabBack, .paneFolded, .downloadFinished, .answerReady,
                                 .appConnected, .taskDone]
        if let sound = plain.first(where: { $0.file.name == name }) { self = sound; return }
        guard name.hasPrefix("clear-"), let rows = Int(name.dropFirst(6)), rows > 0 else { return nil }
        self = .todayCleared(rows: rows)
    }
}

/// When Cram's sounds play, and which version of one.
public struct AppSoundPolicy: Sendable {
    /// Tabs closed one after another, by hand or by a menu's Close Tabs, sound once: each close within this long of the last
    /// is silent, however long the run.
    public static let run: TimeInterval = 0.6
    /// Two things at once make one sound, the first.
    public static let together: TimeInterval = 0.15

    private var lastClose: TimeInterval?
    private var lastPlayed: TimeInterval?
    private var versions: [String: Int] = [:]

    public init() {}

    /// The file to play now, or nil for silence. `busy`: a page of Cram's plays sound or is in a call. `uptime` never runs
    /// backwards (the system's).
    public mutating func file(for sound: AppSound, enabled: Bool, busy: Bool, uptime: TimeInterval) -> String? {
        let (name, count) = sound.file
        if name == AppSound.tabClosed.file.name {
            let inRun = lastClose.map { uptime - $0 < Self.run } ?? false
            lastClose = uptime
            if inRun { return nil }
        }
        guard enabled, !busy else { return nil }
        if let lastPlayed, uptime - lastPlayed < Self.together { return nil }
        lastPlayed = uptime
        guard count > 1 else { return name }
        // The next version each time: the same one is never heard twice in a row.
        let version = versions[name, default: 0] % count + 1
        versions[name] = version
        return "\(name)-\(version)"
    }
}
