import AppKit
import Observation
import SwiftUI

/// The keyboard among a step's choices, as in Dia: the arrows move a ring from one to the next by where they stand
/// (WelcomeWindow.choice) and Space picks. Enter stays the step's button and Escape its Skip, whatever has the ring.
@MainActor
@Observable
final class ChoiceKeys {
    /// One choice on screen: where it is, and what a click on it does.
    struct Choice: Equatable {
        let id: UUID
        let frame: CGRect
        let pick: () -> Void
        static func == (a: Choice, b: Choice) -> Bool { a.id == b.id && a.frame == b.frame }
    }

    var focused: UUID?
    @ObservationIgnored var choices: [Choice] = []

    func arrow(_ arrow: WelcomeWindow.Arrow) {
        focused = WelcomeWindow.choice(from: focused, arrow, in: choices.map { ($0.id, $0.frame) })
    }

    func pick() -> Bool {
        guard let choice = choices.first(where: { $0.id == focused }) else { return false }
        choice.pick()
        return true
    }

    /// Whether a key was one of these. A click puts the ring away, since the pointer has taken over.
    func takes(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else { focused = nil; return false }
        guard event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty, !choices.isEmpty else { return false }
        switch event.keyCode {
        case 123: arrow(.left)
        case 124: arrow(.right)
        case 125: arrow(.down)
        case 126: arrow(.up)
        case 49: return focused != nil && (event.isARepeat || pick())
        default: return false
        }
        return true
    }
}

struct ChoiceFrames: PreferenceKey {
    static let space = "welcome"
    static let defaultValue: [ChoiceKeys.Choice] = []
    static func reduce(value: inout [ChoiceKeys.Choice], nextValue: () -> [ChoiceKeys.Choice]) { value += nextValue() }
}

private struct KeyChoice: ViewModifier {
    let corner: CGFloat
    let gap: CGFloat
    let enabled: Bool
    let pick: () -> Void
    @State private var id = UUID()
    @Environment(ChoiceKeys.self) private var keys: ChoiceKeys?

    func body(content: Content) -> some View {
        content
            .overlay {
                if keys?.focused == id {
                    RoundedRectangle(cornerRadius: corner + gap, style: .continuous)
                        .strokeBorder(FirstLaunchIntroView.colours[3], lineWidth: WelcomeLook.ringWidth)
                        .padding(-gap)
                }
            }
            .background {
                GeometryReader { g in
                    Color.clear.preference(key: ChoiceFrames.self, value: enabled
                        ? [ChoiceKeys.Choice(id: id, frame: g.frame(in: .named(ChoiceFrames.space)), pick: pick)] : [])
                }
            }
            .id(id)
    }
}

extension View {
    /// One of a step's choices, for the arrows and Space. `corner` is its own shape's.
    func keyChoice(corner: CGFloat, gap: CGFloat = WelcomeLook.ringGap, enabled: Bool = true, pick: @escaping () -> Void) -> some View {
        modifier(KeyChoice(corner: corner, gap: gap, enabled: enabled, pick: pick))
    }
}

/// A key drawn on the button it presses.
struct KeyCap: View {
    enum Key {
        case enter, escape, space

        var shortcut: KeyboardShortcut {
            switch self {
            case .enter: .defaultAction
            case .escape: .cancelAction
            case .space: KeyboardShortcut(.space, modifiers: [])
            }
        }
    }
    let key: Key
    /// The button's text colour, which the cap is a shade of.
    let ink: Color

    var body: some View {
        Group {
            switch key {
            case .enter: Image(systemName: "return")
            case .escape: Text(L10n.tr("esc"))
            case .space: Text(L10n.tr("space"))
            }
        }
        .font(.system(size: key == .enter ? WelcomeLook.keyGlyph : WelcomeLook.keyText, weight: .medium))
        .foregroundStyle(ink)
        .padding(.horizontal, 6)
        .frame(minWidth: WelcomeLook.keySize.width, minHeight: WelcomeLook.keySize.height)
        .background(RoundedRectangle(cornerRadius: WelcomeLook.keyCorner, style: .continuous).fill(ink.opacity(WelcomeLook.keyFill)))
        .accessibilityHidden(true)
    }
}

/// A step's part coming in from the right, one just after the other; there at once with Reduce Motion on.
private struct ComesIn: ViewModifier {
    let order: Int
    @State private var shown = false
    @Environment(\.wordsWait) private var wait

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(x: shown ? 0 : WelcomeLook.partShift)
            .onAppear {
                guard !ReduceMotion.isOn else { shown = true; return }
                withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: WelcomeWindow.wordsIn)
                    .delay(wait + Double(order) * WelcomeLook.partStagger)) { shown = true }
            }
    }
}

/// The ring that spreads from Continue once its step is there; none with Reduce Motion on.
struct ReadyRing: View {
    let ink: Color
    let corner: CGFloat
    @State private var out = false

    var body: some View {
        if !ReduceMotion.isOn {
            RoundedRectangle(cornerRadius: corner + (out ? WelcomeLook.readyRing : 0), style: .continuous)
                .strokeBorder(ink, lineWidth: WelcomeLook.ringWidth)
                .padding(out ? -WelcomeLook.readyRing : 0)
                .opacity(out ? 0 : WelcomeLook.readyRingStrength)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .onAppear {
                    withAnimation(.easeOut(duration: WelcomeLook.readyRingEvery).repeatForever(autoreverses: false)) { out = true }
                }
        }
    }
}

private struct GetsReadyKey: EnvironmentKey { static let defaultValue = false }
private struct WordsWaitKey: EnvironmentKey { static let defaultValue: Double = 0 }

extension EnvironmentValues {
    /// The welcome window: Continue gets ready as its step arrives. The import alone has it ready at once.
    var getsReady: Bool {
        get { self[GetsReadyKey.self] }
        set { self[GetsReadyKey.self] = newValue }
    }

    /// How long a step's words wait for the picture to draw aside.
    var wordsWait: Double {
        get { self[WordsWaitKey.self] }
        set { self[WordsWaitKey.self] = newValue }
    }
}

extension View {
    func comesIn(_ order: Int) -> some View { modifier(ComesIn(order: order)) }
}
