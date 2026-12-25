import CraCore
import Testing

/// What a search compares: text without case, accents and typographic variants (discussion #240).
struct SearchFoldTests {
    @Test(arguments: [
        ("École", "ecole"), ("Ёлка", "елка"), ("П’ять", "п'ять"), ("ｇｉｔＨｕｂ", "github"), ("ÅNGSTRÖM", "angstrom"),
        ("Straße", "strasse"), ("Łódź", "lodz"), ("IŞIK İzmir", "isik izmir"), ("Việt Nam", "viet nam"), ("Ὀδυσσεύς", "οδυσσευσ"),
        ("أَحْمَد", "احمد"), ("שָׁלוֹם", "שלום"),
    ])
    func accentsAndVariantsGo(text: String, folded: String) {
        #expect(SearchFold.fold(text) == folded)
    }

    /// Foundation's folding turned these into other letters.
    @Test(arguments: ["київ", "йод", "ガイド", "がくせい", "हिन्दी", "ภาษาไทย", "한국어"])
    func otherLettersStay(text: String) {
        #expect(SearchFold.fold(text) == text)
    }

    @Test func aTypedWordFindsAnAccentedTitle() {
        let key = CommandBarScore.Key(title: SearchFold.fold("Musée de l’École"), url: "", host: "")
        #expect(CommandBarScore.score(SearchFold.fold("ecole"), key) >= 80)
        #expect(CommandBarScore.score(SearchFold.fold("musée"), key) == 100)
        #expect(CommandBarRanking.namesSpace("ecole", name: "École"))
        #expect(FolderMoveTarget.names("resume", in: "Mes Résumés"))
        #expect(ShortcutSearch.matches("cafe", name: "Café", shortcuts: []))
    }

    /// With no letters outside ASCII it is lower case and nothing else, as the byte matching needs.
    @Test func plainTextIsLowercased() {
        #expect(SearchFold.fold("GitHub – PR") == "github – pr")
        #expect(SearchFold.fold("It's 100%") == "it's 100%")
    }
}
