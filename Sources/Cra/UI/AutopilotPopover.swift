import AppKit
import SwiftUI

/// Autopilot's panel, under the site controls' button like Notify Me's: what to do on the page in front, then Start, or
/// Schedule to have it done later. Saved prompts fill the field.
@MainActor
final class AutopilotPopover {
    enum Step {
        case start(String), schedule(String), tasks
    }

    private var popover: NSPopover?
    private(set) var draft = AutopilotDraft()
    var isShown: Bool { popover?.isShown == true }
    /// For scenarios: Start, as a click on it.
    private(set) var act: (Step) -> Void = { _ in }

    func show(relativeTo rect: NSRect, of view: NSView, host: String?, act: @escaping (Step) -> Void) {
        close()
        let p = NSPopover()
        p.behavior = .transient
        p.animates = !ReduceMotion.isOn
        p.appearance = NSAppearance(named: SystemAppearance.shared.isDark ? .darkAqua : .aqua)
        draft = AutopilotDraft()
        self.act = { [weak p] step in
            p?.performClose(nil)
            act(step)
        }
        p.contentViewController = NSHostingController(rootView: AutopilotPanel(draft: draft, host: host, act: self.act))
        popover = p
        p.show(relativeTo: rect, of: view, preferredEdge: .minY)
    }

    func close() { popover?.performClose(nil) }
}

@MainActor @Observable
final class AutopilotDraft {
    var task = ""
}

private struct AutopilotPanel: View {
    @Bindable var draft: AutopilotDraft
    let host: String?
    let act: (AutopilotPopover.Step) -> Void
    @FocusState private var focused: Bool
    @State private var saved = false
    private var service: AutopilotService { .shared }
    private var isEmpty: Bool { SavedPrompt.cleanPrompt(draft.task).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.tr("Autopilot")).font(.system(size: Design.TypeSize.rowTitle, weight: .semibold))
                    Text(host.map { L10n.tr("Starts on \($0)") } ?? L10n.tr("Starts in a new tab"))
                        .font(.system(size: Design.TypeSize.caption)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 8)
                if !service.library.prompts.isEmpty {
                    Menu(L10n.tr("Saved Prompts")) {
                        ForEach(service.library.prompts) { prompt in
                            Button(prompt.name) { draft.task = prompt.prompt }
                        }
                    }
                    .menuStyle(.borderlessButton).fixedSize().controlSize(.small)
                }
            }
            TextField(L10n.tr("What should Autopilot do?"), text: $draft.task, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: Design.TypeSize.body))
                .lineLimit(3...8)
                .focused($focused)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: Design.Radius.menuRow, style: .continuous).fill(.quaternary))
                .onSubmit(start)
                .onChange(of: draft.task) { _, _ in saved = false }
            Text(L10n.tr("It asks you before it sends, buys, posts or deletes anything. The pages it reads go to \(MaxCLI.shared.engine.title)."))
                .font(.system(size: Design.TypeSize.caption)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button(saved ? L10n.tr("Saved") : L10n.tr("Save Prompt")) {
                    service.keep(SavedPrompt(name: "", prompt: draft.task))
                    saved = true
                }
                .disabled(isEmpty || saved)
                Button(L10n.tr("Schedule…")) { act(.schedule(draft.task)) }
                Spacer(minLength: 0)
                Button(L10n.tr("Start"), action: start).buttonStyle(.borderedProminent).disabled(isEmpty)
            }
            Button(L10n.tr("Scheduled tasks and results")) { act(.tasks) }
                .buttonStyle(.link).font(.system(size: Design.TypeSize.caption))
        }
        .padding(14)
        .frame(width: 330)
        .onAppear { focused = true }
    }

    private func start() {
        guard !isEmpty else { return }
        act(.start(draft.task))
    }
}
