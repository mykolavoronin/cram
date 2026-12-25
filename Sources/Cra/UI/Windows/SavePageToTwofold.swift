import AppKit
import CraEngine

extension PageCommands {
    /// File ▸ Save Page to Twofold, and the command bar's row: the page as a single file, which opens in Cra, or a PDF as
    /// itself, in the folder in front in Twofold. No panel: the folder is the one the person is looking at.
    static func savePageToTwofold(_ host: PageCommandHost) {
        guard TwofoldSaver.isOffered, let b = host.commandBrowser, let page = host.commandPage else { return }
        let from = host.isIncognito ? nil : page.url
        func finish(_ host: PageCommandHost?, _ data: Data?, name: String) {
            let saved = data.map { !$0.isEmpty && TwofoldSaver.save($0, name: name, from: from) } ?? false
            host?.showCommandToast(saved ? L10n.tr("Saved to Twofold") : L10n.tr("Couldn’t Save the Page"), action: nil)
        }
        b.sendDevToolsMethod(SavePageAs.probe.method, params: SavePageAs.probe.params) { [weak host, weak b] result, _ in
            MainActor.assumeIsolated {
                guard let b else { return }
                switch SavePageAs.action(contentType: SavePageAs.contentType(fromProbeReply: result)) {
                case .downloadDocument:
                    b.sendDevToolsMethod(Twofold.readDocument.method, params: Twofold.readDocument.params) { [weak host] result, _ in
                        MainActor.assumeIsolated {
                            finish(host, Twofold.document(fromReply: result), name: Twofold.documentName(address: page.url, title: page.title))
                        }
                    }
                case .chooseFormat:
                    let request = PageExportFormat.singleFile.request
                    b.sendDevToolsMethod(request.method, params: request.params) { [weak host] result, _ in
                        MainActor.assumeIsolated {
                            let o = result.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
                            finish(host, (o?["data"] as? String).map { Data($0.utf8) }, name: Twofold.fileName(page.title, extension: "mhtml"))
                        }
                    }
                }
            }
        }
    }
}
