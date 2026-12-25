import CoreGraphics
import CraCore
import Testing

/// A chat's look and motion against what was measured in Elena's recording of Dia (25 Dec 2026).
struct ChatLookTests {
    /// Where the bubble was, as a part of its way from the field to its place, by seconds after it left.
    @Test(arguments: [(0.065, 0.36), (0.13, 0.64), (0.195, 0.81), (0.26, 0.9), (0.39, 0.975), (0.52, 0.994)])
    func aSentQuestionRisesAsInTheRecording(_ time: Double, _ way: Double) {
        // The first frame that shows it moving is a little into the spring.
        #expect(abs(ChatLook.send.value(at: time + 0.03) - way) < 0.1)
        #expect(ChatLook.send.overshoot == 0)
    }

    @Test func oneLineMakesAPill() {
        let line: CGFloat = 17
        #expect(abs(line + 2 * ChatLook.bubbleInset.height - 2 * ChatLook.bubbleRadius) <= 1)
    }

    /// Dia's field is 48 pt tall with one line in it, and not quite a pill (Elena's screenshot at 2x).
    @Test func theFieldIsABoxAndNotAPill() {
        #expect(ChatLook.buttonSide + 2 * ChatLook.fieldInset == 48)
        #expect(ChatLook.fieldRadius < 24 && ChatLook.fieldRadius >= ChatLook.buttonSide / 2)
    }

    @Test func eachDotIsBackBeforeItHopsAgain() {
        #expect(ChatLook.dotTimes.first == 0 && ChatLook.dotTimes.last == 1 && ChatLook.dotTimes == ChatLook.dotTimes.sorted())
        #expect(ChatLook.dotTimes.count == 5)
        // All three rest together for a moment before the next beat.
        #expect(ChatLook.dotTimes[3] * ChatLook.dotBeat + 2 * ChatLook.dotDelay < ChatLook.dotBeat * 0.6)
        #expect(3 * ChatLook.dot + 2 * ChatLook.dotGap < ChatLook.dotsSize.width)
    }

    @Test func theFieldKeepsToAColumnInAWideTab() {
        #expect(ChatLook.inset(width: 400) == ChatLook.sideInset)
        #expect(ChatLook.inset(width: 1632) == 500)
    }
}
