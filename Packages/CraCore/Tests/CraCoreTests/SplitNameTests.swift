@testable import CraCore
import Testing

/// The name offered for a split that has none.
struct SplitNameTests {
    @Test func itSaysWhatIsInIt() {
        #expect(SplitName.offered(["Trip", "Flights"]) == "Trip + Flights")
        #expect(SplitName.offered(["Trip", "Flights", "Hotels", "Map"]) == "Trip + Flights + 2")
        #expect(SplitName.offered(["Trip", "  "]) == "Trip")
        #expect(SplitName.offered(["", " "]) == nil)
        #expect(SplitName.offered([]) == nil)
    }

    @Test func aLongTitleIsCutAtAWord() {
        #expect(SplitName.part("Flights to Lisbon in March, cheapest first") == "Flights to Lisbon")
        #expect(SplitName.part("Inbox - mail for everyone here") == "Inbox - mail for")
        #expect(SplitName.part("Lisbon trip days — the plan") == "Lisbon trip days")
        #expect(SplitName.part("Donaudampfschifffahrtsgesellschaft") == "Donaudampfschifffa")
    }
}
