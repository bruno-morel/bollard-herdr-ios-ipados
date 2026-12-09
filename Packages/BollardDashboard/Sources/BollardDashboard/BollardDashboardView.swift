import SwiftUI

public struct BollardDashboardView: View {
    @State private var dashboard = Dashboard()
    @State private var folded = false
    @State private var samplePort: String?
    @FocusState private var composer: Stream.ID?

    private let foldedActions: BollardFoldedStreamActions?
    public init(foldedActions: BollardFoldedStreamActions? = nil) {
        self.foldedActions = foldedActions
    }

    public var body: some View {
        NavigationStack {
            streams
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar { ToolbarItem(placement: .primaryAction) { hostGear } }
        }
        .alert("Sample port address", isPresented: Binding(get: { samplePort != nil }, set: { if !$0 { samplePort = nil } })) {
            Button("OK") { samplePort = nil }
        } message: {
            Text(verbatim: samplePort ?? "")
        }
    }

    private var streams: some View {
        BollardStreamAccordion(streams: [Stream.ID.marketing, .work], expanded: folded ? nil : dashboard.selected,
                               foldedActions: foldedActions) { id in
            let row = id == .work ? dashboard.work : dashboard.marketing
            let expanded = !folded && dashboard.selected == id
            BollardStreamHeader(name: row.branch, detail: row.question ?? row.title, expanded: expanded) {
                composer = nil
                if expanded {
                    folded = true
                } else {
                    folded = false
                    focus(id)
                    if row.question != nil { dashboard.marketing.tool = .questions }
                }
            } status: {
                if !dashboard.connected {
                    Label("Offline", systemImage: "wifi.slash")
                } else if row.question != nil {
                    Label("Needs you", systemImage: "exclamationmark.bubble").foregroundStyle(.orange)
                } else {
                    Label("Ready", systemImage: "checkmark.bubble").foregroundStyle(.green)
                }
            }.accessibilityIdentifier("bollard.\(id)")
        } detail: { id in
            GeometryReader { space in
                streamPane(id == .work ? $dashboard.work : $dashboard.marketing,
                           wide: space.size.width >= 620, short: space.size.height < 520)
            }
        }
    }

    private func focus(_ id: Stream.ID) {
        dashboard.selected = id
        composer = nil
    }

    private func streamPane(_ stream: Binding<Stream>, wide: Bool, short: Bool) -> some View {
        let row = stream.wrappedValue
        return VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                tools(stream, labels: wide, wide: wide)
                tools(stream, labels: false, wide: wide)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .buttonStyle(.plain)
            .padding(.horizontal, 8)
            .modifier(StreamRailPadding())
            .background(Color.secondary.opacity(0.09))

            Divider()
            if row.tool != .conversation {
                toolShelf(stream, short: short).modifier(StreamRailPadding())
            }
            BollardInspectorLayout(isPresented: row.infoVisible(wide: wide), streamKey: "preview.\(row.id)") {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 9) {
                        ForEach(row.messages) { message in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(message.isReply ? "›" : "•")
                                    .foregroundStyle(message.isReply ? Color.accentColor : .secondary)
                                Text(verbatim: message.text)
                            }
                            .font(.system(.callout, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(message.id)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(10)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .scrollPosition(id: stream.scrollAnchor)
                .scrollDismissesKeyboard(.interactively)
            } inspector: {
                inspector(stream)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if row.tool != .questions, let question = row.question {
                    Button {
                        focus(row.id)
                        stream.wrappedValue.tool = .questions
                    } label: {
                        Label(question, systemImage: "questionmark.bubble")
                            .font(.caption.weight(.medium))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                    }
                    .buttonStyle(.plain)
                }
                composerRow(stream).modifier(StreamRailPadding(enabled: composer == row.id))
            }
        }
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay {
            RoundedRectangle(cornerRadius: 5).strokeBorder(Color.secondary.opacity(0.24))
                .allowsHitTesting(false)
        }
    }

    private func composerRow(_ stream: Binding<Stream>) -> some View {
        let row = stream.wrappedValue
        return HStack(spacing: 6) {
            Image(systemName: "chevron.right").font(.caption.bold())
            TextField(row.question == nil ? "Message" : "Answer here", text: stream.draft)
                .accessibilityIdentifier("bollard.composer")
                .textFieldStyle(.plain)
                .focused($composer, equals: row.id)
                .onSubmit { stream.wrappedValue.submit(connected: dashboard.connected) }
            Button { stream.wrappedValue.submit(connected: dashboard.connected) } label: {
                Image(systemName: "arrow.up.circle.fill").font(.title3)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("bollard.send")
            .accessibilityLabel("Send demo reply")
            .disabled(!dashboard.connected || !row.canSubmit)
        }
        .padding(.leading, 10)
        .background(Color.secondary.opacity(0.08))
    }

    private var hostGear: some View {
        Menu("Hosts and settings", systemImage: "gearshape") {
            Button(dashboard.connected ? "Simulate disconnect" : "Reconnect demo") {
                dashboard.connected.toggle()
            }
        }
        .accessibilityIdentifier("bollard.connection")
    }

    private func tools(_ stream: Binding<Stream>, labels: Bool, wide: Bool) -> some View {
        BollardToolsBar(tool: stream.wrappedValue.tool, showsInfo: stream.wrappedValue.infoVisible(wide: wide),
                        labels: labels, identity: String(describing: stream.wrappedValue.id),
                        tone: dashboard.connected ? (stream.wrappedValue.question == nil ? .ready : .attention) : .neutral) { tool in
            stream.wrappedValue.tool = tool
            if tool == .questions { focus(stream.wrappedValue.id) }
        } toggleInfo: {
            stream.wrappedValue.showsInfo = !stream.wrappedValue.infoVisible(wide: wide)
        }
    }

    private func toolShelf(_ stream: Binding<Stream>, short: Bool) -> some View {
        let row = stream.wrappedValue
        return HStack(alignment: .top, spacing: 6) {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    Label(row.tool.rawValue, systemImage: row.tool.icon).font(.caption.bold())
                    Text(verbatim: row.toolSummary)
                        .font([.docker, .files, .git, .tests].contains(row.tool)
                              ? .system(.caption, design: .monospaced) : .callout)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Button { stream.wrappedValue.tool = .conversation } label: {
                Image(systemName: "xmark").frame(width: 44, height: 44)
            }.buttonStyle(.plain).accessibilityLabel("Close tool")
            .accessibilityIdentifier("bollard.\(row.id).closeTool")
        }
        .padding(.leading, 10).padding(.top, 4)
        .frame(height: row.tool == .questions ? (short ? 100 : 136) : (short ? 60 : 82))
        .background(Color.purple.opacity(0.07))
    }

    private func inspector(_ stream: Binding<Stream>) -> some View {
        let row = stream.wrappedValue
        return BollardInfoPane(section: stream.info, close: { stream.wrappedValue.showsInfo = false }) {
            switch row.info {
            case .agent:
                Label(row.id == .work ? "Work · Idle" : "Studio · \(row.question == nil ? "Idle" : "Needs you")",
                      systemImage: row.question == nil ? "moon" : "questionmark.bubble")
            case .docker:
                if row.id == .work, let containers = Self.sampleContainers {
                    BollardContainerCards(containers, host: "example.invalid") { samplePort = $0 }
                } else {
                    Text("No containers")
                }
            case .git:
                Text(verbatim: "\(row.branch) · \(row.id == .work ? "Clean" : "1 changed file")")
            }
        }
    }

    static let sampleContainers = try? JSONDecoder().decode(BollardContainers.self, from: Data(#"""
    {"state":"active","services":[
        {"Service":"web","State":"running","Health":"healthy","UptimeSeconds":7200,"Metrics":{"MemUsage":"24MiB / 8GiB"},
         "Publishers":[{"TargetPort":80,"PublishedPort":3000}]},
        {"Service":"postgres","State":"running","Health":"healthy","UptimeSeconds":7200,"Metrics":{"MemUsage":"32MiB / 8GiB"},
         "Publishers":[{"TargetPort":5432,"PublishedPort":5432}]},
        {"Service":"redis","State":"running","Health":"healthy","UptimeSeconds":3600,"Metrics":{"MemUsage":"9MiB / 8GiB"},
         "Publishers":[{"TargetPort":6379,"PublishedPort":6379}]},
        {"Service":"worker","State":"running","UptimeSeconds":1800,"Restarts":1},
        {"Service":"migrate","State":"exited","Status":"Exited (0)"}
    ]}
    """#.utf8))
}

#Preview { BollardDashboardView() }
