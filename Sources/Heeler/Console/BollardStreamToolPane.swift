import BollardDashboard
import SwiftUI

/// All reads go through the selected agent's saved host connection. These commands
/// inspect the existing workflow. Opening a pane never starts a job in the terminal.
struct BollardStreamToolPane: View {
    let tool: StreamTool
    let pin: BollardPin
    let row: ConsoleAgent
    let console: ConsoleStore
    @State private var path: String?
    @State private var revision = 0
    @State private var content: Content = .loading

    private struct FileRow: Decodable, Identifiable {
        let path: String
        let status: String
        var id: String { path }
    }
    private struct FileIndex: Decodable { let files: [FileRow]; let truncated: Bool }
    private struct FilePreview: Decodable { let text: String; let truncated: Bool }
    private struct Logs: Decodable { let logs: String; let state: String }
    private enum Content {
        case loading, files(FileIndex), text(String), failure(String)
    }
    private struct ReadKey: Equatable {
        let path: String?
        let revision: Int
        let connection: UInt64?
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                if path != nil {
                    Button { path = nil } label: { Image(systemName: "chevron.backward") }.accessibilityLabel("Back to files")
                }
                Text(path ?? tool.rawValue).bold().lineLimit(1)
                Spacer()
                Button { revision += 1 } label: { Image(systemName: "arrow.clockwise") }.accessibilityLabel("Refresh")
            }
            ScrollView {
                switch content {
                case .loading: ProgressView()
                case .text(let text): Text(verbatim: text).fontDesign(.monospaced).textSelection(.enabled)
                case .failure(let text): Text(verbatim: text).foregroundStyle(.secondary)
                case .files(let index):
                    LazyVStack(alignment: .leading) {
                        if index.files.isEmpty { Text("No matching files") }
                        ForEach(index.files) { file in
                            Button { path = file.path } label: {
                                Text(verbatim: [file.status, file.path].filter { !$0.isEmpty }.joined(separator: "  "))
                                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }
                        }
                        if index.truncated { Text("File list truncated") }
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }.modifier(BollardInfoTypography()).padding(6).background(Color.purple.opacity(0.06))
        .task(id: ReadKey(path: path, revision: revision, connection: console.hostConnectionGenerations[row.hostID])) {
            content = .loading
            do {
                let result = try await read()
                try Task.checkCancellation()
                content = result
            } catch {
                if !Task.isCancelled { content = .failure(error.localizedDescription) }
            }
        }
    }

    private func read() async throws -> Content {
        guard let checkout = pin.checkout, checkout.hasPrefix("/") else {
            return .failure(String(localized: "This agent hasn’t reported a checkout."))
        }
        let browser = [.docs, .files, .git].contains(tool)
        let mode = tool.rawValue.lowercased()
        let command: [String]
        if browser {
            command = ["repo-tui-data.py"] + (path.map { ["--mode", mode, "--", "preview", $0] } ?? [mode])
        } else {
            guard let role = pin.role, ["work", "studio"].contains(role),
                  !pin.name.isEmpty, !pin.name.hasPrefix("-") else {
                return .failure(String(localized: "This tool needs a managed Bollard stream."))
            }
            switch tool {
            case .docker: command = ["work", "observe", pin.name, "--json"]
            case .tests: command = ["work", "tests", "status", pin.name]
            case .review: command = ["work", "review", pin.name, "--status"]
            default: return .text("")
            }
        }
        let data = try await readStreamCommand(command, checkout: checkout, pin: pin, console: console)
        let decoder = JSONDecoder()
        if browser {
            if path != nil {
                let preview = try decoder.decode(FilePreview.self, from: data)
                return .text(preview.text + (preview.truncated ? "\n…" : ""))
            }
            return .files(try decoder.decode(FileIndex.self, from: data))
        }
        if tool == .docker {
            let logs = try decoder.decode(Logs.self, from: data)
            return .text(logs.logs.isEmpty ? String(localized: "No recent logs (\(logs.state)).") : logs.logs)
        }
        return .text(String(decoding: data, as: UTF8.self))
    }
}

private struct BollardReadError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

@MainActor private func readStreamCommand(_ command: [String], checkout: String,
                                          pin: BollardPin, console: ConsoleStore) async throws -> Data {
    func quote(_ value: String) -> String { "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'" }
    let script = """
    export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
    cd \(quote(checkout)) || exit 1
    exec "$HOME/.local/bin"/\(command.map(quote).joined(separator: " "))
    """
    let result = try await console.runGitHubSeamScript(Data(script.utf8), on: pin.host)
    if result.exitStatus != 0 {
        let message = String(decoding: result.stderr.isEmpty ? result.stdout : result.stderr, as: UTF8.self)
        throw BollardReadError(message.isEmpty ? String(localized: "The host returned an error.") : message)
    }
    return result.stdout
}

struct BollardCheckoutInfo: View {
    @Environment(\.bollardCompactInfo) private var compact
    let section: StreamInfo
    let pin: BollardPin
    let host: Host?
    let console: ConsoleStore
    @State private var revision = 0
    @State private var reading: Reading = .loading

    private enum Reading {
        case loading, message(String), branch(CheckoutChanges), containers(BollardContainers)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 2 : 6) {
            switch reading {
            case .loading: ProgressView()
            case .message(let message): Text(verbatim: message)
            case .branch(let changes):
                Label(changes.head.branchTitle, systemImage: "arrow.triangle.branch").fontWeight(.medium)
                if changes.isClean { Text("Clean working tree") }
                else if changes.isStatusTruncated { Text("At least \(changes.files.count) changed files") }
                else { Text("Changed files: \(changes.files.count)") }
            case .containers(let snapshot):
                if snapshot.services.isEmpty {
                    Text(snapshot.state == "unprepared" ? "No Docker stack prepared" : "No containers")
                }
                ForEach(snapshot.services.indices, id: \.self) { index in
                    let service = snapshot.services[index]
                    BollardContainerRow(service: service, hostAddress: hostAddress)
                }
            }
            Button { revision += 1 } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                .foregroundStyle(.tint).frame(minHeight: 44)
        }
        .task(id: revision) { await refresh() }
        .onChange(of: console.hostConnectionGenerations[pin.host]) { revision += 1 }
    }

    private var hostAddress: String? {
        guard let host else { return nil }
        return host.routes.first { $0.id == console.hostRouteIDs[pin.host] }?.address ?? host.address
    }

    private func refresh() async {
        reading = .loading
        guard let path = pin.checkout, path.hasPrefix("/") else {
            reading = .message(String(localized: "This agent hasn’t reported a checkout."))
            return
        }
        do {
            let next: Reading
            if section == .git {
                let value = try await console.readChanges(.init(directory: path), on: pin.host)
                next = .branch(value.changes)
            } else {
                guard pin.role != nil, !pin.name.isEmpty, !pin.name.hasPrefix("-") else {
                    reading = .message(String(localized: "This tool needs a managed Bollard stream."))
                    return
                }
                let data = try await readStreamCommand(["work", "observe", pin.name, "--status-only", "--metrics", "--json"],
                                                       checkout: path, pin: pin, console: console)
                next = .containers(try JSONDecoder().decode(BollardContainers.self, from: data))
            }
            try Task.checkCancellation()
            reading = next
        } catch {
            if !Task.isCancelled { reading = .message(error.localizedDescription) }
        }
    }
}

private struct BollardContainerRow: View {
    @Environment(\.bollardInfoDetailFont) private var detailFont
    @Environment(\.bollardCompactInfo) private var compact
    let service: BollardContainers.Service
    let hostAddress: String?

    var body: some View {
        let endpoints = service.endpoints(host: hostAddress)
        VStack(alignment: .leading, spacing: compact ? 0 : 2) {
            if let first = endpoints.first {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) {
                        VStack(alignment: .leading, spacing: 0) {
                            name.fixedSize()
                            if compact { metrics }
                        }
                        Spacer(minLength: 0)
                        controls(first)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        name
                        if compact { metrics }
                        controls(first)
                    }
                }
                ForEach(endpoints.dropFirst(), id: \.self) { controls($0) }
            } else {
                name
            }
            if !compact || endpoints.isEmpty { metrics }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var metrics: some View {
        Text(verbatim: [service.status ?? service.state, service.metrics?.memory]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")).font(detailFont)
    }

    private var name: some View {
        Text(verbatim: service.service ?? service.name ?? String(localized: "Container")).bold()
    }

    private func controls(_ endpoint: BollardContainers.Endpoint) -> some View {
        HStack(spacing: 0) {
            if let address = endpoint.address {
                Button { UIPasteboard.general.string = address } label: {
                    HStack(spacing: 4) {
                        Text(verbatim: endpoint.label).monospacedDigit()
                        Image(systemName: "doc.on.doc")
                    }
                    .font(detailFont).padding(.horizontal, 7).padding(.vertical, 3)
                    .background(.quaternary, in: .capsule)
                    .frame(minWidth: 44, minHeight: 44)
                }.accessibilityLabel("Copy address").accessibilityValue(Text(verbatim: address))
            } else {
                Text(verbatim: endpoint.label).font(detailFont.monospacedDigit())
            }
            if let url = endpoint.browserURL {
                Link(destination: url) {
                    Image(systemName: "arrow.up.right.square").frame(width: 44, height: 44)
                }.accessibilityLabel("Open in Browser").accessibilityValue(Text(verbatim: url.absoluteString))
            }
        }
        .buttonStyle(.borderless)
    }
}

/// The visible composer supplies its already-subscribed dialog, including prompts
/// discovered from the terminal before the agent inventory reports them.
struct StreamPendingDialog: Equatable {
    let agent: ConsoleAgent.ID
    let store: BlockedCardStore
    let openTerminal: @MainActor @Sendable () -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.agent == rhs.agent && lhs.store === rhs.store
    }
}

struct StreamPendingDialogKey: PreferenceKey {
    static let defaultValue: StreamPendingDialog? = nil
    static func reduce(value: inout StreamPendingDialog?, nextValue: () -> StreamPendingDialog?) {
        if let next = nextValue() { value = next }
    }
}

/// Status changes update this shelf through the same inventory as the Conversation button.
struct BollardRequestsView: View {
    var reading = ChatReadingFonts()
    let requests: [BollardConversation.Member]
    let lead: ConsoleAgent.ID
    let console: ConsoleStore
    let dialog: StreamPendingDialog?
    let close: () -> Void
    private struct Target: Hashable {
        let request: BollardConversation.Member
        let core: String?
        let created: Int?
        let connection: UInt64?
    }
    @State private var answering: Target?

    private func target(_ request: BollardConversation.Member) -> Target {
        let projection = console.coreProjection(on: lead.hostID)
        return Target(request: request, core: projection?.inventoryCore,
                      created: projection?.terminalRecord(at: request.id)?.createdMilliseconds,
                      connection: console.hostConnectionGenerations[lead.hostID])
    }

    var body: some View {
        let currentDialog = dialog.flatMap { $0.store.replacesComposer ? $0 : nil }
        let reportedRequests = requests.filter { $0.id != currentDialog?.agent.paneID }
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Questions").font(reading.caption.bold())
                Spacer()
                Button(action: close) { Image(systemName: "xmark") }
                    .accessibilityLabel("Close questions")
                    .frame(minWidth: 44, minHeight: 32)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if let dialog = currentDialog {
                        BlockedCardView(store: dialog.store, maxHeight: 320, openTerminal: {
                            close()
                            dialog.openTerminal()
                        })
                        .id(ObjectIdentifier(dialog.store))
                    } else if requests.isEmpty {
                        Text(console.isHostReadyForInput(lead.hostID) && !console.hostsAwaitingSnapshot.contains(lead.hostID)
                             ? "No pending question reported." : "Waiting for connection")
                    }
                    ForEach(reportedRequests) { request in
                        BollardRequestDetail(request: request, lead: lead, console: console,
                            answering: request.id == lead.paneID || (reportedRequests.count == 1 && currentDialog == nil)
                                || answering == target(request),
                            answer: { answering = target(request) })
                            .id(request)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.font(reading.callout).padding(6)
        .environment(\.presentsDialogInQuestions, true)
        .onChange(of: requests) {
            if let answering, !requests.contains(answering.request) { self.answering = nil }
        }
    }
}

private struct BollardRequestDetail: View {
    var reading = ChatReadingFonts()
    let request: BollardConversation.Member
    let lead: ConsoleAgent.ID
    let console: ConsoleStore
    let answering: Bool
    let answer: () -> Void
    @State private var showScreen = false
    @State private var screen: String?

    private var kind: String {
        switch request.kind {
        case "permission": String(localized: "Permission needed")
        case "auth": String(localized: "Sign-in needed")
        case "question": String(localized: "Question")
        default: String(localized: "Input needed")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(request.id == lead.paneID ? "Agent · \(request.name)" : "Helper · \(request.name)")
                .font(reading.caption.bold())
            Text(verbatim: kind).font(reading.caption)
            if answering {
                let id = ConsoleAgent.ID(hostID: lead.hostID, paneID: request.id)
                if console.isHostReadyForInput(lead.hostID), !console.hostsAwaitingSnapshot.contains(lead.hostID),
                   let agent = console.detailAgent(for: id), agent.agent.status == .blocked,
                   !console.isSavedChat(id), let program = console.chatProgram(for: agent),
                   let chat = console.chatStore(for: agent, program: program) {
                    BollardInlineAnswer(chat: chat).id(ObjectIdentifier(chat))
                } else {
                    Text("Inline answers are unavailable for this agent.").foregroundStyle(.secondary)
                }
            } else {
                Button("Answer here", action: answer).buttonStyle(.bordered)
                    .accessibilityHint("Show this agent’s available answers")
            }
            if !request.title.isEmpty && request.title != request.message { Text(verbatim: request.title) }
            if !request.message.isEmpty { Text(verbatim: request.message) }
            if (request.message.isEmpty && !answering) || showScreen {
                if let screen { Text(verbatim: screen).font(reading.caption.monospaced()) }
                else { ProgressView() }
            } else {
                Button("Show terminal context") { showScreen = true }.foregroundStyle(.tint)
            }
        }
        .textSelection(.enabled)
        .task(id: showScreen || (request.message.isEmpty && !answering)) {
            guard showScreen || (request.message.isEmpty && !answering) else { return }
            do {
                let result = try await console.readAgentScreen(request.id, on: lead.hostID,
                                                              keepingTo: console.corePin(on: lead.hostID))
                try Task.checkCancellation()
                let text = result.rows.map(\.trimmedText).filter { !$0.isEmpty }.joined(separator: "\n")
                screen = text.isEmpty ? String(localized: "The agent hasn’t provided more detail yet.") : text
            } catch {
                if !Task.isCancelled { screen = error.localizedDescription }
            }
        }
    }
}

/// Share the native dialog's current choices, typed drafts and delivery checks with Chat.
/// The viewer token keeps the main conversation subscribed when the shelf closes.
private struct BollardInlineAnswer: View {
    let chat: AgentChatStore
    @State private var viewer = UUID()

    var body: some View {
        BlockedCardView(store: chat.blocked, maxHeight: 320, openTerminal: nil)
            .onAppear { chat.show(viewer) }
            .onDisappear { chat.hide(viewer) }
    }
}
