import AVFoundation

/// Plays the welcome window's sounds (WelcomeSound). They stay silent where the app's own sounds do, with "Play sound
/// effects" or macOS' interface sounds off and while a page plays or a call runs, and with Reduce Motion on, which leaves no
/// movement for them to go with.
@MainActor
final class WelcomeSounds {
    private var players: [WelcomeSound: AVAudioPlayer] = [:]
    private var closed = false
    private static let volume: Float = 0.9
    /// A test copy opens the welcome window over and over.
    private static let isTestCopy = ProcessInfo.processInfo.environment["CRA_DATA_DIR"]?.isEmpty == false

    /// Reads the files ahead, so each sound comes with its movement.
    init() {
        guard !Self.isTestCopy else { return }
        for sound in WelcomeSound.allCases {
            guard let url = Bundle.main.url(forResource: sound.rawValue, withExtension: "mp3", subdirectory: "music"),
                  let player = try? AVAudioPlayer(contentsOf: url) else { continue }
            player.volume = Self.volume
            player.prepareToPlay()
            players[sound] = player
        }
    }

    /// `elapsed`: how far its movement is once it is known that nothing speaks against sound, for the opening, whose sound
    /// follows its clock.
    func play(_ sound: WelcomeSound, elapsed: @escaping @MainActor () -> Double = { 0 }) {
        guard !ReduceMotion.isOn else { return }
        CraLog.note("welcome sound: \(sound.rawValue)\(Self.isTestCopy ? " (silent in a test copy)" : "")")
        guard let player = players[sound] else { return }
        AppSounds.whenFree { [weak self] in
            guard let self, !closed else { return }
            player.currentTime = elapsed()
            player.play()
        }
    }

    /// The opening's sound rings on under what comes next, and fades.
    func hushOpening(over seconds: Double) { fade(.opening, over: seconds) }

    /// The window goes: nothing plays on.
    func close() {
        closed = true
        for sound in players.keys { fade(sound, over: WelcomeWindow.hush) }
    }

    private func fade(_ sound: WelcomeSound, over seconds: Double) {
        guard let player = players[sound], player.isPlaying else { return }
        player.setVolume(0, fadeDuration: seconds)
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            player.stop()
        }
    }
}
