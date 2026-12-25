import CraCore
import Testing

/// A space's icon wears its own theme's colour, and reads over whichever space's sidebar is open.
struct SpaceIconToneTests {
    static let bright = Array(SpaceColorPresets.brand.indices.dropFirst())

    /// The sidebars an icon can sit on: a new space's of each bright colour, the presets, and a fresh install's.
    static let grounds = bright.map { SpaceColorPresets.newSpaceTheme(index: $0) } + SpaceTheme.presets + [SpaceTheme.firstSpace]

    @Test(arguments: [false, true])
    func everyColourReadsOverEverySidebar(systemDark: Bool) {
        for ground in Self.grounds {
            let shown = ground.resolved(systemDark: systemDark)
            for index in Self.bright {
                guard let tone = SpaceIconTone.tone(of: SpaceColorPresets.newSpaceTheme(index: index), over: ground,
                                                    systemDark: systemDark, lightInk: shown.isDark) else { continue }
                let behind = systemDark ? [shown.sidebarOnDark.top, shown.sidebarOnDark.bottom] : [shown.sidebarTopOnLight]
                for c in behind {
                    #expect(AskOnPageTone.contrast((tone.r, tone.g, tone.b), (c.r, c.g, c.b)) >= SpaceIconTone.minimumContrast - 0.001)
                }
            }
        }
    }

    /// Eight spaces in the eight bright colours are eight colours in the dock, light and dark.
    @Test(arguments: [false, true])
    func aRowOfSpacesIsNotOneColour(systemDark: Bool) throws {
        let ground = SpaceTheme.firstSpace
        let tones = try Self.bright.map { index in
            let theme = SpaceColorPresets.newSpaceTheme(index: index)
            return try #require(SpaceIconTone.tone(of: theme, over: ground, systemDark: systemDark, lightInk: systemDark))
        }
        for (i, a) in tones.enumerated() {
            for b in tones[(i + 1)...] {
                #expect(abs(a.r - b.r) + abs(a.g - b.g) + abs(a.b - b.b) > 0.05)
            }
        }
    }

    /// The hue is the theme's own: a red space's icon is red on a blue sidebar.
    @Test func theIconKeepsItsThemesHue() throws {
        let red = SpaceColorPresets.newSpaceTheme(index: 3), blue = SpaceColorPresets.newSpaceTheme(index: 7)
        let onBlue = try #require(SpaceIconTone.tone(of: red, over: blue, systemDark: false, lightInk: false))
        #expect(onBlue.r > onBlue.g * 2 && onBlue.r > onBlue.b)
        let own = try #require(SpaceIconTone.tone(of: blue, over: blue, systemDark: false, lightInk: false))
        #expect(own.b > own.r * 2)
    }

    /// A grey theme has no colour to give: the icon keeps the sidebar's ink.
    @Test(arguments: SpaceColorPresets.greyscale + ["#F2EAE4"])
    func aGreyThemeLeavesTheInk(colour: String) {
        let theme = SpaceThemeVariants.theme(key: [colour], intensity: 0.8, noise: 0, appearance: "auto")
        #expect(SpaceIconTone.tone(of: theme, over: SpaceTheme.firstSpace, systemDark: false, lightInk: false) == nil)
    }

    /// An icon in a colour keeps it while another space is open; Arc's ink and an emoji grey out as before.
    @Test func aColouredIconDimsWithoutGoingGrey() {
        #expect(SpaceDock.dimmed(coloured: true).saturation == 1 && SpaceDock.dimmed(coloured: true).opacity < 1)
        #expect(SpaceDock.dimmed(coloured: false).opacity == 0.45 && SpaceDock.dimmed(coloured: false).saturation == 0.2)
    }

    /// Each new space takes a bright colour no other has, until all are taken; then one the fewest have.
    @Test func newSpacesTakeColoursNotInUse() {
        var themes: [SpaceTheme] = []
        for _ in Self.bright { themes.append(SpaceColorPresets.newSpaceTheme(beside: themes)) }
        #expect(Set(themes.compactMap { $0.key?.first }) == Set(SpaceColorPresets.brand.dropFirst()))
        #expect(SpaceColorPresets.newSpaceChoices(beside: themes).count == Self.bright.count)
        #expect(!SpaceColorPresets.newSpaceChoices(beside: themes + [themes[0]]).contains {
            SpaceColorPresets.brand[$0] == themes[0].key?.first
        })
    }

    /// The picker's colour row changes the colour and nothing else.
    @Test func aPickedColourKeepsTheRestOfTheTheme() {
        var theme = SpaceThemeVariants.theme(key: ["#F29BBB"], intensity: 0.4, noise: 0.3, appearance: "dark")
        theme.texture = ThemeOverlay.allCases.last ?? .grain
        let next = SpaceColorPresets.recoloured(theme, with: "#34E895")
        #expect(next.key == ["#34E895"] && next.appearance == "dark")
        #expect(next.intensity == theme.intensity && next.noise == theme.noise && next.texture == theme.texture)
    }
}
