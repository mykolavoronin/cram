import SwiftUI

/// Said each time Autopilot is turned on, after the sheet Dia shows (Elena's recording of 25 Dec 2026, at 124 s): what it does as
/// the person and what goes wrong, a card for each. Autopilot stays off until its button is pressed.
struct AutopilotConsentSheet: View {
    /// The AI tool the pages go to.
    let tool: String
    let turnOn: () -> Void
    @Environment(\.dismiss) private var dismiss

    private struct Risk: Identifiable {
        let symbol: String, title: String, text: String
        var id: String { symbol }
    }

    private var risks: [Risk] {
        [Risk(symbol: "cursorarrow.rays", title: L10n.tr("It acts as you"),
              text: L10n.tr("Autopilot uses the sites you’re already signed in to. It can’t fill in passwords, codes or card numbers, upload files, or work in incognito windows.")),
         Risk(symbol: "arrow.up.doc", title: L10n.tr("What it reads leaves this Mac"),
              text: L10n.tr("The text of the pages it works on goes to \(tool), under your own account there.")),
         Risk(symbol: "eyes", title: L10n.tr("Read what it asks before you answer"),
              text: L10n.tr("It asks before it sends, buys, posts or deletes anything. Your yes carries out the whole step, so read the question to its end.")),
         Risk(symbol: "exclamationmark.octagon", title: L10n.tr("Stop doesn’t undo"),
              text: L10n.tr("Stop keeps it from going on. What it has already done stays done.")),
         Risk(symbol: "questionmark.diamond", title: L10n.tr("AI makes mistakes"),
              text: L10n.tr("It can misread a page, stop halfway, or be misled by what a page says. Look over what matters."))]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.tr("Turn On Autopilot?")).font(.system(size: Design.TypeSize.dialogTitle, weight: .semibold))
                .padding(.horizontal, 24).padding(.top, 24)
            Text(L10n.tr("Autopilot clicks, types and goes through websites to finish tasks for you. Before you turn it on:"))
                .font(.system(size: Design.TypeSize.body)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24).padding(.top, 6)
            ScrollView(.vertical) {
                VStack(spacing: 8) { ForEach(risks) { card($0) } }
                    .padding(.horizontal, 24).padding(.vertical, 14)
            }
            // What is under the fold shows that it is there.
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 14)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 26)
                }
            }
            HStack(spacing: 8) {
                Spacer()
                Button(L10n.tr("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L10n.tr("Turn On Autopilot")) {
                    turnOn()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
            .padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 20)
        }
        .frame(width: 440, height: 480)
    }

    private func card(_ risk: Risk) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: risk.symbol).font(.system(size: Design.TypeSize.rowTitle)).frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(risk.title).font(.system(size: Design.TypeSize.body, weight: .semibold))
                Text(risk.text).font(.system(size: Design.TypeSize.body)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: Design.Radius.settingsCard, style: .continuous).fill(.quaternary.opacity(0.5)))
        .accessibilityElement(children: .combine)
    }
}
