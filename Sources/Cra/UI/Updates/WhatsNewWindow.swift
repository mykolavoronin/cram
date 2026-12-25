import AppKit
import CraCore
import SwiftUI

/// The version history (CHANGELOG.md, read by CraCore's `VersionHistory`): Help ▸ Release Notes, the "Cra updated!" card's and
/// the new tab page's What's New open it, and it opens by itself once after an update that brought a feature. Cram's own,
/// not Arc's. It wears the first launch's look: its waves of light, the serif title and a button that also takes Return.
/// Corners, text and motion are `Design`'s. The versions new to the person are open; the ones before them are rows that unfold.
@MainActor
final class WhatsNewWindow {
    static let shared = WhatsNewWindow()

    /// The app's copy of CHANGELOG.md, empty when it has none (the callers then open the web page).
    static let history = VersionHistory(Bundle.main.url(forResource: "CHANGELOG", withExtension: "md")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "")

    static let size = NSSize(width: 640, height: 680)
    private(set) var window: NSWindow?
    private var model = WhatsNewModel(open: [], earlier: [])

    /// `seen`: the version that ran here before, whose followers are all open. False when there is nothing to show.
    /// `openWeb` is the button to the same notes on GitHub.
    @discardableResult
    func show(seen: String? = nil, current: String = SoftwareUpdater.appVersion, openWeb: @escaping () -> Void) -> Bool {
        let open = Self.history.open(seen: seen, current: current)
        guard !open.isEmpty else { return false }
        if let window, window.isVisible, model.open == open {
            window.makeKeyAndOrderFront(nil)
            return true
        }
        model = WhatsNewModel(open: open, earlier: Self.history.versions.filter { !open.contains($0) })
        model.openWeb = { [weak self] in
            self?.window?.close()
            openWeb()
        }
        model.close = { [weak self] in self?.window?.close() }
        let w = window ?? makeWindow()
        let host = NSHostingView(rootView: WhatsNewView(model: model))
        host.sizingOptions = []
        host.safeAreaRegions = []  // the waves run under the title bar
        w.contentView = host
        if !w.isVisible {
            w.setContentSize(Self.size)
            w.centerOnTestScreen()
        }
        window = w
        w.makeKeyAndOrderFront(nil)
        return true
    }

    private func makeWindow() -> NSWindow {
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.titled, .closable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.title = L10n.tr("What's New")
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.standardWindowButton(.miniaturizeButton)?.isHidden = true
        w.standardWindowButton(.zoomButton)?.isHidden = true
        return w
    }

    /// cra://debug?whatsNew=<label>: "visible=1 open=1.1.0 earlier=1.0.0 features=9 lists=better:10,goodToKnow:2".
    var readout: String {
        func names(_ v: [VersionNotes]) -> String { v.isEmpty ? "none" : v.map(\.version).joined(separator: ",") }
        guard let window, window.isVisible else { return "visible=0" }
        let lists = model.open.flatMap(\.lists).map { "\($0.kind):\($0.items.count)" }.joined(separator: ",")
        return "visible=1 open=\(names(model.open)) earlier=\(names(model.earlier)) features=\(model.open.flatMap(\.features).count) lists=\(lists)"
    }

    /// Presses a button of the window as a click does: `github` or `close`.
    func debugPress(_ button: String) {
        if button == "github" { model.openWeb() } else { model.close() }
    }
}

@MainActor
private final class WhatsNewModel {
    let open: [VersionNotes], earlier: [VersionNotes]
    var openWeb: () -> Void = {}
    var close: () -> Void = {}

    init(open: [VersionNotes], earlier: [VersionNotes]) { (self.open, self.earlier) = (open, earlier) }
}

/// What the shared tokens don't hold: the one large heading, a feature's glyph, and the window's only accent, the waves' blue.
private enum WhatsNewLook {
    static let title: CGFloat = 34, glyph: CGFloat = 15
    static let accent = Color(hex: "#3F6DF5")
}

private struct WhatsNewView: View {
    let model: WhatsNewModel
    @Environment(\.colorScheme) private var scheme
    @State private var arrived = ReduceMotion.isOn
    @State private var unfolded: Set<String> = []

    private var c: ImportColors { ImportColors(dark: scheme == .dark) }
    private static let settle = Animation.spring(response: Design.Motion.settle.response, dampingFraction: Design.Motion.settle.damping)

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    VStack(alignment: .leading, spacing: 32) {
                        ForEach(Array(model.open.enumerated()), id: \.element.id) { i, notes in
                            VStack(alignment: .leading, spacing: 20) {
                                if i > 0 { versionTitle(notes) }
                                VersionNotesView(notes: notes, c: c, arrived: arrived || i > 0)
                            }
                        }
                        if !model.earlier.isEmpty { earlier }
                    }
                    .padding(.horizontal, 32)
                    .padding(.vertical, 26)
                }
            }
            footer
        }
        .frame(width: WhatsNewWindow.size.width, height: WhatsNewWindow.size.height)
        .background(c.background)
        .onAppear { withAnimation(Self.settle) { arrived = true } }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            BrandMark(size: 44).accessibilityHidden(true)
            Text(L10n.tr("What's New"))
                .font(.system(size: WhatsNewLook.title, weight: .regular, design: .serif))
                .tracking(-0.7)
                .padding(.top, 8)
            if let notes = model.open.first {
                Text(verbatim: [notes.version, notes.date()].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: Design.TypeSize.body, weight: .medium))
                    .padding(.top, 3)
            }
        }
        .foregroundStyle(c.title)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .padding(.leading, 32)
        .padding(.top, 32)
        .frame(width: WhatsNewWindow.size.width, height: WhatsNewWaves.height, alignment: .topLeading)
        .background { WhatsNewWaves(dark: scheme == .dark) }
    }

    private func versionTitle(_ notes: VersionNotes) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: notes.version).font(.system(size: Design.TypeSize.dialogTitle, weight: .regular, design: .serif)).foregroundStyle(c.title)
            Text(verbatim: notes.date()).font(.system(size: Design.TypeSize.caption)).foregroundStyle(c.body)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var earlier: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.tr("Earlier versions")).font(.system(size: Design.TypeSize.body, weight: .semibold)).foregroundStyle(c.title)
                .padding(.bottom, 6)
            ForEach(model.earlier) { notes in
                let isOpen = unfolded.contains(notes.id)
                Rectangle().fill(c.tileBorder).frame(height: 1)
                Button {
                    withAnimation(ReduceMotion.isOn ? nil : Self.settle) {
                        if isOpen { unfolded.remove(notes.id) } else { unfolded.insert(notes.id) }
                    }
                } label: {
                    HStack {
                        versionTitle(notes)
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: Design.TypeSize.caption, weight: .semibold))
                            .foregroundStyle(c.body).rotationEffect(.degrees(isOpen ? 90 : 0))
                    }
                    .frame(height: 46)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(isOpen ? L10n.tr("Expanded") : L10n.tr("Collapsed"))
                if isOpen { VersionNotesView(notes: notes, c: c, arrived: true).padding(.bottom, 22) }
            }
        }
    }

    private var footer: some View {
        HStack {
            DialogButton(title: L10n.tr("See on GitHub"), key: "", enabled: true, style: .secondary, colors: colors(primary: false),
                         action: model.openWeb)
            Spacer()
            DialogButton(title: L10n.tr("Continue"), key: "↩", enabled: true, style: .primary, colors: colors(primary: true), action: model.close)
                .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 16)
        .background(c.background)
        .overlay(alignment: .top) { Rectangle().fill(c.tileBorder).frame(height: 1) }
        .background {
            // Escape closes it too.
            Button("", action: model.close).keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
        }
    }
}

private extension WhatsNewView {
    /// The dialogs' button in this window's black and white.
    func colors(primary: Bool) -> DialogButton.Colors {
        primary ? .init(fill: c.primaryFill, edge: .clear, label: c.primaryText, key: c.primaryText.opacity(0.7),
                        badge: c.primaryText.opacity(0.16), hover: c.primaryText.opacity(0.1))
            : .init(fill: c.secondaryFill, edge: .clear, label: c.title, key: c.body, badge: .clear, hover: c.secondaryFill)
    }
}

/// The first launch's waves of light, by day or by night: a still, so reading the notes keeps nothing drawing.
private struct WhatsNewWaves: View {
    let dark: Bool
    static let height: CGFloat = 200
    private static func load(_ name: String) -> NSImage? {
        Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "whats-new").flatMap(NSImage.init(contentsOf:))
    }
    private static let day = load("day"), night = load("night")

    var body: some View {
        if let image = dark ? Self.night : Self.day {
            Image(nsImage: image).resizable().interpolation(.high)
                .frame(width: WhatsNewWindow.size.width, height: Self.height).accessibilityHidden(true)
        }
    }
}

/// The update window's column: every section as a list, the new features too.
struct VersionNotesList: View {
    let notes: VersionNotes
    let c: ImportColors

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !notes.summary.isEmpty {
                Text(verbatim: notes.summary).foregroundStyle(c.title).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(notes.sections, id: \.kind) { VersionNotesSection(section: $0, c: c) }
        }
    }
}

private struct VersionNotesSection: View {
    let section: VersionNotes.Section
    let c: ImportColors

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(section.kind.title).font(.system(size: Design.TypeSize.body, weight: .semibold)).foregroundStyle(c.title)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(section.items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Circle().fill(c.caption).frame(width: 4, height: 4).offset(y: -3)
                    line(item).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func line(_ item: VersionNotes.Item) -> some View {
        let name = Text(verbatim: item.title.map { $0 + ". " } ?? "").fontWeight(.semibold)
        return (name + Text(verbatim: item.text)).font(.system(size: Design.TypeSize.body)).lineSpacing(2.5).foregroundStyle(c.body)
    }
}

/// One version: its line, a tile for each new feature, then the lists. The tiles rise into place one after the other.
struct VersionNotesView: View {
    let notes: VersionNotes
    let c: ImportColors
    var arrived = true

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if !notes.summary.isEmpty {
                Text(verbatim: notes.summary).font(.system(size: Design.TypeSize.body)).lineSpacing(3).foregroundStyle(c.title)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !notes.features.isEmpty {
                Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 12) {
                    ForEach(Array(stride(from: 0, to: notes.features.count, by: 2)), id: \.self) { i in
                        GridRow {
                            tile(i)
                            if i + 1 < notes.features.count { tile(i + 1) } else { Color.clear.gridCellUnsizedAxes(.vertical) }
                        }
                    }
                }
            }
            ForEach(notes.lists, id: \.kind) { VersionNotesSection(section: $0, c: c) }
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tile(_ i: Int) -> some View {
        let item = notes.features[i], tint = WhatsNewLook.accent
        return VStack(alignment: .leading, spacing: 0) {
            Image(systemName: item.symbol ?? "sparkles")
                .font(.system(size: WhatsNewLook.glyph, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: Design.Radius.dialogButton).fill(tint.opacity(c.dark ? 0.24 : 0.13)))
                .accessibilityHidden(true)
            Text(verbatim: item.title ?? "").font(.system(size: Design.TypeSize.body, weight: .semibold)).foregroundStyle(c.title).padding(.top, 11)
            Text(verbatim: item.text).font(.system(size: Design.TypeSize.body)).lineSpacing(2).foregroundStyle(c.body).padding(.top, 3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Design.Radius.tile).fill(c.rowFill))
        .overlay(RoundedRectangle(cornerRadius: Design.Radius.tile).strokeBorder(c.rowBorder, lineWidth: 1))
        .accessibilityElement(children: .combine)
        .opacity(arrived ? 1 : 0)
        .offset(y: arrived ? 0 : 14)
        .animation(.spring(response: Design.Motion.settle.response, dampingFraction: Design.Motion.settle.damping)
            .delay(0.12 + Double(i) * 0.05), value: arrived)
    }
}
