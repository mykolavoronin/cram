import CoreGraphics
import CraCore
import Testing

/// CraCore's Design vocabulary (docs/design-system.md): each role's value is the one measured from Arc and written down
/// once, nested shapes stay concentric, and Reduce Motion stills what moves.
struct DesignTests {
    /// The tokens read the measured enums rather than copying their numbers, so a new measurement moves both.
    @Test func tokensAreTheMeasuredValues() {
        #expect(Design.Motion.hover == SidebarHoverTiming.control)
        #expect(Design.Motion.rowButtonHover == SidebarHoverTiming.tabRowButton)
        #expect(Design.Motion.press == SidebarButtonPress.duration)
        #expect(Design.Motion.sidebarSlide == SidebarMotion.duration)
        #expect(Design.Radius.hoverCard == LinkSummaryCardLayout.cornerRadius)
        #expect(Design.Radius.hoverCard == TabHoverCardMetrics.corner)
        #expect(Design.Ink.glyphHover(light: true) == ToolbarColor.hover(light: true))
        #expect(Design.Ink.glyphHover(light: false) == ToolbarColor.hover(light: false))
        #expect(Design.Shadow.card.radius == CardShadow.radius)
    }

    /// The values themselves: one family of corners, Dia's (Elena, 25 Dec 2026), and Arc's inks and timings. A change here
    /// changes every screen that uses the role: it needs a new measurement and before/after pictures, not a test update alone.
    @Test func theVocabularyIsDiasAndArcs() {
        #expect(Design.Radius.window == 16 && Design.Radius.pageCard == 13)
        #expect(Design.Radius.menu == 14 && Design.Radius.popover == 14 && Design.Radius.dialog == 14)
        #expect(Design.Radius.menuRow == 10 && Design.Radius.tile == 10)
        #expect(Design.Radius.tailCard == 18 && Design.Radius.field == 20)
        #expect(Design.Radius.glyphButton == 7)
        #expect(Design.Radius.settingsCard == 5.5 && Design.Radius.dialogField == 5.5)
        #expect(Design.Ink.rowHover(light: true) == .init(white: 0, alpha: 0.045))  // Arc 1.170: a hovered row darkens 4.5 %
        #expect(Design.Ink.rowHover(light: false) == .init(white: 1, alpha: 0.07))
        #expect(Design.Motion.hover == 0.15 && Design.Motion.rowButtonHover == 0.1)  // Arc 1.177 at 120 Hz
    }

    /// A shape inside another keeps its curve parallel: the inner corner is the outer one less the inset, never below 0.
    @Test(arguments: [(10.0, 3.0, 7.0), (10.0, 4.0, 6.0), (8.0, 3.0, 5.0), (12.0, 20.0, 0.0)])
    func nestedCornersAreConcentric(outer: Double, inset: Double, inner: Double) {
        #expect(Design.Radius.concentric(outer: CGFloat(outer), inset: CGFloat(inset)) == CGFloat(inner))
    }

    /// The pairs Cra draws today that are concentric by design (FavoritePreview's hover row, the downloads tray's
    /// thumbnail, Settings' thumbnail): they stay that way.
    @Test func cardsKeepTheirInnerCornersConcentric() {
        #expect(Design.Radius.concentric(outer: 10, inset: 3) == 7)
        #expect(Design.Radius.concentric(outer: DownloadsTrayRow.corner, inset: 4) == 6)
    }

    /// The shared springs: quick never passes its place, settle barely does, lively does so visibly; all rest within 0.7 s.
    @Test func sharedSprings() {
        #expect(Design.Motion.quick.overshoot == 0)
        #expect(Design.Motion.settle.overshoot < 0.01)
        #expect(Design.Motion.lively.overshoot > 0.05 && Design.Motion.lively.overshoot < 0.12)
        for spring in [Design.Motion.quick, Design.Motion.settle, Design.Motion.lively] {
            #expect(spring.value(at: 0) == 0)
            #expect(abs(spring.value(at: 0.7) - 1) < 0.01)
            let peak = (0...700).map { spring.value(at: Double($0) / 1000) }.max()!
            #expect(abs(peak - 1 - spring.overshoot) < 0.002)
        }
    }

    /// Core Animation's numbers for a mass of 1 say the same spring: damping is friction over critical friction.
    @Test func springsInCoreAnimationsNumbers() {
        let settle = Design.Motion.settle
        #expect(abs(2 * .pi / settle.stiffness.squareRoot() - settle.response) < 1e-9)
        #expect(abs(settle.friction / (2 * settle.stiffness.squareRoot()) - settle.damping) < 1e-9)
    }

    /// Reduce Motion: nothing that moves, scales or springs takes time.
    @Test func reduceMotionStillsMovement() {
        #expect(Design.Motion.moving(0.25, reduceMotion: true) == 0)
        #expect(Design.Motion.moving(0.25, reduceMotion: false) == 0.25)
    }

    /// Each text level reads quieter than the one above it, on either ground.
    @Test(arguments: [false, true])
    func textInksStepDown(light: Bool) {
        let alphas = Design.Ink.TextLevel.allCases.map { Design.Ink.text($0, light: light).alpha }
        #expect(alphas == alphas.sorted(by: >))
        #expect(Set(alphas).count == alphas.count)
    }

    /// Elevations stack: a hover card throws a deeper shadow than a popover, a popover than a card in the window.
    @Test func shadowsRiseWithElevation() {
        let order = [Design.Shadow.card, .popover, .hoverCard]
        #expect(order.map(\.radius) == order.map(\.radius).sorted())
        #expect(order.map(\.opacity) == order.map(\.opacity).sorted())
    }
}
