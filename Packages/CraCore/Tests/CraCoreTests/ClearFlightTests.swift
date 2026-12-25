import CoreGraphics
import CraCore
import Foundation
import Testing

/// Clear's icons fly to the search button (ClearFlight; Elena's recording of Dia, 25 Dec 2026).
@Suite struct ClearFlightTests {
    /// The first icon's middle in the recording's frames, in points from the window's corner, seconds after it left.
    @Test func itFollowsTheRecording() {
        let from = CGPoint(x: 27, y: 152), to = CGPoint(x: 170, y: 27)
        let seen: [(Double, CGFloat, CGFloat)] = [(0.07, 55, 81), (0.103, 87, 42), (0.12, 98, 34), (0.153, 119, 24), (0.203, 134, 19),
                                                  (0.237, 146, 18), (0.303, 160, 20), (0.353, 166, 22)]
        for (t, x, y) in seen {
            let p = ClearFlight.position(at: t, from: from, to: to)
            #expect(abs(p.x - x) <= 9 && abs(p.y - y) <= 12, "at \(t): \(p), seen \(x) \(y)")
        }
        #expect(ClearFlight.position(at: 0, from: from, to: to) == from)
    }

    @Test func itShrinksIntoTheButtonAndIsGoneAtTheEnd() {
        #expect(ClearFlight.scale(at: 0) == 1)
        #expect(ClearFlight.scale(at: 0.1) > 1.15)
        #expect(ClearFlight.scale(at: ClearFlight.duration) < 0.21)
        #expect(ClearFlight.opacity(at: 0.3) == 1)
        #expect(ClearFlight.opacity(at: ClearFlight.duration) == 0)
        #expect(ClearFlight.times().last == ClearFlight.duration)
    }

    @Test func manyTabsLeaveCloserTogether() {
        #expect(ClearFlight.start(1, of: 2) == 0.06)
        #expect(ClearFlight.start(7, of: 8) <= 0.3001)
        #expect(ClearFlight.start(0, of: 1) == 0)
    }
}
