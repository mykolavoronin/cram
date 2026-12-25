import CraCore
import CoreText
import Foundation
import Observation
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

    /// Every glyph is a character of both bundled fonts, Arc's shapes and the rounder ones, and no two icons look the same.
    @Test(arguments: SpaceIconShape.allCases)
    func everyGlyphIsInTheBundledFont(shape: SpaceIconShape) throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../..").standardized
        let url = root.appendingPathComponent("resources/fonts/\(shape.font).ttf")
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

    /// The rounder icons are the same icons: another outline, but as large and in the same place (scripts/round-space-icons.py).
    @Test func theRounderIconsAreTheSameIconsWithSofterCorners() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../..").standardized
        let fonts = try SpaceIconShape.allCases.map { shape in
            let url = root.appendingPathComponent("resources/fonts/\(shape.font).ttf")
            let provider = try #require(CGDataProvider(url: url as CFURL))
            return CTFontCreateWithGraphicsFont(try #require(CGFont(provider)), 100, nil, nil)
        }
        for symbol in SpaceIconGlyph.symbols {
            var units = Array(try #require(SpaceIconGlyph.ionicon(forSymbol: symbol)).character.utf16)
            let paths = try fonts.map { font in
                var glyph = CGGlyph()
                CTFontGetGlyphsForCharacters(font, &units, &glyph, 1)
                return try #require(CTFontCreatePathForGlyph(font, glyph, nil), "\(symbol)")
            }
            let arc = paths[0].boundingBoxOfPath, rounder = paths[1].boundingBoxOfPath
            #expect(paths[0] != paths[1], "\(symbol)")
            #expect(abs(arc.midX - rounder.midX) < 6 && abs(arc.midY - rounder.midY) < 6, "\(symbol)")
            #expect(abs(arc.width - rounder.width) < 12 && abs(arc.height - rounder.height) < 12, "\(symbol)")
        }
    }

    /// Settings ▸ Design ▸ Sidebar ▸ Space icons: Arc's shapes unless the other ones were picked, and a shape from a later
    /// Cra loses nothing else in the file.
    @Test func theShapesAreArcsUntilPickedOtherwise() throws {
        #expect(AppSettings().spaceIconShape == .arc)
        let old = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(old.spaceIconShape == .arc)
        var picked = AppSettings()
        picked.spaceIconShape = .rounder
        #expect(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(picked)).spaceIconShape == .rounder)
        let odd = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"spaceIconShape":"square","moreFolderIcons":true}"#.utf8))
        #expect(odd.spaceIconShape == .arc && odd.moreFolderIcons)
        #expect(UsageStats.reportedSettings.contains("spaceIconShape"))
    }

    /// The iPhone draws them as the Mac does, from its synced settings.json.
    @Test func theMacsShapesAreReadOnThePhone() {
        #expect(MobileSpaces.macSpaceIconShape(settings: Data(#"{"spaceIconShape":"rounder","other":1}"#.utf8)) == .rounder)
        #expect(MobileSpaces.macSpaceIconShape(settings: Data("{}".utf8)) == .arc)
        #expect(MobileSpaces.macSpaceIconShape(settings: Data(#"{"spaceIconShape":"square"}"#.utf8)) == .arc)
        #expect(MobileSpaces.macSpaceIconShape(settings: nil) == .arc)
    }

    /// What is on screen draws again when the shapes change, and only then.
    @Test func onlyAnotherShapeRedrawsTheIcons() {
        let look = SpaceIconLook()
        func redraws(_ shape: SpaceIconShape) -> Bool {
            nonisolated(unsafe) var redrawn = false
            withObservationTracking { _ = look.shape } onChange: { redrawn = true }
            look.show(shape)
            return redrawn
        }
        #expect(!redraws(.arc))
        #expect(redraws(.rounder) && look.shape == .rounder)
        #expect(!redraws(.rounder))
        #expect(redraws(.arc))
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
