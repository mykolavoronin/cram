import AppKit
import SwiftUI

/// Settings ▸ Sync ▸ Sync passwords and history: a switch, and below it the sync code this Mac made, or a place to enter the
/// other Mac's (SyncLibrary). Off unless a person turns it on, and grey while sync itself is off.
struct SyncCodeRow: View {
    @Environment(SettingsSyncService.self) private var sync
    @State private var showsCode = false
    @State private var entering = false
    @State private var typed = ""
    @State private var problem: String?

    private var state: SyncLibrary.CodeState { sync.library?.codeState ?? .off }
    private var isOn: Bool { state == .on || state == .differs }

    var body: some View {
        SettingsPlainRow("Sync passwords and history",
                         detail: "Encrypted on this Mac with a sync code. Passwords from your other Mac appear the next time you open Cra.",
                         trailing: {
            Toggle(L10n.tr("Sync passwords and history"), isOn: Binding(get: { isOn }, set: { on in
                problem = nil
                showsCode = on
                if on { sync.library?.turnOn() } else { sync.library?.turnOff() }
            }))
            .settingsSwitch().labelsHidden()
            .disabled(sync.library == nil || sync.location == nil)
        }) {
            if sync.location != nil { below }
        }
        .alert(L10n.tr("Enter the sync code"), isPresented: $entering) {
            TextField(L10n.tr("Sync code"), text: $typed)
            Button(L10n.tr("Continue"), action: enter)
            Button(L10n.tr("Cancel"), role: .cancel) { typed = "" }
        } message: {
            Text(L10n.tr("On your other Mac, open Settings and go to Sync to see it."))
        }
    }

    @ViewBuilder private var below: some View {
        VStack(alignment: .leading, spacing: 6) {
            if isOn, let code = sync.library?.code {
                if showsCode {
                    Text(verbatim: code).font(.body.monospaced()).textSelection(.enabled)
                    Text(L10n.tr("Enter this code on your other Mac, and keep a copy somewhere safe. Anyone with the code and your synced files can read your passwords."))
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    Button(showsCode ? L10n.tr("Hide Sync Code") : L10n.tr("Show Sync Code")) { showsCode.toggle() }
                    if showsCode { Button(L10n.tr("Copy")) { copy(code) } }
                    if state == .differs { enterButton }
                }
            } else if state == .asks || state == .locked {
                enterButton
            }
            if let line = problem ?? note {
                Text(line).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var enterButton: some View { Button(L10n.tr("Enter Sync Code…")) { entering = true } }

    private var note: String? {
        switch state {
        case .off, .on: nil
        case .asks: L10n.tr("Your other Mac syncs its passwords and history. Enter its sync code to get them here.")
        case .differs: L10n.tr("Your other Mac uses a different sync code. Enter it here, or enter this Mac’s code there.")
        case .locked: L10n.tr("macOS didn’t unlock this Mac’s sync code. Enter it again to keep syncing.")
        }
    }

    private func enter() {
        let code = typed
        typed = ""
        sync.library?.enter(code) { answer in
            problem = switch answer {
            case .taken: nil
            case .notACode: L10n.tr("That isn’t a sync code. Check it for a typo.")
            case .notTheOtherMacs: L10n.tr("That isn’t your other Mac’s sync code.")
            case .notSaved: L10n.tr("The sync code couldn’t be saved on this Mac.")
            }
        }
    }

    /// Marked as a secret, so clipboard managers leave it out of their history.
    private func copy(_ code: String) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(code, forType: .string)
        board.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
    }
}
