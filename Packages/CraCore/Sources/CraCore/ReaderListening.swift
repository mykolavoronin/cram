import Foundation

/// Listen (not in Arc: Safari's Listen to Page, Edge's Read Aloud): Reader reads its article aloud with one of the Mac's
/// own voices, paragraph by paragraph, the one being read marked and kept in view. Nothing leaves the Mac.
public struct ReaderListening: Equatable, Sendable {
    public enum State: Equatable, Sendable { case stopped, reading, paused }

    /// What is read, in order: the title, then the article's paragraphs, headings and list items.
    public let blocks: [String]
    public private(set) var index = 0
    public private(set) var state = State.stopped

    public init(blocks: [String]) { self.blocks = blocks }

    public var current: String? { state != .stopped && blocks.indices.contains(index) ? blocks[index] : nil }

    /// Play and pause, the button's click: from the start when nothing is being read.
    public mutating func toggle() {
        switch state {
        case .stopped:
            guard !blocks.isEmpty else { return }
            index = 0
            state = .reading
        case .reading: state = .paused
        case .paused: state = .reading
        }
    }

    /// The voice finished block `finished`: the next is read, and after the last it stops. A late answer for another block
    /// (the voice was restarted at a new speed) changes nothing.
    public mutating func finished(_ finished: Int) {
        guard state != .stopped, finished == index else { return }
        if index + 1 < blocks.count { index += 1 } else { stop() }
    }

    public mutating func stop() { (state, index) = (.stopped, 0) }

    // MARK: Speed

    public static let speeds: [Double] = [0.75, 1, 1.25, 1.5, 1.75, 2]

    /// A saved speed that isn't offered reads at 1×.
    public static func speed(saved: Double?) -> Double { saved.flatMap { speeds.contains($0) ? $0 : nil } ?? 1 }

    /// "1.25×".
    public static func speedTitle(_ speed: Double, locale: Locale = L10n.dateLocale()) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 2
        return (f.string(from: NSNumber(value: speed)) ?? "\(speed)") + "×"
    }

    /// The speech framework's rate for a speed. Its scale runs from 0 to 1 with normal speech at `normal` (0.5), and above
    /// that it speeds up much faster than the number does: twice as fast is near 0.6, not 1.
    public static func rate(_ speed: Double, normal: Double) -> Double {
        speed <= 1 ? normal * (0.4 + 0.6 * speed) : normal + (speed - 1) * 0.1
    }

    // MARK: Voice

    public struct Voice: Equatable, Sendable {
        public var id: String, language: String
        /// 1 default, 2 enhanced, 3 premium, as AVSpeechSynthesisVoiceQuality counts.
        public var quality: Int
        public init(id: String, language: String, quality: Int) {
            self.id = id
            self.language = language
            self.quality = quality
        }
    }

    /// The best installed voice for an article in `language` ("en", "pt-BR"): the finest quality, then the person's own
    /// region (`preferred`, "en-GB"), then macOS's usual one (`standard`). nil: no voice speaks it, and macOS picks.
    public static func voice(for language: String, among voices: [Voice], preferred: String, standard: String?) -> String? {
        func base(_ code: String) -> String { code.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map { $0.lowercased() } ?? "" }
        var speaking = voices.filter { base($0.language) == base(language) }
        // Chinese is one language to `base` and three to a voice: the script says which, never Cantonese for either.
        if let region = ["zh-hans": "zh-cn", "zh-hant": "zh-tw"][language.lowercased()] {
            let own = speaking.filter { $0.language.lowercased() == region }
            if !own.isEmpty { speaking = own }
        }
        func score(_ v: Voice) -> (Int, Int, Int) {
            (v.quality, v.language.lowercased() == preferred.replacingOccurrences(of: "_", with: "-").lowercased() ? 1 : 0, v.id == standard ? 1 : 0)
        }
        return speaking.max { score($0) < score($1) }?.id
    }

    // MARK: The reader's page

    /// What is read aloud. A list item or quote that holds paragraphs or a list of its own is read without them, as they
    /// come after it by themselves. Code and tables are left out, noise when read aloud, and so is the byline.
    private static let readable = """
      const blocks = 'h1, h2, h3, h4, h5, h6, p, li, ul, ol, blockquote, figcaption, pre, table';
      const words = e => {
        const own = e.cloneNode(true);
        own.querySelectorAll(blocks).forEach(n => n.remove());
        own.querySelectorAll('br').forEach(n => n.replaceWith(' '));
        return own.textContent.replace(/\\s+/g, ' ').trim();
      };
      const readable = [...document.querySelectorAll('h1, h2, h3, h4, h5, h6, p, li, blockquote, figcaption')]
        .filter(e => !e.matches('.meta') && !e.closest('pre, table') && words(e) !== '');
    """

    /// The blocks' text, as JSON.
    public static let blocksScript = """
    (() => {
    \(readable)
      return JSON.stringify(readable.map(words));
    })()
    """

    public static func blocks(json: String) -> [String] {
        json.data(using: .utf8).flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []
    }

    /// Marks block `index` with a wash of the page's own link colour, which fades from the block before. It is kept in view
    /// while the block before was: someone who scrolled away to look at something isn't pulled back. nil clears the mark.
    public static func markScript(_ index: Int?, reduceMotion: Bool) -> String {
        """
        (() => {
        \(readable)
          const seen = e => { const r = e.getBoundingClientRect(); return r.bottom > 0 && r.top < innerHeight; };
          const before = document.querySelector('[data-listening]');
          const follow = !before || seen(before);
          if (before) { before.style.background = ''; before.style.boxShadow = ''; before.removeAttribute('data-listening'); }
          const e = readable[\(index ?? -1)];
          if (!e) return;
          const wash = 'color-mix(in srgb, var(--link) 14%, transparent)';
          e.setAttribute('data-listening', '');
          e.style.transition = '\(reduceMotion ? "none" : "background 0.3s ease-out, box-shadow 0.3s ease-out")';
          e.style.borderRadius = '4px';
          e.style.background = wash;
          e.style.boxShadow = '0 0 0 6px ' + wash;
          const r = e.getBoundingClientRect();
          if (follow && (r.top < 64 || r.bottom > innerHeight - 48)) {
            e.scrollIntoView({ block: r.height > innerHeight - 112 ? 'start' : 'center', behavior: '\(reduceMotion ? "auto" : "smooth")' });
          }
        })()
        """
    }
}
