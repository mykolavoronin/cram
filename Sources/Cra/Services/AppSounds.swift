import AudioToolbox
import CoreAudio
import Foundation

/// Plays Cram's own sounds (AppSound; when and which: AppSoundPolicy): `AppSounds.play(.answerReady)`. They are system
/// sounds, so they follow the Mac's sound-effects volume and its "Play user interface sound effects", and Cram's switch in
/// Settings ▸ System silences them too. A Focus can't be read without an entitlement Cram's builds don't have.
@MainActor
enum AppSounds {
    /// Settings ▸ System "Play Cra sound effects".
    static var enabled = true
    /// Whether a page plays sound, is in a call or is read aloud.
    static var busy: () -> Bool = { false }

    private static var policy = AppSoundPolicy()
    /// The last few answers, for `cra://debug?sounds=`.
    private(set) static var recent: [String] = []

    /// A system sound plays in the sound server, but asking for the microphone's state can wait for it: not on the main thread.
    private static let queue = DispatchQueue(label: "cra.app-sounds", qos: .userInteractive)
    private nonisolated(unsafe) static var ids: [String: SystemSoundID] = [:]  // on `queue`

    static func play(_ sound: AppSound) {
        let file = policy.file(for: sound, enabled: enabled, busy: busy(), uptime: ProcessInfo.processInfo.systemUptime)
        recent = (recent + [file ?? "quiet"]).suffix(12)
        guard let file else { return }
        queue.async {
            guard !microphoneInUse(), let id = soundID(of: file) else { return }
            AudioServicesPlaySystemSound(id)
        }
    }

    /// Runs `play` on the main thread if sound is welcome now, by the rules above: what isn't a system sound asks here,
    /// macOS' "Play user interface sound effects" included.
    static func whenFree(_ play: @escaping @MainActor () -> Void) {
        let effects = CFPreferencesCopyAppValue("com.apple.sound.uiaudio.enabled" as CFString, kCFPreferencesAnyApplication) as? Int
        guard enabled, !busy(), effects != 0 else { return }
        queue.async {
            guard !microphoneInUse() else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { play() } }
        }
    }

    private nonisolated static func soundID(of file: String) -> SystemSoundID? {
        if let id = ids[file] { return id }
        var id: SystemSoundID = 0
        guard let url = Bundle.main.url(forResource: file, withExtension: "wav", subdirectory: "sounds"),
              AudioServicesCreateSystemSoundID(url as CFURL, &id) == noErr else { return nil }
        ids[file] = id
        return id
    }

    /// Any app records from the default microphone: a call in FaceTime or Zoom. Reading this needs no permission.
    private nonisolated static func microphoneInUse() -> Bool {
        func read(_ selector: AudioObjectPropertySelector, of object: AudioObjectID) -> UInt32 {
            var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                     mElement: kAudioObjectPropertyElementMain)
            var value: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : 0
        }
        let microphone = read(kAudioHardwarePropertyDefaultInputDevice, of: AudioObjectID(kAudioObjectSystemObject))
        return microphone != kAudioObjectUnknown && read(kAudioDevicePropertyDeviceIsRunningSomewhere, of: microphone) != 0
    }
}
