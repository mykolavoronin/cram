import CraCore
import CoreText
import Foundation
import Testing

/// Spaces wear Arc's icons (Ionicons), not emoji: which glyph each icon is drawn as, and what a saved emoji turns into.
struct SpaceIconGlyphTests {
    static func space(_ emoji: String, symbol: String? = nil) -> Space {
        Space(id: UUID(), title: "S", emoji: emoji, theme: SpaceTheme.firstSpace, favoritesContainerID: UUID(),
              pinnedContainerID: UUID(), todayContainerID: UUID(), createdAt: Date(timeIntervalSince1970: 0), symbol: symbol)
    }

    /// Arc's 56 all come from the font, and the four that stand in for something else keep Arc's name for it.
    @Test func arcsIconsAreAllIonicons() {
        for (arc, symbol) in ArcSpaceIcon.picker {
            #expect(SpaceIconGlyph.ionicon(forSymbol: symbol) != nil, "\(arc)")
        }
        for (symbol, arc) in ArcSpaceIcon.ioniconStandIns {
            #expect(SpaceIconGlyph.ionicon(forSymbol: symbol)?.name == arc)
        }
        #expect(SpaceIconGlyph.ionicon(forSymbol: "cat.fill") == nil)
    }

    /// Every glyph is a character of the bundled font, and no two icons look the same.
    @Test func everyGlyphIsInTheBundledFont() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../..").standardized
        let url = root.appendingPathComponent("resources/fonts/Ionicons.ttf")
        let provider = try #require(CGDataProvider(url: url as CFURL))
        let font = CTFontCreateWithGraphicsFont(try #require(CGFont(provider)), 16, nil, nil)
        var seen: Set<CGGlyph> = []
        for symbol in SpaceIconGlyph.symbols {
            let character = try #require(SpaceIconGlyph.ionicon(forSymbol: symbol)).character
            var units = Array(character.utf16), glyphs = [CGGlyph](repeating: 0, count: 1)
            #expect(units.count == 1)
            #expect(CTFontGetGlyphsForCharacters(font, &units, &glyphs, 1), "\(symbol)")
            #expect(seen.insert(glyphs[0]).inserted, "\(symbol)")
            #expect(SpaceIcon.pickerSymbols.contains(symbol))
        }
    }

    /// With or without the variation selector or a skin tone. A face or a flag says nothing an icon does.
    @Test(arguments: [("🌱", "leaf.fill"), ("🏠", "house.fill"), ("❤️", "heart.fill"), ("❤", "heart.fill"), ("👍🏽", "hand.thumbsup.fill"),
                      ("🧑‍💻", "laptopcomputer"), ("🌐", "globe"), ("🗂️", "folder.fill"), ("😀", nil), ("🇩🇰", nil), ("", nil)] as [(String, String?)])
    func anEmojiBecomesTheIconThatSaysTheSame(emoji: String, symbol: String?) {
        #expect(SpaceIconGlyph.symbol(forEmoji: emoji) == symbol)
        if let symbol { #expect(SpaceIcon.pickerSymbols.contains(symbol)) }
    }

    /// Settings from before the change turn the emoji into icons once; one picked later stays.
    @Test func savedEmojiTurnIntoIconsOnce() throws {
        var settings = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        let home = Self.space("🏠"), face = Self.space("😀"), star = Self.space("", symbol: "star.fill"), dot = Self.space("")
        let changed = settings.migrateSpaceEmoji([home, face, star, dot])
        #expect(changed.map(\.id) == [home.id] && changed.first?.icon == .symbol("house.fill"))
        settings = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(settings.migrateSpaceEmoji([home]).isEmpty)
        // A new install has nothing to turn.
        var fresh = AppSettings()
        #expect(fresh.migrateSpaceEmoji([home]).isEmpty)
    }
}
