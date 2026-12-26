import AppKit
import SwiftUI

/// What Space Color… shows and changes: the theme as it stands, previewed at each change.
@MainActor @Observable
final class SpaceColorDialModel {
    /// The one on screen, for `cra://debug?spaceDial`.
    static weak var open: SpaceColorDialModel?

    private(set) var theme: SpaceTheme
    @ObservationIgnored private let onChange: (SpaceTheme) -> Void

    init(theme: SpaceTheme, onChange: @escaping (SpaceTheme) -> Void) {
        self.theme = theme
        self.onChange = onChange
        Self.open = self
    }

    var step: Int { SpaceColorDial.step(of: theme) }
    var color: String? { SpaceColorDial.color(of: theme) }

    func turn(to step: Int) {
        guard step != self.step else { return }
        set(SpaceColorDial.turned(theme, to: step))
        SpaceStyleTick.play()
    }

    func pick(_ color: String) {
        guard color != self.color else { return }
        set(SpaceColorDial.picked(theme, color))
    }

    private func set(_ theme: SpaceTheme) {
        self.theme = theme
        onChange(theme)
    }
}

/// Space Color…: a strip of nine swatches, a ring on the space's, over a knob that turns from 0 to 11 with the number
/// under it (SpaceColorDial). The space behind it follows at once. Drawn from Cra's own parts after the theme control on
/// arc.net; Edit Theme Color… stays the full editor.
struct SpaceColorDialView: View {
    let model: SpaceColorDialModel
    @Environment(\.colorScheme) private var scheme

    private var ink: Color { scheme == .light ? .black : .white }
    private var tint: Color { model.theme.colors.first.map { Color(hex: $0) } ?? ink }
    private var turning: Animation? {
        ReduceMotion.isOn ? nil : .spring(response: SpaceColorDial.spring.response, dampingFraction: SpaceColorDial.spring.damping)
    }

    var body: some View {
        VStack(spacing: SpaceColorDial.inset) {
            swatches
            dial
        }
        .padding(SpaceColorDial.inset)
        .frame(width: SpaceColorDial.card.width, height: SpaceColorDial.card.height)
    }

    private var swatches: some View {
        HStack(spacing: 0) {
            ForEach(Array(SpaceColorDial.colors.enumerated()), id: \.element) { index, color in
                Button { withAnimation(turning) { model.pick(color) } } label: {
                    Circle().fill(Color(hex: color))
                        .overlay(Circle().strokeBorder(.black.opacity(SpaceColorPresets.rim.opacity), lineWidth: SpaceColorPresets.rim.width))
                        .frame(width: SpaceColorDial.swatch, height: SpaceColorDial.swatch)
                        .padding(SpaceColorDial.ringGap)
                        .overlay {
                            Circle().strokeBorder(ink, lineWidth: SpaceColorPresets.rim.width)
                                .opacity(model.color == color ? 1 : 0)
                                .scaleEffect(model.color == color ? 1 : ColorPillButtonStyle.pressed)
                        }
                        .contentShape(Circle())
                }
                .buttonStyle(ColorPillButtonStyle())
                .accessibilityLabel(L10n.tr("Space color \(index + 1)"))
                .accessibilityAddTraits(model.color == color ? .isSelected : [])
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, SpaceColorDial.inset / 2)
        .frame(height: SpaceColorDial.swatch + SpaceColorDial.inset)
        .background(Capsule().fill(ink.opacity(SpaceStyleControls.disabledLook(lightCard: scheme == .light).track)))
    }

    private var dial: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Design.Radius.concentric(outer: SpaceColorDial.cardCorner, inset: SpaceColorDial.inset), style: .continuous)
                .fill(tint.opacity(SpaceStyleControls.unlitDotTone + SpaceStyleControls.litDotTone * Double(model.step) / Double(SpaceColorDial.last)))
            ForEach(0...SpaceColorDial.last, id: \.self) { i in
                Capsule().fill(ink.opacity(i <= model.step ? SpaceStyleControls.litDotTone : SpaceStyleControls.unlitDotTone))
                    .frame(width: 2, height: 8)
                    .offset(y: -SpaceColorDial.tickRadius)
                    .rotationEffect(.degrees(SpaceColorDial.angle(i)))
            }
            knob
            readout.offset(y: SpaceColorDial.tickRadius + SpaceColorDial.inset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .gesture(turn)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.tr("Amount of color"))
        .accessibilityValue(String(model.step))
        .accessibilityAdjustableAction { way in
            model.turn(to: min(max(model.step + (way == .increment ? 1 : -1), 0), SpaceColorDial.last))
        }
    }

    private var knob: some View {
        Circle().fill(.white)
            .shadow(color: .black.opacity(Design.Shadow.popover.opacity), radius: Design.Shadow.popover.radius, y: -Design.Shadow.popover.y)
            .overlay(alignment: .top) {
                Circle().fill(tint).frame(width: 10, height: 10).padding(.top, SpaceColorDial.inset)
            }
            .frame(width: SpaceColorDial.knob, height: SpaceColorDial.knob)
            .rotationEffect(.degrees(SpaceColorDial.angle(model.step)))
            .animation(turning, value: model.step)
    }

    private var readout: some View {
        Text(verbatim: String(model.step))
            .font(.system(size: Design.TypeSize.body, weight: .semibold, design: .monospaced))
            .foregroundStyle(.white)
            .contentTransition(.numericText(value: Double(model.step)))
            .animation(turning, value: model.step)
            .frame(width: 30, height: 20)
            .background(RoundedRectangle(cornerRadius: Design.Radius.badge, style: .continuous).fill(Color.black))
    }

    /// Anywhere on the card turns the knob toward the pointer, as a hand on its rim does.
    private var turn: some Gesture {
        DragGesture(minimumDistance: 0).onChanged { g in
            let middle = CGPoint(x: (SpaceColorDial.card.width - 2 * SpaceColorDial.inset) / 2, y: SpaceColorDial.faceHeight / 2)
            model.turn(to: SpaceColorDial.step(x: g.location.x - middle.x, y: g.location.y - middle.y, from: model.step))
        }
    }
}

extension MainWindowController {
    /// Space Color…: the dial beside the sidebar, in the theme editor's panel: it comes in and goes the same way, a click
    /// elsewhere or Esc closes it, and what it showed is written then. `click`: the menu row that opened it, whose height it takes.
    func showSpaceColorDial(space: Space, click: NSPoint? = nil) {
        guard let window else { return }
        window.childWindows?.compactMap { $0 as? StyleEditorPanel }.forEach { $0.closeImmediately() }
        let store = self.store, id = space.id
        let model = SpaceColorDialModel(theme: space.theme) { store.previewTheme($0, forSpace: id) }
        let card = SpaceColorDial.card, side = SpaceColorDial.inset + 4
        let size = NSSize(width: card.width + 2 * side, height: card.height + 2 * side)
        let sidebar = floatingSidebar?.isShown == true ? floatingSidebar?.panelWindow?.frame.maxX : nil
        let x = sidebar ?? window.frame.minX + (shell.sidebarVisible ? shell.sidebarWidth : 0)
        let top = ThemeEditorPlacement.cardTop(click: click.map { window.frame.maxY - $0.y }, cardHeight: card.height,
                                               windowHeight: window.frame.height, margin: side)
        let frame = NSRect(x: x.rounded(), y: window.frame.maxY - size.height - (top - side), width: size.width, height: size.height)
        let panel = StyleEditorPanel(contentRect: frame) { store.endThemePreview(forSpace: id, keep: true) }
        panel.spaceID = id
        panel.openedFromSpaceID = focusedSpaceID
        let light = SpaceTheme.isLight(space.theme.appearance, systemDark: SystemAppearance.shared.isDark)
        let shape = RoundedRectangle(cornerRadius: SpaceColorDial.cardCorner, style: .continuous)
        // The shadow outside the see-through card only, as the editor's.
        let shadow = shape.fill(Color.black).shadow(color: .black.opacity(Design.Shadow.hoverCard.opacity), radius: Design.Shadow.hoverCard.radius,
                                                      y: -Design.Shadow.hoverCard.y)
            .mask(ZStack {
                Rectangle().padding(-40)
                shape.blendMode(.destinationOut)
            }.compositingGroup())
        let host = NSHostingView(rootView: SpaceColorDialView(model: model)
            .background(shape.fill(light ? Color.white : Color.black).opacity(ThemeEditorCard.tint))
            .background(shadow)
            .padding(side)
            .environment(\.colorScheme, light ? .light : .dark))
        host.sizingOptions = []
        let content = StyleEditorRevealView(host: host, card: NSRect(origin: CGPoint(x: side, y: side), size: card), corner: SpaceColorDial.cardCorner)
        content.lightCard = light
        panel.contentView = content
        window.addChildWindow(panel, ordered: .above)
        panel.makeKeyAndOrderFront(nil)
        if !ReduceMotion.isOn {
            content.reveal(from: ThemeEditorReveal.anchor(click: click.map { CGPoint(x: 0, y: frame.maxY - $0.y) }, cardTop: side, cardBottom: size.height - side), fromSpaceBrush: false)
        }
        CraLog.note("space color dial opens: step=\(model.step) color=\(model.color ?? "own")")
    }

    /// cra://debug?spaceDial=step:<n>|color:<n, from 1>|read:<label>: the knob turned or a swatch pressed as a person does,
    /// and what the open dial and the space it colors show.
    func debugSpaceDial(_ step: String) {
        let parts = step.split(separator: ":").map(String.init)
        guard let model = SpaceColorDialModel.open, parts.count == 2 else { CraLog.note("space color dial: closed"); return }
        switch parts[0] {
        case "step": if let n = Int(parts[1]) { model.turn(to: n) }
        case "color": if let n = Int(parts[1]), SpaceColorDial.colors.indices.contains(n - 1) { model.pick(SpaceColorDial.colors[n - 1]) }
        default:
            let shown = focusedSpace.theme
            CraLog.note("space color dial \(parts[1]): step=\(model.step) color=\(model.color ?? "own") "
                        + "space=\(shown.key?.joined(separator: ",") ?? "none") at \(SpaceColorDial.step(of: shown))")
        }
    }
}
