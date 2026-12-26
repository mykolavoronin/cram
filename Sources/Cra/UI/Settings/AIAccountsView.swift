import AppKit
import SwiftUI

/// Settings ▸ Max ▸ "Your AI accounts" ▸ Manage…: the ChatGPT plan and the API keys Max and the chat can run on, beside the
/// installed AI tools. One field takes every provider's key, since a key says whose it is.
struct AIAccountsView: View {
    let open: (String) -> Void
    /// Shown over a chat, outside a SwiftUI sheet, it is closed by its window.
    var close: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var pasted = ""
    @FocusState private var typesKey: Bool
    private var accounts: AIAccounts { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.tr("Your AI accounts")).font(.system(size: Design.TypeSize.body, weight: .bold))
                    Text(L10n.tr("Max and the chat can run on these. Choose one under “Runs on”."))
                        .font(.system(size: Design.TypeSize.caption)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Button { if let close { close() } else { dismiss() } } label: {
                    Image(systemName: "xmark").font(.system(size: Design.TypeSize.body)).frame(width: 32, height: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help(L10n.tr("Close"))
                .keyboardShortcut(.cancelAction)
            }
            .padding(.vertical, 18)
            SettingsCard {
                chatGPT
                ForEach(MaxEngine.keyed, id: \.self) { engine in
                    SettingsCardDivider()
                    key(engine)
                }
            }
            HStack(spacing: 8) {
                SecureField(L10n.tr("Paste a key"), text: $pasted)
                    .textFieldStyle(.roundedBorder)
                    .focused($typesKey)
                    .onSubmit(add)
                    .disabled(accounts.isAdding)
                if accounts.isAdding { ProgressView().controlSize(.small) }
                Button(L10n.tr("Add"), action: add).disabled(pasted.isEmpty || accounts.isAdding)
            }
            .padding(.top, 14)
            Text(accounts.problem ?? L10n.tr("Keys stay in this Mac’s Keychain. They aren’t synced, and go only to their own provider."))
                .font(.system(size: Design.TypeSize.caption))
                .foregroundStyle(accounts.problem == nil ? Color.secondary : Color.red)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .padding(.bottom, 20)
        }
        .padding(.horizontal, 24)
        .frame(width: 480)
        .onAppear { accounts.appeared() }
        .onDisappear { accounts.cancelSignIn() }
    }

    private var chatGPT: some View {
        SettingsCardRow {
            label("ChatGPT", accounts.has(.chatGPT)
                ? (accounts.email.map { L10n.tr("Uses your ChatGPT plan. Signed in as \($0).") } ?? L10n.tr("Uses your ChatGPT plan."))
                : accounts.isSigningIn ? L10n.tr("Finish signing in on the page that opened.") : L10n.tr("Use your ChatGPT plan here, without a key."))
        } trailing: {
            if accounts.has(.chatGPT), !accounts.isSigningIn {
                Button(L10n.tr("Manage Usage")) { open(ChatGPTSignIn.usagePage) }.buttonStyle(.link)
                Button(L10n.tr("Sign Out")) { accounts.signOutOfChatGPT() }
            } else if accounts.isSigningIn {
                ProgressView().controlSize(.small)
                Button(L10n.tr("Cancel")) { accounts.cancelSignIn() }
            } else {
                Button(L10n.tr("Continue with ChatGPT")) { accounts.continueWithChatGPT(open: open) }
            }
        }
    }

    private func key(_ engine: MaxEngine) -> some View {
        SettingsCardRow {
            label(engine.title, accounts.has(engine) ? L10n.tr("Key saved") : L10n.tr("No key yet"))
        } trailing: {
            if accounts.has(engine) {
                Button(L10n.tr("Remove")) { accounts.remove(engine) }
            } else if let page = MaxAPI.keyPage(engine) {
                Button(L10n.tr("Get a Key")) { open(page.absoluteString); typesKey = true }.buttonStyle(.link)
            }
        }
    }

    private func label(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title).font(.system(size: Design.TypeSize.body))
            Text(detail).font(.system(size: Design.TypeSize.caption)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func add() {
        let key = pasted
        guard !key.isEmpty else { return }
        Task { if await accounts.add(key) { pasted = "" } }
    }
}
