import CraCore
import Foundation
import Testing

/// Arc's "New Google Meet", "New Linear Issue", "New FigJam File" and "New Repl" in the command bar (2022).
struct QuickCreateCommandTests {
    @Test func arcsCommandsAndAddresses() {
        #expect(QuickCreateCommand.allCases.map(\.name) == ["New Google Meet", "New Linear Issue", "New FigJam File", "New Repl"])
        #expect(QuickCreateCommand.allCases.map(\.url) == ["https://meet.new", "https://linear.new", "https://figjam.new", "https://repl.new"])
        #expect(QuickCreateCommand.allCases.allSatisfy { URL(string: $0.url)?.host != nil })
    }

    @Test func theIDFindsTheCommandAgain() {
        for c in QuickCreateCommand.allCases { #expect(QuickCreateCommand(id: c.id) == c) }
        #expect(QuickCreateCommand(id: "newDocument") == nil)
        #expect(QuickCreateCommand(id: "googleMeet") == nil)
    }

    /// "new" alone is Cra's own commands'; a word more, or the app's name, brings these.
    @Test func theyWaitForAWordOfTheirOwn() {
        for q in ["", "n", "ne", "new", "new "] { #expect(QuickCreateCommand.offered(typed: q, incognito: false).isEmpty, "\(q)") }
        for q in ["new m", "New G", "meet", "linear"] { #expect(QuickCreateCommand.offered(typed: q, incognito: false).count == 4, "\(q)") }
        #expect(QuickCreateCommand.offered(typed: "new meet", incognito: true).isEmpty)
    }
}
