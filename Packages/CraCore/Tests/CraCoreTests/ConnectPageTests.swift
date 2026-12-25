import Foundation
import Testing
@testable import CraCore

/// Connect Your Apps: what each row offers, what the page promises, and which apps an answer names.
struct ConnectPageTests {
    private let gmail = ConnectedApp.app(.gmail)

    @Test func aRowOffersTheNextStep() {
        func offer(_ state: ConnectedAppsService.State) -> ConnectPage.Offer { ConnectPage.row(gmail, state).offer }
        #expect(offer(.off) == .connect && offer(.connecting) == .wait && offer(.needsSignIn) == .signIn && offer(.failed("No.")) == .tryAgain)
        #expect(offer(.on) == .disconnect && offer(.onByItself) == .disconnect)
        #expect(ConnectPage.row(gmail, .on).word != ConnectPage.row(gmail, .onByItself).word, "one connected by the switch says so")
    }

    /// What Cram can see stays under the name, unless something is in the way.
    @Test func aRowSaysWhatCramSeesOrWhatIsInTheWay() {
        for state in [ConnectedAppsService.State.off, .connecting, .on, .onByItself] { #expect(ConnectPage.row(gmail, state).line == gmail.sees) }
        #expect(ConnectPage.row(gmail, .failed("No.")).line == "No.")
        #expect(ConnectPage.row(gmail, .needsSignIn).line.contains("its own site"))
    }

    @Test func thePageNamesTheToolThatGetsWhatIsRead() {
        #expect(ConnectPage.explanation(tool: "Codex").contains("goes to Codex"))
        #expect(!ConnectPage.explanation(tool: nil).contains("Codex"))
    }

    @Test func aQuestionToTryFitsWhatIsConnected() {
        #expect(ConnectPage.question([]) == nil)
        #expect(ConnectPage.question([.calendar, .gmail])?.contains("mail") == true)
        for app in ConnectedApp.all { #expect(ConnectPage.question([app.id])?.isEmpty == false) }
    }

    @Test func anAnswerNamesTheAppsItRead() {
        #expect(ConnectPage.used([]) == nil)
        #expect(ConnectPage.used([.gmail]) == "Read Gmail")
        #expect(ConnectPage.used([.calendar, .gmail]) == "Read Google Calendar and Gmail")
    }

    @Test func theFanIsEvenAboutItsMiddle() {
        #expect(ConnectPage.fan(0, of: 1) == .init(x: 0, y: 0, turn: 0))
        for count in 1...ConnectedApp.all.count {
            for n in 0..<count {
                let card = ConnectPage.fan(n, of: count), other = ConnectPage.fan(count - 1 - n, of: count)
                #expect(card.x == -other.x && card.turn == -other.turn && card.y == other.y)
            }
        }
    }

    @Test func onlyItsOwnAddressIsThePage() {
        #expect(ConnectPage.isPage(ConnectPage.address) && !ConnectPage.isPage("https://apps/") && !ConnectPage.isPage("connect://other"))
    }
}
