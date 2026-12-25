import AVFoundation
import NaturalLanguage

/// The voice that reads an article aloud (ReaderListening decides what and when): one of the Mac's own, on the Mac. It says
/// one block at a time and tells when it has.
@MainActor
final class ArticleVoice: NSObject, AVSpeechSynthesizerDelegate {
    /// The block was said to its end.
    var onFinished: (Int) -> Void = { _ in }

    private static let speedKey = "readerListeningSpeed"
    /// A scripted Cra (scenarios) keeps silent and leaves the person's speed alone.
    private static let scripted = ProcessInfo.processInfo.environment["CRA_COMMAND_FILE"] != nil

    /// How fast, kept for the next article. The block being said goes on from the word it is at.
    var speed: Double = ArticleVoice.scripted ? 1
        : ReaderListening.speed(saved: UserDefaults.standard.object(forKey: ArticleVoice.speedKey) as? Double) {
        didSet {
            guard speed != oldValue else { return }
            if !Self.scripted { UserDefaults.standard.set(speed, forKey: Self.speedKey) }
            guard let current else { return }
            silence()
            if !paused { say(current) }
        }
    }

    private struct Block {
        var text: String, index: Int
        /// The word it is at, in UTF-16 units from the block's start.
        var at = 0
    }

    private let sample: String
    nonisolated(unsafe) private var synthesizer = AVSpeechSynthesizer()
    private var current: Block?
    private var paused = false
    /// What the synthesizer says now, and where in the block it began.
    private var utterance: AVSpeechUtterance?
    private var began = 0
    /// Looked up once, off the main thread: the first list of voices takes a while.
    private var picked: Task<String?, Never>?

    init(text: String) {
        sample = String(text.prefix(2000))
        super.init()
    }

    deinit { synthesizer.stopSpeaking(at: .immediate) }

    /// Says `text`, or goes on with it when it is the block that was paused.
    func read(_ text: String, block: Int) {
        let resumes = paused && current?.index == block
        paused = false
        if resumes, utterance != nil, synthesizer.isPaused {
            synthesizer.continueSpeaking()
        } else if resumes, let current {
            silence()
            say(current)
        } else {
            silence()
            let next = Block(text: text, index: block)
            current = next
            say(next)
        }
    }

    func pause() {
        paused = true
        if synthesizer.isSpeaking { synthesizer.pauseSpeaking(at: .word) }
    }

    func stop() {
        silence()
        (current, paused) = (nil, false)
    }

    /// A new synthesizer each time: one stopped while paused stays paused.
    private func silence() {
        utterance = nil
        synthesizer.delegate = nil
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer = AVSpeechSynthesizer()
    }

    private func say(_ block: Block) {
        let voices = picked ?? Task.detached(priority: .userInitiated) { [sample] in ArticleVoice.pick(sample) }
        picked = voices
        Task { [weak self] in
            let id = await voices.value
            // Paused, stopped or on to another block meanwhile.
            guard let self, !self.paused, self.utterance == nil, let now = self.current, now.index == block.index else { return }
            let rest = (now.text as NSString).substring(from: now.at)
            let utterance = AVSpeechUtterance(string: rest)
            utterance.voice = id.flatMap(AVSpeechSynthesisVoice.init(identifier:))
            utterance.rate = Float(ReaderListening.rate(self.speed, normal: Double(AVSpeechUtteranceDefaultSpeechRate)))
            // A breath between paragraphs.
            utterance.postUtteranceDelay = 0.25 / self.speed
            if Self.scripted { utterance.volume = 0 }
            self.began = now.at
            self.utterance = utterance
            self.synthesizer.delegate = self
            self.synthesizer.speak(utterance)
        }
    }

    nonisolated private static func pick(_ sample: String) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        guard let language = recognizer.dominantLanguage?.rawValue else { return nil }
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { !$0.voiceTraits.contains(.isNoveltyVoice) }
            .map { ReaderListening.Voice(id: $0.identifier, language: $0.language, quality: $0.quality.rawValue) }
        return ReaderListening.voice(for: language, among: voices, preferred: Locale.preferredLanguages.first ?? "en-US",
                                     standard: AVSpeechSynthesisVoice(language: language)?.identifier)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString range: NSRange, utterance: AVSpeechUtterance) {
        let said = ObjectIdentifier(utterance)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.utterance.map(ObjectIdentifier.init) == said else { return }
            self.current?.at = self.began + range.location
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let said = ObjectIdentifier(utterance)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.utterance.map(ObjectIdentifier.init) == said, let block = self.current?.index else { return }
            self.utterance = nil
            self.onFinished(block)
        }
    }
}
