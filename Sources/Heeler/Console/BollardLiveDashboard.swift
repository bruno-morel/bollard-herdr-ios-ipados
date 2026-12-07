import BollardDashboard
import SwiftUI

private extension BollardPin {
    var agentID: ConsoleAgent.ID { .init(hostID: host, paneID: pane) }
}

struct BollardLiveDashboard: View {
    let app: HeelerAppModel
    let router: AgentNotificationRouter
    @Environment(\.agentSceneRouting) private var routing
    @SceneStorage("bollard.lanes.v1") private var saved = Data()
    @SceneStorage("bollard.focus.v1") private var focus = 0
    @State private var keyboard = TerminalKeyboardHandoff(hardwareKeyboard: .system)
    @State private var inset = TerminalKeyboardInset()
    @State private var sheet: DashboardSheet?
    @State private var settingsHost: UUID?
    @State private var showHelper = false

    private enum DashboardSheet: Int, Identifiable {
        case hosts, settings
        var id: Self { self }
    }

    private var pins: [BollardPin?] {
        if let stored = try? JSONDecoder().decode([BollardPin?].self, from: saved), stored.count == 2 {
            return stored
        }
        return [nil, nil]
    }

    private func candidates() -> [BollardPin] {
        app.console.agents.compactMap { row in
            guard !app.console.isSavedChat(row.id) else { return nil }
            let projection = app.console.coreProjection(on: row.hostID)
            let record = projection?.terminalRecord(at: row.id.paneID)
            let labels = record?.labels ?? [:]
            let checkout = labels["repo-tools.checkout"] ?? row.directory
            return BollardPin(host: row.hostID, pane: row.id.paneID, core: projection?.inventoryCore,
                              created: record?.createdMilliseconds, checkout: checkout,
                              name: labels["repo-tools.stream"] ?? row.agent.displayName,
                              role: labels["repo-tools.role"])
        }
    }

    var body: some View {
        let choices = candidates()
        GeometryReader { frame in
            VStack(spacing: 3) {
                HStack {
                    Text("Bollard").font(.headline)
                    Spacer()
                    Button { settingsHost = nil; showHelper = false; sheet = .hosts } label: {
                        Label("Hosts", systemImage: "server.rack")
                    }
                    Button { sheet = .settings } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }.padding(.horizontal)
                ForEach(0..<2, id: \.self) { index in
                    let pin = pins[index]
                    let live = pin.flatMap { p in choices.first(where: p.matches) }
                    let row = live.flatMap { p in app.console.agents.first { $0.id == p.agentID } }
                    BollardLane(index: index, pin: pin, row: row, choices: choices,
                                console: app.console, wide: frame.size.width >= 730,
                                compact: frame.size.height < 510 && index != focus,
                                focused: focus == index, select: { select($0, at: index) },
                                activate: { if let live { select(live, at: index) } },
                                hosts: { sheet = .hosts }) {
                        if let row, let live {
                            NavigationStack {
                                AgentDetailView(agent: row, console: app.console, terminal: app.terminal,
                                    inputMode: app.inputMode, detailSurface: app.detailSurface,
                                    hosts: app.hostStore.consoleHosts, activity: app.activity,
                                    keyboardHandoff: keyboard, keyboardInset: inset,
                                    stage: AgentDetailStage(isVisible: {
                                        focus == index && pins[index]?.matches(live) == true
                                            && app.console.detailAgent(for: row.id) != nil
                                    }, hostID: row.hostID, console: app.console, sceneRouting: routing),
                                    onSwitch: { id in land(id, choices: candidates()) },
                                    onClosed: {
                                        guard pins[index]?.matches(live) == true else { return }
                                        var next = pins
                                        next[index] = nil
                                        save(next)
                                        router.path = []
                                    }, repeatLandings: router.repeatLandings)
                            }.id(live)
                        }
                    }
                }
            }.buttonStyle(.plain)
        }
        .onChange(of: choices, initial: true) { _, current in
            var next = pins
            for index in 0..<2 where next[index] == nil {
                let available = current.filter { candidate in
                    candidate.role == (index == 0 ? "studio" : "work")
                        && !next.compactMap { $0 }.contains(where: candidate.matches)
                }
                let preferred = available.filter { $0.name == (index == 0 ? "marketing-plan" : "strong-demo") }
                if preferred.count == 1 { next[index] = preferred[0] }
                else if available.count == 1 { next[index] = available[0] }
            }
            if next != pins { save(next) }
            if let id = router.path.last {
                land(id, choices: current)
            } else if router.pendingTarget == nil, let active = next[focus], current.contains(where: active.matches) {
                router.path = [active.agentID]
            }
        }
        .onChange(of: router.path.last, initial: true) { _, id in
            if let id { land(id, choices: choices) }
        }
        .onChange(of: router.repeatLandings) {
            if let id = router.path.last { land(id, choices: choices) }
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .hosts:
                HostListView(store: app.hostStore, initialHostID: settingsHost, opensHostHelper: showHelper,
                    connectionStatuses: app.console.hostStatuses, standingFailures: app.console.hostStandingFailures,
                    retryConnection: { await app.console.retryHost($0) },
                    reconnectHost: { await app.console.reconnect($0) },
                    stopConnecting: { await app.console.cancelHostConnection($0) }, onDone: { sheet = nil })
            case .settings:
                SettingsView(terminal: app.terminal, appearance: app.appearance,
                    pushRegistration: app.pushRegistration, notificationPreferences: app.notificationPreferences,
                    relaySettings: app.relaySettings, liveActivities: app.liveActivities, console: app.console,
                    hosts: app.hostStore.integratedHosts, rowLayoutHosts: app.hostStore.rowLayoutHosts,
                    onHostAdded: { settingsHost = $0; showHelper = false; sheet = .hosts },
                    openHostHelper: { settingsHost = $0; showHelper = true; sheet = .hosts },
                    onDone: { sheet = nil })
            }
        }
    }

    private func save(_ next: [BollardPin?]) {
        if let data = try? JSONEncoder().encode(next) { saved = data }
    }

    private func select(_ pin: BollardPin, at index: Int) {
        var next = pins
        let destination = next.firstIndex(where: { $0?.matches(pin) == true }) ?? index
        if next[destination] != pin { next[destination] = pin; save(next) }
        focus = destination
        if router.path.last != pin.agentID { router.path = [pin.agentID] }
    }

    private func land(_ id: ConsoleAgent.ID, choices: [BollardPin]) {
        guard let pin = choices.first(where: { $0.agentID == id }) else { return }
        // Restoring a scene route must not override a pin protecting a recycled address.
        if pins.contains(where: { $0?.agentID == id && $0?.matches(pin) == false }) { return }
        sheet = nil
        select(pin, at: pin.role == "studio" ? 0 : pin.role == "work" ? 1 : focus)
    }
}

private struct BollardLane<Detail: View>: View {
    let index: Int
    let pin: BollardPin?
    let row: ConsoleAgent?
    let choices: [BollardPin]
    let console: ConsoleStore
    let wide: Bool
    let compact: Bool
    let focused: Bool
    let select: (BollardPin) -> Void
    let activate: () -> Void
    let hosts: () -> Void
    @ViewBuilder let detail: () -> Detail
    @State private var tool: StreamTool = .conversation
    @State private var info = false

    private var conversation: BollardConversation {
        guard let row, console.isHostReadyForInput(row.hostID),
              !console.hostsAwaitingSnapshot.contains(row.hostID) else {
            return BollardConversation(lead: nil, members: [])
        }
        let agents = Dictionary(uniqueKeysWithValues: console.agents.lazy.filter {
            $0.hostID == row.hostID && !self.console.isSavedChat($0.id)
        }.map { ($0.id.paneID, $0) })
        let members = console.terminals.filter { $0.hostID == row.hostID && !$0.isRestarting }.map { terminal in
            let agent = agents[terminal.paneID]
            let report = terminal.pendingReport
            return BollardConversation.Member(id: terminal.paneID, parent: terminal.parentPaneID,
                name: terminal.paneLabel ?? agent?.agent.displayName ?? terminal.displayTitle,
                status: agent?.agent.status.rawValue ?? "unknown",
                kind: report?.kind, title: report?.title ?? "", message: report?.message ?? "")
        }
        return BollardConversation(lead: row.id.paneID, members: members)
    }

    var body: some View {
        let state = conversation
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                Menu {
                    ForEach(choices, id: \.self) { p in
                        let host = console.agents.first { $0.id == p.agentID }?.hostName ?? ""
                        Button { select(p) } label: {
                            Text(verbatim: "\(p.name) · \(host) · \(p.role ?? p.pane)")
                        }
                    }
                    Button("Manage hosts", action: hosts)
                } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(index == 0 ? "Marketing" : "Work").font(.caption2).foregroundStyle(.secondary)
                        HStack(spacing: 3) {
                            Text(pin?.name ?? String(localized: "Choose agent")).lineLimit(1)
                            Image(systemName: "chevron.down").font(.caption2)
                        }.font(.subheadline.bold())
                    }
                }
                Spacer(minLength: 0)
                if compact {
                    Button {
                        if state.tone == .attention { tool = .questions }
                        activate()
                    } label: {
                        BollardConversationButtonLabel(tone: state.tone, labels: wide, active: false)
                    }
                } else {
                    BollardToolsBar(tool: tool, showsInfo: info, labels: wide, identity: "\(index)",
                                    tone: state.tone, select: {
                                        tool = $0
                                        if $0 == .conversation { activate() }
                                    }, toggleInfo: { info.toggle() })
                }
            }.padding(.horizontal, 6).frame(minHeight: 44)
            if !compact {
                Divider()
                if let row, let pin {
                    GeometryReader { frame in
                        VStack(spacing: 0) {
                            if tool != .conversation {
                                Group {
                                    if tool == .questions {
                                        BollardRequestsView(requests: state.requests, lead: row.id,
                                                            console: console, close: { tool = .conversation })
                                    } else {
                                        BollardStreamToolPane(tool: tool, pin: pin, row: row, console: console)
                                    }
                                }.id(tool).id(pin).frame(height: max(52, frame.size.height * 0.4))
                                Divider()
                            }
                            if info && !wide { inspector(row, tone: state.tone) }
                            HStack(spacing: 0) {
                                if focused { detail() } else {
                                    Button {
                                        if state.tone == .attention { tool = .questions }
                                        activate()
                                    } label: {
                                        BollardConversationPreview(row: row, console: console, tone: state.tone)
                                            .id(pin).contentShape(Rectangle())
                                    }.accessibilityHint(state.tone == .attention ? "Show pending requests" : "Open this conversation")
                                }
                                if info && wide { inspector(row, tone: state.tone).frame(width: frame.size.width * 0.24) }
                            }.frame(maxHeight: .infinity)
                        }
                    }
                } else {
                    VStack(spacing: 6) {
                        Text(pin == nil ? "Choose a connected agent" : "Waiting for this agent")
                        Button("Manage hosts", action: hosts).foregroundStyle(.tint)
                    }.font(.callout).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }.background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
    }

    private func inspector(_ row: ConsoleAgent, tone: BollardConversation.Tone) -> some View {
        ViewThatFits {
            HStack { inspectorLabels(row, tone: tone) }
            VStack(alignment: .leading) { inspectorLabels(row, tone: tone) }
        }.font(.caption).padding(6)
    }

    @ViewBuilder private func inspectorLabels(_ row: ConsoleAgent, tone: BollardConversation.Tone) -> some View {
        Text(row.hostName)
        Text(row.agent.displayName)
        BollardStatusText(tone: tone, status: row.agent.status)
    }
}

private struct BollardConversationPreview: View {
    let row: ConsoleAgent
    let console: ConsoleStore
    let tone: BollardConversation.Tone
    @State private var text = ""
    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                BollardStatusText(tone: tone, status: row.agent.status)
                Spacer()
                Label("Open chat", systemImage: "bubble.left")
            }.font(.caption)
            Text(text).font(.caption.monospaced()).lineLimit(7)
            Spacer(minLength: 0)
        }.padding(8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: "\(row.agent.status.rawValue)/\(console.hostConnectionGenerations[row.hostID] ?? 0)") {
            do {
                let screen = try await console.readAgentScreen(row.id.paneID, on: row.hostID,
                                                              keepingTo: console.corePin(on: row.hostID))
                try Task.checkCancellation()
                text = screen.rows.map(\.trimmedText).filter { !$0.isEmpty }.suffix(8).joined(separator: "\n")
            } catch {
                if !Task.isCancelled { text = error.localizedDescription }
            }
        }
    }
}

private struct BollardStatusText: View {
    let tone: BollardConversation.Tone
    let status: AgentStatus

    var body: some View {
        switch tone {
        case .attention: Label("Needs you", systemImage: "exclamationmark.bubble").foregroundStyle(Color(uiColor: AgentStatusPalette.yellowInk))
        case .ready: Label("Ready", systemImage: "checkmark.bubble").foregroundStyle(Color(uiColor: AgentStatusPalette.greenInk))
        case .failure: Text("Error").foregroundStyle(.red)
        case .neutral:
            Text(status == .working ? "Working" : "Status unavailable").foregroundStyle(.secondary)
        }
    }
}
