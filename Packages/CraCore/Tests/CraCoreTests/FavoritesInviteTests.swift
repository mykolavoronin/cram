import CraCore
import Testing

/// The dashed place that asks for one more favorite (Elena, 25 Dec 2026).
struct FavoritesInviteTests {
    @Test func asksUntilTheFourth() {
        #expect((0...5).map { FavoritesInvite.shows(favorites: $0, standalone: false, dismissed: false) } == [false, true, true, true, false, false])
    }

    @Test func dismissedOrInABlankWindowItIsGone() {
        #expect(!FavoritesInvite.shows(favorites: 2, standalone: false, dismissed: true))
        #expect(!FavoritesInvite.shows(favorites: 2, standalone: true, dismissed: false))
    }

    /// A tab brought in lands where the invite is, so the tiles don't move twice.
    @Test func aTabBroughtInTakesItsPlace() {
        #expect(FavoritesInvite.places(resting: 3, dragging: false, bringsNew: false, invites: true) == 4)
        #expect(FavoritesInvite.places(resting: 3, dragging: true, bringsNew: true, invites: true) == 4)
        #expect(FavoritesInvite.places(resting: 2, dragging: true, bringsNew: false, invites: true) == 4)
        #expect(FavoritesInvite.places(resting: 3, dragging: true, bringsNew: true, invites: false) == 4)
        #expect(FavoritesInvite.places(resting: 5, dragging: false, bringsNew: false, invites: false) == 5)
    }
}
