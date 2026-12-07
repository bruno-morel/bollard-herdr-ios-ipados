import BollardDashboard
import SwiftUI

private extension BollardPin {
    var agentID: ConsoleAgent.ID { .init(hostID: host, paneID: pane) }
}

struct BollardLiveDashboard: View {
    let app: HeelerAppModel
    let router: AgentNotificationRouter
    @Environment(\.agentSceneRouting) private var routing
    @SceneStorage("bollard.selected.v2") private var saved: Data?
    @SceneStorage("bollard.lanes.v1") private var oldLanes = Data()
    @SceneStorage("bollard.focus.v1") private var oldFocus = 0
    @State private var keyboard = TerminalKeyboardHandoff(hardwareKeyboard: .system)
    @State private var inset = TerminalKeyboardInset()
    @State private var railBand = NavigationBarBand()
    @State private var sheet: DashboardSheet?
    @State private var folded = false
    @State private var tool: StreamTool = .conversation
    @State private var settingsHost: UUID?
    @State private var showHelper = false

    private enum DashboardSheet: Int, Identifiable {
        case hosts, settings
        var id: Self { self }
    }

    private var selectedPin: BollardPin? {
        BollardPin.restore(selection: saved, previousLanes: oldLanes, focus: oldFocus)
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
        NavigationStack {
            streams
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .primaryAction) { hostMenu } }
                .background { NavigationBarTopReader(inWindow: true) { railBand = $0 }.allowsHitTesting(false) }
                .environment(\.bollardRailBand, railBand)
                .prioritizesVerticalDetailToolbar()
                .readsVerticalToolbar()
        }
    }

    private var streams: some View {
        let choices = candidates()
        let selected = selectedPin
        let live = selected.flatMap { pin in choices.first(where: pin.matches) }
        let rows = Dictionary(uniqueKeysWithValues: app.console.agents.map { ($0.id, $0) })
        let states = conversationStates(choices, rows: rows)
        let focused = live ?? selected
        // Console ordering can change with activity. Keep headers in terminal order.
        let pins = (choices + (live == nil ? [selected].compactMap { $0 } : [])).sorted { a, b in
            if a.host != b.host { return a.host.uuidString < b.host.uuidString }
            if a.pane != b.pane { return a.pane.localizedStandardCompare(b.pane) == .orderedAscending }
            return (a.created ?? 0) < (b.created ?? 0)
        }
        let expanded = folded ? nil : focused
        return Group {
            if pins.isEmpty {
                VStack {
                    Spacer()
                    Text("No connected agents")
                    Button("Manage hosts", action: openHosts).foregroundStyle(.tint)
                    Spacer()
                }
            } else {
                BollardStreamAccordion(streams: pins, expanded: expanded) { pin in
                    let row = live == nil && selected == pin ? nil : rows[pin.agentID]
                    let state = row.flatMap { states[$0.id] }
                    let hint = state?.requests.first.map { request in
                        [request.name, request.title.isEmpty ? request.message : request.title]
                            .filter { !$0.isEmpty }.joined(separator: " · ")
                    } ?? [pin.role, row?.hostName].compactMap { $0 }.joined(separator: " · ")
                    BollardStreamHeader(name: pin.name, detail: hint, expanded: expanded == pin) {
                        if expanded == pin {
                            folded = true
                        } else {
                            select(pin)
                            folded = false
                            tool = state?.tone == .attention ? .questions : .conversation
                        }
                    } status: {
                        if let row, let state {
                            BollardStatusText(tone: state.tone, status: row.agent.status,
                                              connected: app.console.isHostReadyForInput(row.hostID))
                        } else {
                            Label("Offline", systemImage: "wifi.slash").foregroundStyle(.secondary)
                        }
                    }.accessibilityIdentifier("bollard.stream.\(pin.pane)")
                } detail: { pin in
                    let row = live == pin ? rows[pin.agentID] : nil
                    BollardLane(pin: pin, row: row, console: app.console, tool: $tool,
                                state: row.flatMap { states[$0.id] } ?? BollardConversation(lead: nil, members: []),
                                manageHosts: openHosts) {
                        if let row, let live {
                            AgentDetailView(agent: row, console: app.console, terminal: app.terminal,
                                inputMode: app.inputMode, detailSurface: app.detailSurface,
                                hosts: app.hostStore.consoleHosts, activity: app.activity,
                                keyboardHandoff: keyboard, keyboardInset: inset,
                                stage: AgentDetailStage(isVisible: {
                                    selectedPin?.matches(live) == true && app.console.detailAgent(for: row.id) != nil
                                }, hostID: row.hostID, console: app.console, sceneRouting: routing),
                                onSwitch: { id in land(id, choices: candidates()) },
                                onClosed: {
                                    guard selectedPin?.matches(live) == true else { return }
                                    saved = Data()
                                    router.path = []
                                    if let other = candidates().first(where: { !$0.matches(live) }) {
                                        select(other)
                                    }
                                }, repeatLandings: router.repeatLandings)
                        }
                    }
                }
            }
        }
        .background(Color(uiColor: .systemBackground).ignoresSafeArea(.container))
        .buttonStyle(.plain)
        .onChange(of: choices, initial: true) { _, current in
            if let id = router.path.last {
                if selectedPin?.agentID != id { land(id, choices: current) }
            } else if router.pendingTarget == nil,
                      let active = selectedPin ?? current.first, current.contains(where: active.matches) {
                select(active)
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

    private func conversationStates(_ choices: [BollardPin], rows: [ConsoleAgent.ID: ConsoleAgent])
        -> [ConsoleAgent.ID: BollardConversation] {
        let terminals = Dictionary(grouping: app.console.terminals.filter { !$0.isRestarting }, by: \.hostID)
        var states: [ConsoleAgent.ID: BollardConversation] = [:]
        for (host, agents) in Dictionary(grouping: choices, by: \.host) {
            let ready = app.console.isHostReadyForInput(host) && !app.console.hostsAwaitingSnapshot.contains(host)
            let members = (ready ? terminals[host] ?? [] : []).map { terminal in
                let agent = rows[ConsoleAgent.ID(hostID: host, paneID: terminal.paneID)]
                let report = terminal.pendingReport
                return BollardConversation.Member(id: terminal.paneID, parent: terminal.parentPaneID,
                    name: terminal.paneLabel ?? agent?.agent.displayName ?? terminal.displayTitle,
                    status: agent?.agent.status.rawValue ?? "unknown", kind: report?.kind,
                    title: report?.title ?? "", message: report?.message ?? "")
            }
            let family = BollardConversation.Inventory(members)
            for agent in agents { states[agent.agentID] = family.conversation(for: agent.pane) }
        }
        return states
    }

    private var hostMenu: some View {
        Menu("Hosts and settings", systemImage: "gearshape") {
            Button("Manage hosts", systemImage: "server.rack", action: openHosts)
            Button("Settings", systemImage: "gearshape") { sheet = .settings }
        }
        .accessibilityIdentifier("bollard.hosts")
    }

    private func openHosts() {
        settingsHost = nil
        showHelper = false
        sheet = .hosts
    }

    private func select(_ pin: BollardPin) {
        if selectedPin?.matches(pin) != true { tool = .conversation }
        if saved == nil || selectedPin != pin { saved = try? JSONEncoder().encode(pin) }
        if router.path.last != pin.agentID { router.path = [pin.agentID] }
    }

    private func land(_ id: ConsoleAgent.ID, choices: [BollardPin]) {
        guard let pin = choices.first(where: { $0.agentID == id }) else { return }
        // Restoring a scene route must not override a pin protecting a recycled address.
        if let selectedPin, selectedPin.agentID == id && !selectedPin.matches(pin) { return }
        sheet = nil
        folded = false
        select(pin)
    }
}

private struct BollardLane<Detail: View>: View {
    let pin: BollardPin?
    let row: ConsoleAgent?
    let console: ConsoleStore
    @Binding var tool: StreamTool
    let state: BollardConversation
    let manageHosts: () -> Void
    @ViewBuilder let detail: () -> Detail
    @Environment(\.bollardRailInsets) private var railInsets
    @State private var info = false
    @State private var section: StreamInfo = .agent

    var body: some View {
        GeometryReader { frame in
            let wide = frame.size.width >= 620
            VStack(spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    tools(labels: wide)
                    tools(labels: false)
                }.frame(maxWidth: .infinity, alignment: .trailing).padding(.horizontal, 6).padding(railInsets)
                Divider()
                if let row, let pin {
                    GeometryReader { body in
                        VStack(spacing: 0) {
                            if tool != .conversation {
                                Group {
                                    if tool == .questions {
                                        BollardRequestsView(requests: state.requests, lead: row.id, console: console,
                                                            close: { tool = .conversation })
                                    } else {
                                        BollardStreamToolPane(tool: tool, pin: pin, row: row, console: console)
                                    }
                                }.padding(info ? EdgeInsets() : railInsets).id(tool).frame(height: body.size.height * (tool == .questions ? 0.58 : 0.4))
                                Divider()
                            }
                            GeometryReader { remaining in
                                let beside = remaining.size.width >= 560
                                let width = min(250, remaining.size.width * 0.33)
                                let height = min(184, remaining.size.height * 0.48)
                                detail()
                                    .environment(\.bollardRailInsets, info ? EdgeInsets() : railInsets)
                                    .environment(\.insideStreamPane, true)
                                    .environment(\.detailSurfaceEdges, [])
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    .clipped()
                                    .padding(.trailing, info && beside ? width : 0)
                                    .padding(.top, info && !beside ? height : 0)
                                    .overlay(alignment: .topTrailing) {
                                        if info {
                                            BollardInfoPane(section: $section, close: { info = false }) {
                                                if section == .agent {
                                                    VStack(alignment: .leading, spacing: 5) {
                                                        Text(verbatim: row.agent.displayName).fontWeight(.medium)
                                                        BollardStatusText(tone: state.tone, status: row.agent.status,
                                                            connected: console.isHostReadyForInput(row.hostID))
                                                        if let path = pin.checkout {
                                                            Text(verbatim: path).font(.caption).textSelection(.enabled)
                                                        }
                                                    }
                                                } else {
                                                    BollardCheckoutInfo(section: section, pin: pin, console: console)
                                                        .id(section)
                                                }
                                            }.frame(width: beside ? width : nil, height: beside ? nil : height)
                                        }
                                    }
                            }
                        }
                        .padding(info ? railInsets : EdgeInsets())
                    }
                } else {
                    VStack(spacing: 8) {
                        Text(pin == nil ? "No connected agents" : "Waiting for this agent")
                        Button("Manage hosts", action: manageHosts).foregroundStyle(.tint)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private func tools(labels: Bool) -> some View {
        BollardToolsBar(tool: tool, showsInfo: info, labels: labels, identity: pin?.pane ?? "stream",
                        tone: state.tone, select: { tool = $0 }, toggleInfo: { info.toggle() })
    }

}

private struct BollardStatusText: View {
    let tone: BollardConversation.Tone
    let status: AgentStatus
    var connected = true

    var body: some View {
        if connected {
            switch tone {
            case .attention:
                Label("Needs you", systemImage: "exclamationmark.bubble").foregroundStyle(Color(uiColor: AgentStatusPalette.yellowInk))
            case .ready:
                Label("Ready", systemImage: "checkmark.bubble").foregroundStyle(Color(uiColor: AgentStatusPalette.greenInk))
            case .failure: Text("Error").foregroundStyle(.red)
            case .neutral: Text(status == .working ? "Working" : "Status unavailable").foregroundStyle(.secondary)
            }
        } else {
            Label("Offline", systemImage: "wifi.slash").foregroundStyle(.secondary)
        }
    }
}

extension EnvironmentValues {
    @Entry var bollardRailBand = NavigationBarBand()
}

/// The composer can occupy the free width below the side bar. When it rises to
/// the bar (or the keyboard is open), keep its actions inside the safe column.
struct BollardComposerClearance: ViewModifier {
    let keyboardVisible: Bool
    @Environment(\.bollardRailInsets) private var insets
    @Environment(\.bollardRailBand) private var band
    @State private var besideBar = true

    func body(content: Content) -> some View {
        let hasRail = insets.leading > 0 || insets.trailing > 0
        let barBottom = band.bottom
        return content
            .padding(keyboardVisible || besideBar ? insets : EdgeInsets())
            .onGeometryChange(for: Bool.self) { bounds in
                guard hasRail else { return false }
                return barBottom <= 0 || bounds.frame(in: .global).minY < barBottom
            } action: { besideBar = $0 }
    }
}
