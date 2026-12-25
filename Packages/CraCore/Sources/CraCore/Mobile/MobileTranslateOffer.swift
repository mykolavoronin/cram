import Foundation

/// The offer to translate a page in a language its reader doesn't have on the phone, above the bar once it has loaded
/// (`TranslateOfferView`). Arc Search 1.19 asked to allow a translation once or always; here Translate is the once, and
/// "Always Translate French" and "Never Translate French" are behind the offer's menu. What the page is written in is told
/// on the phone from its text, so nothing about the page leaves it.
public enum MobileTranslateOffer {
    public enum Answer: Equatable {
        case nothing
        /// Ask, naming the language.
        case offer(String)
        /// The reader said always for this language.
        case translate(String)
    }

    /// What a page's text looks like: its likeliest language (`NLLanguage`'s code), how sure of it, and how many letters
    /// told it.
    public struct Reading: Equatable {
        public var language: String
        public var confidence: Double
        public var letters: Int

        public init(language: String, confidence: Double, letters: Int) {
            self.language = language
            self.confidence = confidence
            self.letters = letters
        }
    }

    /// Fewer letters than this is a login page or a picture with a caption: not worth a question, and easily misread.
    public static let fewestLetters = 120
    public static let surest = 0.85

    /// `target` is the language Translate writes; `preferred` the phone's languages in order, all of which its owner reads.
    /// `declined` says the offer was closed on this site already since Cra started.
    public static func answer(for reading: Reading?, target: String, preferred: [String], settings: MobileSettings, declined: Bool) -> Answer {
        guard settings.offersTranslation, let reading, reading.letters >= fewestLetters, reading.confidence >= surest else { return .nothing }
        let language = key(reading.language)
        guard !language.isEmpty, language != "und", language != key(target), !preferred.map(key).contains(language),
              !settings.neverTranslates.contains(language) else { return .nothing }
        if settings.alwaysTranslates.contains(language) { return .translate(language) }
        return declined ? .nothing : .offer(language)
    }

    /// A language as the settings keep it: its code alone, without script or region ("zh-Hans" and "zh-TW" are both "zh"),
    /// and Norwegian's as one.
    public static func key(_ code: String) -> String {
        let base = code.prefix { $0 != "-" && $0 != "_" }.lowercased()
        return base == "no" || base == "nn" ? "nb" : base
    }

    /// The name of a language in Cra's own, for the offer and its menu.
    public static func name(_ language: String) -> String { L10n.languageName(language) ?? language }

    public static func question(language: String) -> String { L10n.tr("Translate from \(language)?") }
    public static func alwaysLabel(language: String) -> String { L10n.tr("Always Translate \(language)") }
    public static func neverLabel(language: String) -> String { L10n.tr("Never Translate \(language)") }

    /// How long the offer stays up on its own; Translate stays in the page menu.
    public static let showsFor: TimeInterval = 10

    /// The text to tell the page's language by: its article or main part where it has one, so a foreign page with a menu in
    /// English is still foreign. Empty for a page that asks not to be translated.
    public static let sampleScript = """
    (() => {
      const root = document.documentElement, body = document.body;
      if (!root || !body) return '';
      if (root.getAttribute('translate') === 'no' || root.classList.contains('notranslate') || body.classList.contains('notranslate')) return '';
      if (document.querySelector('meta[name="google"][content~="notranslate"]')) return '';
      const main = document.querySelector('article, main, [role="main"]');
      const text = (main && main.innerText || '').trim();
      return (text.length >= 400 ? text : body.innerText || '').slice(0, 4000);
    })()
    """

    /// How many letters a sample has.
    public static func letters(in sample: String) -> Int { sample.unicodeScalars.reduce(0) { $0 + ($1.properties.isAlphabetic ? 1 : 0) } }
}

extension MobileSettings {
    /// "Always Translate French", from the offer's menu; it takes back a Never.
    public mutating func alwaysTranslate(_ language: String) {
        let key = MobileTranslateOffer.key(language)
        neverTranslates.removeAll { $0 == key }
        if !alwaysTranslates.contains(key) { alwaysTranslates.append(key) }
    }

    public mutating func neverTranslate(_ language: String) {
        let key = MobileTranslateOffer.key(language)
        alwaysTranslates.removeAll { $0 == key }
        if !neverTranslates.contains(key) { neverTranslates.append(key) }
    }
}
