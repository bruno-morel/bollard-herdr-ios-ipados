import SwiftUI

public struct BollardDashboardView: View {
    @State private var dashboard = Dashboard()
    @FocusState private var composer: Stream.ID?

    public init() {}

    public var body: some View {
        let other = dashboard.selected == .work ? dashboard.marketing : dashboard.work
        BollardStreamDeck(hasOthers: true) { sidebar in
            Button {
                focus(other.id)
                if other.question != nil { dashboard.marketing.tool = .questions }
            } label: {
                BollardFoldedStream(name: other.branch, detail: other.question ?? other.title, sidebar: sidebar) {
                    if !dashboard.connected {
                        Label("Offline", systemImage: "wifi.slash")
                    } else if other.question != nil {
                        Label("Needs you", systemImage: "exclamationmark.bubble").foregroundStyle(.orange)
                    } else {
                        Label("Ready", systemImage: "checkmark.bubble").foregroundStyle(.green)
                    }
                }
            }.buttonStyle(.plain).accessibilityIdentifier("bollard.\(other.id)")
        } active: {
            GeometryReader { space in
                streamPane(dashboard.selected == .work ? $dashboard.work : $dashboard.marketing,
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
                HStack(spacing: 4) {
                    streamIdentity(row)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    tools(stream, labels: wide, wide: wide)
                }
                VStack(alignment: .leading, spacing: 0) {
                    streamIdentity(row)
                    HStack { Spacer(minLength: 0); tools(stream, labels: false, wide: wide) }
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 8)
            .background(Color.secondary.opacity(0.09))

            Divider()
            if row.tool != .conversation {
                toolShelf(stream, short: short)
            }
            if !wide && row.infoVisible(wide: wide) {
                inspector(stream, wide: false)
            }
            HStack(spacing: 0) {
                VStack(spacing: 0) {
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
                    if row.tool != .questions || row.question == nil {
                        composerRow(stream)
                    }
                }
                if wide && row.infoVisible(wide: wide) {
                    Divider()
                    inspector(stream, wide: true)
                        .frame(minWidth: 148, idealWidth: 185, maxWidth: 205, maxHeight: .infinity, alignment: .topLeading)
                        .background(Color.mint.opacity(0.08))
                }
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

    private func streamIdentity(_ row: Stream) -> some View {
        Menu {
            Button(dashboard.connected ? "Simulate disconnect" : "Reconnect demo") {
                dashboard.connected.toggle()
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "ellipsis.circle")
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: row.branch).font(.subheadline.weight(.semibold))
                    Text(verbatim: "\(row.title) · Demo").font(.caption2).foregroundStyle(.secondary)
                }
            }.frame(minHeight: 44)
        }.accessibilityIdentifier("bollard.connection")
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
                    if row.tool == .questions, row.question != nil { composerRow(stream) }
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

    private func inspector(_ stream: Binding<Stream>, wide: Bool) -> some View {
        let row = stream.wrappedValue
        let layout = wide ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3)) :
            AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Menu {
                ForEach(StreamInfo.allCases, id: \.self) { item in
                    Button { stream.wrappedValue.info = item } label: {
                        Label(item.rawValue, systemImage: row.info == item ? "checkmark" : item.icon)
                    }
                }
            } label: {
                Label(row.info.rawValue, systemImage: row.info.icon)
                    .font(.caption.bold())
                    .frame(minHeight: 40)
            }
            .accessibilityLabel("Stream info: \(row.info.rawValue)")
            Group {
                switch row.info {
                case .agent:
                    Label(row.id == .work ? "Work · Idle" : "Studio · \(row.question == nil ? "Idle" : "Needs you")",
                          systemImage: row.question == nil ? "moon" : "questionmark.bubble")
                case .docker:
                    Label(row.id == .work ? "web · Running · :3000" : "No containers running",
                          systemImage: row.id == .work ? "circle.fill" : "shippingbox")
                case .git:
                    Text(verbatim: "\(row.branch) · \(row.id == .work ? "Clean" : "1 changed file")")
                }
            }.font(.caption)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(wide ? Color.clear : Color.mint.opacity(0.08))
    }
}

#Preview { BollardDashboardView() }
