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
    @Environment(\.horizontalSizeClass) private var sizeClass
    @SceneStorage("bollard.split.enabled") private var wantsSplit = false
    @SceneStorage("bollard.split.arrangement") private var savedArrangement: Data?
    @State private var arrangement = BollardSplitStreams()
    @State private var onInnerDisplay: Bool?
    @State private var leftLandings = 0
    @State private var rightLandings = 0
    @State private var rightTool: StreamTool = .conversation
    @State private var rightKeyboard = TerminalKeyboardHandoff(hardwareKeyboard: .system)
    @State private var rightInset = TerminalKeyboardInset()
    @State private var keyboard = TerminalKeyboardHandoff(hardwareKeyboard: .system)
    @State private var inset = TerminalKeyboardInset()
    @State private var railBand = NavigationBarBand()
    @State private var sheet: DashboardSheet?
    @State private var folded = false
    @State private var tool: StreamTool = .conversation
    @State private var settingsHost: UUID?
    @State private var showHelper = false

    private enum DashboardSheet: Int, Identifiable {
        case hosts, settings, addStream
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

    private var offersSplit: Bool {
        onInnerDisplay == true || (UIDevice.current.userInterfaceIdiom == .pad && sizeClass == .regular)
    }

    private var isSplit: Bool { offersSplit && wantsSplit }

    var body: some View {
        NavigationStack {
            streams
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) { hostMenu }
                    ToolbarItem(placement: .primaryAction) {
                        Button("Add stream", systemImage: "plus", action: openStreamPicker)
                            .accessibilityIdentifier("bollard.addStream")
                    }
                    if offersSplit {
                        ToolbarItem(placement: .primaryAction) {
                            Button {
                                wantsSplit.toggle()
                            } label: {
                                Label {
                                    Text(wantsSplit ? "Use one screen" : "Split streams")
                                } icon: {
                                    Image(systemName: wantsSplit ? "rectangle" : "rectangle.split.2x1")
                                        .rotationEffect(.degrees(railBand.portraitWindow ? 90 : 0))
                                }
                            }
                            .accessibilityIdentifier("bollard.split")
                            .accessibilityValue(wantsSplit ? Text("On") : Text("Off"))
                        }
                    }
                }
                .background { NavigationBarTopReader(inWindow: true) { railBand = $0 }.allowsHitTesting(false) }
                .environment(\.bollardRailBand, railBand)
                .prioritizesVerticalDetailToolbar()
                .modifier(FoldedDisplayTypography(hasDivision: onInnerDisplay))
                .readsVerticalToolbar()
        }
        .onGeometryChange(for: Bool.self) { proxy in
            #if compiler(>=6.4)
            if #available(iOS 27.1, *) {
                return !proxy.reservedRegions(kind: .division, options: .includeInactive).isEmpty
            }
            #endif
            return false
        } action: { onInnerDisplay = $0 }
        .onAppear {
            if let savedArrangement, let restored = try? JSONDecoder().decode(BollardSplitStreams.self, from: savedArrangement) {
                arrangement = restored
            }
        }
        .onChange(of: arrangement) { _, value in savedArrangement = try? JSONEncoder().encode(value) }
    }

    private var streams: some View {
        let choices = candidates()
        let selected = selectedPin
        let live = selected.flatMap { pin in choices.first(where: pin.matches) }
        let rows = Dictionary(uniqueKeysWithValues: app.console.agents.map { ($0.id, $0) })
        let states = conversationStates(choices, rows: rows)
        let liveRows = Dictionary(uniqueKeysWithValues: choices.compactMap { pin in rows[pin.agentID].map { (pin, $0) } })
        let focused = live ?? selected
        // Console ordering can change with activity. Keep headers in terminal order.
        var roster = choices
        let remembered = isSplit ? [selected, arrangement.left, arrangement.right] : [selected]
        for pin in remembered.compactMap({ $0 }) where !roster.contains(where: pin.matches) {
            roster.append(pin)
        }
        let pins = roster.sorted { a, b in
            if a.host != b.host { return a.host.uuidString < b.host.uuidString }
            if a.pane != b.pane { return a.pane.localizedStandardCompare(b.pane) == .orderedAscending }
            return (a.created ?? 0) < (b.created ?? 0)
        }
        return Group {
            if pins.isEmpty {
                VStack {
                    Spacer()
                    Text("No connected agents")
                    Button("Manage hosts", action: openHosts).foregroundStyle(.tint)
                    Spacer()
                }
            } else if isSplit {
                let actionsSide = arrangement.foldedActionsSide(among: pins)
                BollardSplitDeck(stacked: railBand.portraitWindow) { side in
                    column(side, pins: pins, rows: liveRows, states: states, offersFoldedActions: side == actionsSide)
                }
            } else {
                column(nil, pins: pins, rows: liveRows, states: states, offersFoldedActions: true)
            }
        }
        .background(Color(uiColor: .systemBackground).ignoresSafeArea(.container))
        .buttonStyle(.plain)
        .onChange(of: isSplit, initial: true) { _, splitting in
            if splitting {
                arrangement.enter(with: pins, focus: focused)
            }
            folded = false
        }
        .onChange(of: choices, initial: true) { _, current in
            if isSplit { arrangement.seedIfNeeded(with: pins, focus: focused) }
            if let id = router.path.last {
                if selectedPin?.agentID != id { land(id, choices: current) }
            } else if router.pendingTarget == nil,
                      let active = selectedPin ?? current.first, current.contains(where: active.matches) {
                select(active)
            }
        }
        .onChange(of: router.path.last, initial: true) { _, id in
            if let id, selectedPin?.agentID != id { land(id, choices: choices) }
        }
        .onChange(of: router.repeatLandings) {
            if let id = router.path.last {
                land(id, choices: choices)
                if isSplit, let selectedPin {
                    if arrangement.side(of: selectedPin) == .left { leftLandings += 1 } else { rightLandings += 1 }
                }
            }
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .addStream:
                BollardStreamPicker(hosts: app.hostStore.consoleHosts.filter { $0.serverKind == .herdrCore },
                    pins: choices, initialPin: selectedPin, console: app.console, split: isSplit, stacked: railBand.portraitWindow,
                    open: { requested, side in
                        guard let pin = candidates().first(where: requested.matches) else { return }
                        if isSplit, let side, arrangement.side(of: pin) != side {
                            arrangement.move(pin, among: candidates())
                        }
                        activate(pin)
                        toolBinding(for: isSplit ? arrangement.side(of: pin) : nil).wrappedValue =
                            states[pin.agentID]?.tone == .attention ? .questions : .conversation
                        sheet = nil
                    }, manageHosts: openHosts)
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

    private func toolBinding(for side: BollardSplitStreams.Side?) -> Binding<StreamTool> {
        side == .right ? $rightTool : $tool
    }

    @ViewBuilder
    private func column(_ side: BollardSplitStreams.Side?, pins: [BollardPin],
                        rows: [BollardPin: ConsoleAgent], states: [ConsoleAgent.ID: BollardConversation],
                        offersFoldedActions: Bool) -> some View {
        let members = side.map { target in pins.filter { arrangement.side(of: $0) == target } } ?? pins
        let openPin = side.map { arrangement.expanded(on: $0) } ?? (folded ? nil : selectedPin)
        let expanded = openPin.flatMap { open in members.first(where: open.matches) }
        let paneTool = toolBinding(for: side)
        if members.isEmpty && !offersFoldedActions {
            Text("Move a stream here").font(.callout).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            BollardStreamAccordion(streams: members, expanded: expanded, managesToolbarSpace: side == nil,
                                   foldedActions: offersFoldedActions ? foldedActions : nil) { pin in
                let row = rows[pin]
                let state = row.flatMap { states[$0.id] }
                let hint = state?.requests.first.map { request in
                    [request.name, request.title.isEmpty ? request.message : request.title]
                        .filter { !$0.isEmpty }.joined(separator: " · ")
                } ?? [pin.role, row?.hostName].compactMap { $0 }.joined(separator: " · ")
                HStack(spacing: 0) {
                    BollardStreamHeader(name: pin.name, detail: hint, expanded: expanded == pin) {
                        if expanded == pin {
                            if let side { arrangement.collapse(side) } else { folded = true }
                        } else {
                            activate(pin)
                            paneTool.wrappedValue = state?.tone == .attention ? .questions : .conversation
                        }
                    } status: {
                        if let row, let state {
                            BollardStatusText(tone: state.tone, status: row.agent.status,
                                              connected: app.console.isHostReadyForInput(row.hostID))
                        } else {
                            AgentActivityLabel(status: .unknown, title: String(localized: "Offline"))
                        }
                    }.accessibilityIdentifier("bollard.stream.\(pin.pane)")
                    if let side {
                        let move = BollardStreamMove(from: side, stacked: railBand.portraitWindow)
                        Button {
                            let movedTool: StreamTool = expanded == pin ? paneTool.wrappedValue : .conversation
                            arrangement.move(pin, among: pins)
                            if expanded == pin { paneTool.wrappedValue = .conversation }
                            activate(pin)
                            toolBinding(for: arrangement.side(of: pin)).wrappedValue = movedTool
                        } label: {
                            Image(systemName: move.symbol)
                                .font(.caption.weight(.semibold)).frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(move.label(for: pin.name))
                        .accessibilityIdentifier("bollard.move.\(pin.pane)")
                    }
                }
            } detail: { pin in
                let row = rows[pin]
                BollardLane(pin: pin, row: row, host: app.hostStore.consoleHosts.first { $0.id == pin.host }, console: app.console, tool: paneTool,
                            state: row.flatMap { states[$0.id] } ?? BollardConversation(lead: nil, members: []),
                            manageHosts: openHosts) {
                    if let row {
                        AgentDetailView(agent: row, console: app.console, terminal: app.terminal,
                            inputMode: app.inputMode, detailSurface: app.detailSurface,
                            hosts: app.hostStore.consoleHosts, activity: app.activity,
                            keyboardHandoff: side == .right ? rightKeyboard : keyboard,
                            keyboardInset: side == .right ? rightInset : inset,
                            stage: AgentDetailStage(isVisible: {
                                isExpanded(pin) && app.console.detailAgent(for: row.id) != nil
                            }, hostID: row.hostID, console: app.console, sceneRouting: routing),
                            onSwitch: { id in land(id, choices: candidates()) },
                            onClosed: { closed(pin) },
                            repeatLandings: side == nil ? router.repeatLandings : (side == .right ? rightLandings : leftLandings))
                    }
                }
                .environment(\.streamOwnsToolbar, side == nil || selectedPin?.matches(pin) == true)
                .onPreferenceChange(StreamInputFocusKey.self) { id in
                    if side != nil, id == pin.agentID { focus(pin) }
                }
                .simultaneousGesture(TapGesture().onEnded { if side != nil { focus(pin) } })
            }
        }
    }

    private func isExpanded(_ pin: BollardPin) -> Bool {
        if isSplit { return arrangement.expanded(on: arrangement.side(of: pin))?.matches(pin) == true }
        return !folded && selectedPin?.matches(pin) == true
    }

    private func focus(_ pin: BollardPin) {
        if isExpanded(pin), selectedPin?.matches(pin) != true { select(pin) }
    }

    private func activate(_ pin: BollardPin) {
        if isSplit { arrangement.open(pin) }
        folded = false
        select(pin)
    }

    private func closed(_ pin: BollardPin) {
        if isSplit, isExpanded(pin) { arrangement.collapse(arrangement.side(of: pin)) }
        guard selectedPin?.matches(pin) == true else { return }
        saved = Data()
        router.path = []
        if let other = candidates().first(where: { !$0.matches(pin) }) { activate(other) }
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

    private func openStreamPicker() { sheet = .addStream }
    private func openSettings() { sheet = .settings }

    private var foldedActions: BollardFoldedStreamActions {
        BollardFoldedStreamActions(addStream: openStreamPicker, settings: openSettings)
    }

    private var hostMenu: some View {
        Menu("Hosts and settings", systemImage: "gearshape") {
            Button("Manage hosts", systemImage: "server.rack", action: openHosts)
            Button("Settings", systemImage: "gearshape", action: openSettings)
        }
        .accessibilityIdentifier("bollard.hosts")
    }

    private func openHosts() {
        settingsHost = nil
        showHelper = false
        sheet = .hosts
    }

    private func select(_ pin: BollardPin) {
        if !isSplit && selectedPin?.matches(pin) != true { tool = .conversation }
        if saved == nil || selectedPin != pin { saved = try? JSONEncoder().encode(pin) }
        if router.path.last != pin.agentID { router.path = [pin.agentID] }
    }

    private func land(_ id: ConsoleAgent.ID, choices: [BollardPin]) {
        guard let pin = choices.first(where: { $0.agentID == id }) else { return }
        // Restoring a scene route must not override a pin protecting a recycled address.
        if let selectedPin, selectedPin.agentID == id && !selectedPin.matches(pin) { return }
        sheet = nil
        activate(pin)
    }
}

struct BollardComposerHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct BollardLane<Detail: View>: View {
    let pin: BollardPin?
    let row: ConsoleAgent?
    let host: Host?
    let console: ConsoleStore
    @Binding var tool: StreamTool
    let state: BollardConversation
    let manageHosts: () -> Void
    @ViewBuilder let detail: () -> Detail
    @Environment(\.bollardRailInsets) private var railInsets
    @State private var info = false
    @State private var section: StreamInfo = .agent
    @State private var pendingDialog: StreamPendingDialog?
    @State private var timelineMenu: StreamTimelineMenu?
    @State private var composerHeight: CGFloat = 0
    @State private var lastQuestionActivity = BollardQuestionActivity()
    @State private var inspectingEmptyQuestions = false

    private struct QuestionSelection: Equatable {
        let activity: BollardQuestionActivity
        let tool: StreamTool
    }

    private var visibleDialog: StreamPendingDialog? {
        guard let dialog = pendingDialog, dialog.agent == row?.id, dialog.store.replacesComposer else { return nil }
        return dialog
    }

    private var questionActivity: BollardQuestionActivity {
        var generation: Int?
        var panes = Set(state.requests.map(\.id))
        let dialog = visibleDialog
        if let dialog {
            switch dialog.store.content {
            case .card, .generic:
                panes.insert(dialog.agent.paneID)
                generation = dialog.store.dialogGeneration
            case .unreadable, .none: break
            }
        }
        let current = row.map { console.isHostReadyForInput($0.hostID) && !console.hostsAwaitingSnapshot.contains($0.hostID) } ?? false
        return BollardQuestionActivity(requesters: panes, nativeGeneration: generation,
                                      hasNativePanel: dialog != nil, hasCurrentInventory: current)
    }

    var body: some View {
        GeometryReader { frame in
            VStack(spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    tools(labels: frame.size.width >= 620)
                    tools(labels: false)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 6)
                .padding(railInsets)
                Divider()
                if let row, let pin {
                    GeometryReader { body in
                        VStack(spacing: 0) {
                            if tool != .conversation {
                                Group {
                                    if tool == .questions {
                                        BollardRequestsView(requests: state.requests, lead: row.id, console: console,
                                                            dialog: visibleDialog,
                                                            close: { tool = .conversation })
                                            .modifier(QuestionsReadingPreferences())
                                    } else {
                                        BollardStreamToolPane(tool: tool, pin: pin, row: row, console: console)
                                    }
                                }
                                .padding(railInsets)
                                .id(tool)
                                .frame(height: tool == .questions
                                    ? min(body.size.height * 0.58, max(44, body.size.height - composerHeight - 44))
                                    : body.size.height * 0.4)
                                Divider()
                            }
                            detail()
                                .environment(\.laneInspector, BollardLaneInspector(pin: pin, row: row, host: host,
                                    console: console, tone: state.tone, isPresented: $info, section: $section))
                                .environment(\.insideStreamPane, true)
                                .environment(\.streamToolSelection, $tool)
                                .onPreferenceChange(StreamPendingDialogKey.self) { pendingDialog = $0 }
                                .onPreferenceChange(StreamTimelineMenuKey.self) { timelineMenu = $0 }
                                .onPreferenceChange(BollardComposerHeight.self) { composerHeight = $0 }
                                .environment(\.detailSurfaceEdges, [])
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                        }
                    }
                } else {
                    VStack(spacing: 8) {
                        Text(pin == nil ? "No connected agents" : "Waiting for this agent")
                        Button("Manage hosts", action: manageHosts).foregroundStyle(.tint)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .onChange(of: QuestionSelection(activity: questionActivity, tool: tool), initial: true) { _, selection in
            let activity = selection.activity
            if activity.hasPendingContent || selection.tool != .questions { inspectingEmptyQuestions = false }
            let next = activity.tool(after: lastQuestionActivity, current: selection.tool,
                                     inspectingEmptyQuestions: inspectingEmptyQuestions)
            lastQuestionActivity = activity
            if tool != next { tool = next }
        }
    }

    private func tools(labels: Bool) -> some View {
        BollardToolsBar(tool: tool, showsInfo: info, labels: labels, identity: pin?.pane ?? "stream",
                        tone: state.tone, select: { selected in
            inspectingEmptyQuestions = selected == .questions && !questionActivity.hasPendingContent
            tool = selected
        }, toggleInfo: { info.toggle() }) {
            if let timelineMenu, timelineMenu.agent == row?.id { timelineMenu }
        }
    }

}

private struct BollardLaneInspector: View {
    let pin: BollardPin
    let row: ConsoleAgent
    let host: Host?
    let console: ConsoleStore
    let tone: BollardConversation.Tone
    @Binding var isPresented: Bool
    @Binding var section: StreamInfo

    var streamKey: String {
        "\(pin.host.uuidString).\(pin.checkout ?? pin.pane).\(pin.role ?? "").\(pin.name)"
    }

    var body: some View {
        BollardInfoPane(section: $section, close: { isPresented = false }) {
            if section == .agent {
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: row.agent.displayName).fontWeight(.medium)
                    BollardStatusText(tone: tone, status: row.agent.status,
                                      connected: console.isHostReadyForInput(row.hostID))
                        .modifier(AgentStatusExplanationPresenter(console: console, agentID: row.id))
                    if let path = pin.checkout {
                        Text(verbatim: path).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
            } else {
                BollardCheckoutInfo(section: section, pin: pin, host: host, console: console)
                    .id(section)
            }
        }
    }
}

private extension EnvironmentValues {
    @Entry var laneInspector: BollardLaneInspector? = nil
}

/// Installed on the output surface, inside the stream toolbar and the input controls' insets.
struct BollardOutputInspector: ViewModifier {
    @Environment(\.laneInspector) private var inspector

    func body(content: Content) -> some View {
        if let inspector {
            BollardInspectorLayout(isPresented: inspector.isPresented, streamKey: inspector.streamKey) {
                content
            } inspector: {
                inspector
            }
        } else {
            content
        }
    }
}

private struct BollardStatusText: View {
    let tone: BollardConversation.Tone
    let status: AgentStatus
    let connected: Bool
    @Environment(\.showAgentStatusExplanation) private var showExplanation
    @Environment(\.font) private var font

    var body: some View {
        if !connected {
            AgentActivityLabel(status: .unknown, title: String(localized: "Offline"))
        } else {
            switch tone {
            case .attention:
                AgentActivityLabel(status: .blocked, title: status == .blocked
                    ? String(localized: "Blocked") : String(localized: "Needs you"))
            case .ready:
                AgentActivityLabel(status: .done, title: String(localized: "Ready"))
            case .failure:
                AgentActivityLabel(status: .error, title: String(localized: "Error"))
            case .neutral:
                if status == .working {
                    AgentActivityLabel(status: .working, title: String(localized: "Working"))
                } else if status == .unknown, let showExplanation {
                    UnknownAgentStatusButton(show: showExplanation, font: font ?? .caption2)
                } else {
                    AgentActivityLabel(status: .unknown, title: String(localized: "Status unavailable"))
                }
            }
        }
    }
}

/// The Duo's outer display has a side toolbar and no hinge division. The inner
/// display keeps its division even while the hinge region is inactive.
private struct FoldedDisplayTypography: ViewModifier {
    let hasDivision: Bool?
    @Environment(\.usesVerticalToolbar) private var hasSideToolbar
    @AppStorage(ChatTextSettings.foldedReductionKey) private var reduction = ChatTextSettings.defaultFoldedReduction

    func body(content: Content) -> some View {
        content.environment(\.foldedReadingScale, ChatTextSettings.foldedScale(reduction: reduction,
            isPhone: UIDevice.current.userInterfaceIdiom == .phone, hasSideToolbar: hasSideToolbar, hasDivision: hasDivision))
    }
}

extension EnvironmentValues {
    @Entry var bollardRailBand = NavigationBarBand()
    @Entry var streamToolSelection: Binding<StreamTool>? = nil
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
