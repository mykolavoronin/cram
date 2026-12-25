import AppKit
import CraEngine

/// Autopilot's hands: a run is one more session of Cram's own agent tools (MCPServer), so it works in the tab with real clicks
/// and keys, shows the agents' face, pointer and pill with Take Over, and reaches neither incognito windows nor profiles closed
/// to agents. Only the few tools below are used; there are no scripts, uploads or downloads among them.
@MainActor
final class AutopilotPages: AutopilotBrowser {
    static let agentName = "Autopilot"
    private static let loadTimeoutMs = 10_000
    private static let maximumElements = 400
    private static let maximumText = 20_000

    struct Problem: LocalizedError {
        let text: String
        var errorDescription: String? { text }
    }

    private struct Session {
        /// The tabs this run opened, latest last.
        var own: [UUID] = []
    }

    /// Ends the run, for the pill's Take Over.
    var stop: (UUID) -> Void = { _ in }
    /// A run the person watches opened its own tab: the run, the tab.
    var opened: (UUID, UUID) -> Void = { _, _ in }
    private var sessions: [UUID: Session] = [:]
    private var over: Set<UUID> = []
    private var server: MCPServer { MCPServer.shared }

    private func begin(_ run: UUID) throws {
        guard !over.contains(run) else { throw CancellationError() }
        guard sessions[run] == nil else { return }
        sessions[run] = Session()
        server.autopilotStops[run] = { [weak self] in self?.stop(run) }
    }

    private func browser(_ tab: UUID) -> CraBrowser? { server.app?.runtime(for: tab)?.browser }

    /// Runs one of the agent tools and reads its answer.
    @discardableResult
    private func tool(_ name: String, _ arguments: [String: Any], run: UUID) async throws -> [String: Any] {
        try begin(run)
        let result = await withCheckedContinuation { reply in
            server.runReplInnerTool(name, arguments: arguments, owner: run, agentName: Self.agentName, clientID: -1,
                                    canContinue: { [weak self] in self?.sessions[run] != nil }) { reply.resume(returning: $0) }
        }
        guard sessions[run] != nil else { throw CancellationError() }
        let text = MCPServer.text(result)
        if result["isError"] as? Bool == true { throw Problem(text: text) }
        return (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] ?? [:]
    }

    /// Waits for the page to load. One that never finishes is read as it is.
    private func settle(_ tab: UUID, run: UUID) async throws {
        do { try await tool("page_wait", ["tabId": tab.uuidString, "timeoutMs": Self.loadTimeoutMs], run: run) } catch is Problem {}
    }

    // MARK: AutopilotBrowser

    func open(_ url: String, space: UUID?, front: Bool, run: UUID) async throws -> UUID {
        guard let app = server.app, app.mainWindows.contains(where: { !$0.isIncognito && $0.windowID == app.store.lastNormalWindowID }) else {
            throw AutopilotNoWindow()
        }
        if let tab = sessions[run]?.own.last, app.store.mcpTab(tab) != nil {
            try await tool("page_navigate", ["tabId": tab.uuidString, "url": url], run: run)
            try await settle(tab, run: run)
            return tab
        }
        var arguments: [String: Any] = ["url": url, "select": front]
        if let space, !app.store.isIncognito(space: space), let title = app.store.space(space)?.title { arguments["space"] = title }
        let made = try await tool("tab_open", arguments, run: run)
        guard let tab = (made["tabId"] as? String).flatMap(UUID.init(uuidString:)) else { throw Problem(text: "The tab didn't open.") }
        sessions[run]?.own.append(tab)
        if front { opened(run, tab) }
        try await settle(tab, run: run)
        return tab
    }

    func adopt(_ tab: UUID, run: UUID) {
        try? begin(run)
        sessions[run]?.own.append(tab)
    }

    func page(_ tab: UUID, run: UUID) async throws -> AutopilotPage {
        let id = tab.uuidString
        try await settle(tab, run: run)
        // The snapshot's site notes are left out: other agents write those.
        let snapshot = try await tool("page_snapshot", ["tabId": id, "interactive": true, "maxElements": Self.maximumElements], run: run)
        let read = try await tool("page_read", ["tabId": id, "links": false, "maxChars": Self.maximumText], run: run)
        return AutopilotPage(url: browser(tab)?.currentURL ?? snapshot["url"] as? String ?? "", title: read["title"] as? String ?? "",
                             controls: AutopilotPage.controls(snapshot["elements"] as? [[String: Any]] ?? []), text: read["text"] as? String ?? "")
    }

    func target(_ ref: String?, tab: UUID, run: UUID) async -> AutopilotTarget? {
        guard let app = server.app, let browser = browser(tab), (try? begin(run)) != nil else { return nil }
        let page = server.page(for: tab, browser: browser)
        let cdp = server.makeCDP(id: tab, browser: browser, page: page, owner: run, app: app, canContinue: { [weak self] in self?.sessions[run] != nil })
        do {
            let answer: Any?
            if let ref {
                let node = try await page.resolve(ref, cdp: cdp).node
                let context = try await cdp.context()
                let group = "cra-autopilot"
                let resolved = try await cdp.call("DOM.resolveNode", ["backendNodeId": node, "executionContextId": context, "objectGroup": group])
                guard let object = (resolved["object"] as? [String: Any])?["objectId"] as? String else { return nil }
                let said = try await cdp.call("Runtime.callFunctionOn", ["objectId": object, "returnByValue": true, "functionDeclaration": AutopilotTarget.script])
                _ = try? await cdp.call("Runtime.releaseObjectGroup", ["objectGroup": group], cleanup: true)
                answer = (said["result"] as? [String: Any])?["value"]
            } else {
                answer = try await cdp.inspect("(\(AutopilotTarget.script)).call(document)")
            }
            return try (answer as? String).map { try JSONDecoder().decode(AutopilotTarget.self, from: Data($0.utf8)) }
        } catch {
            return nil
        }
    }

    func perform(_ action: AutopilotAction, tab: UUID, run: UUID) async throws -> UUID? {
        var arguments: [String: Any] = ["tabId": tab.uuidString]
        let name: String
        switch action.kind {
        case .click:
            name = "page_click"
            arguments["ref"] = action.ref
        case .fill:
            name = "page_fill"
            arguments["ref"] = action.ref
            arguments["text"] = action.text ?? ""
        case .choose:
            name = "page_select"
            arguments["ref"] = action.ref
            arguments["label"] = action.text ?? ""
        case .press:
            guard let key = action.key else { throw Problem(text: "That key can't be pressed.") }
            name = "page_press"
            arguments["key"] = key.rawValue
        case .scroll:
            name = "page_scroll"
            arguments["dy"] = action.text?.lowercased().contains("up") == true ? -700 : 700
        case .back:
            name = "page_history"
            arguments["action"] = "back"
        case .wait:
            try await Task.sleep(for: .seconds(2))
            return nil
        case .open, .ask, .done, .fail:
            return nil
        }
        let answer = try await tool(name, arguments, run: run)
        let children = (answer["changes"] as? [String: Any])?["observedChildTabIds"] as? [String] ?? []
        guard let child = children.last.flatMap(UUID.init(uuidString:)), server.app?.store.mcpTab(child) != nil else { return nil }
        sessions[run]?.own.append(child)
        return child
    }

    func dialog(_ tab: UUID) -> AutopilotDialog? {
        guard let browser = browser(tab), let dialog = MCPPage.dialog(of: browser) else { return nil }
        return AutopilotDialog(type: dialog["type"] as? String ?? "alert", message: dialog["message"] as? String ?? "")
    }

    func answer(_ dialog: AutopilotDialog, accept: Bool, tab: UUID, run: UUID) async {
        _ = try? await tool("page_dialog", ["tabId": tab.uuidString, "action": accept ? "accept" : "dismiss"], run: run)
    }

    func end(run: UUID, closes: Bool) {
        over.insert(run)
        server.autopilotStops[run] = nil
        guard let session = sessions.removeValue(forKey: run) else { return }
        server.endSession(run, stopWorking: true)
        guard closes, let app = server.app else { return }
        // Not one the person has gone to look at.
        for tab in session.own where app.store.mcpTab(tab) != nil && !app.mainWindows.contains(where: { $0.selectedTabID == tab }) {
            app.store.archiveTab(tab, reason: .manual)
        }
    }
}
