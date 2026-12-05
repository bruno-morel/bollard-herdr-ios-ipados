import SwiftUI

public struct BollardDashboardView: View {
    @State private var dashboard = Dashboard()
    @FocusState private var composer: Stream.ID?

    public init() {}

    public var body: some View {
        GeometryReader { space in
            let wide = space.size.width >= 740
            let short = space.size.height < 520
            VStack(spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: "rectangle.split.1x2")
                    Text("Bollard").font(.headline)
                    Spacer()
                    if dashboard.marketing.question != nil {
                        Button {
                            focus(.marketing)
                            dashboard.marketing.tool = .questions
                        } label: {
                            Label("1 agent needs you", systemImage: "exclamationmark.bubble")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.plain).foregroundStyle(.orange)
                    }
                    Menu {
                        Button(dashboard.connected ? "Simulate disconnect" : "Reconnect demo") {
                            dashboard.connected.toggle()
                        }
                    } label: {
                        Label(dashboard.connected ? "Demo online" : "Demo offline",
                              systemImage: dashboard.connected ? "wifi" : "wifi.slash")
                            .font(.caption)
                    }
                    .accessibilityIdentifier("bollard.connection")
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 42)
                streamPane($dashboard.marketing, wide: wide, short: short)
                streamPane($dashboard.work, wide: wide, short: short)
            }
            .padding(4)
            .background(Color.secondary.opacity(0.07))
            .background(.background)
        }
    }

    private func focus(_ id: Stream.ID) {
        dashboard.selected = id
        composer = id
    }

    private func streamPane(_ stream: Binding<Stream>, wide: Bool, short: Bool) -> some View {
        let row = stream.wrappedValue
        let selected = dashboard.selected == row.id
        let folded = short && !selected
        return VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    streamIdentity(row)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    if !folded { tools(stream, labels: wide, wide: wide) }
                }
                VStack(alignment: .leading, spacing: 0) {
                    streamIdentity(row)
                    if !folded {
                        HStack { Spacer(minLength: 0); tools(stream, labels: false, wide: wide) }
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 8)
            .background(Color.secondary.opacity(0.09))

            if !folded {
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
                        if selected {
                            HStack(spacing: 6) {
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
                    }
                    if wide && row.infoVisible(wide: wide) {
                        Divider()
                        inspector(stream, wide: true)
                            .frame(minWidth: 148, idealWidth: 185, maxWidth: 205, maxHeight: .infinity, alignment: .topLeading)
                            .background(Color.mint.opacity(0.08))
                    }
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

    private func streamIdentity(_ row: Stream) -> some View {
        Button { focus(row.id) } label: {
            HStack(spacing: 7) {
                Image(systemName: row.id == .marketing ? "megaphone" : "chevron.left.forwardslash.chevron.right")
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: row.branch).font(.subheadline.weight(.semibold))
                    Text(verbatim: "\(row.title) · \(row.question == nil ? "Idle" : "Needs you")")
                        .font(.caption2).foregroundStyle(row.question == nil ? Color.secondary : .orange)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(row.id == .work ? "bollard.work" : "bollard.marketing")
    }

    private func tools(_ stream: Binding<Stream>, labels: Bool, wide: Bool) -> some View {
        let row = stream.wrappedValue
        return HStack(spacing: 3) {
            toolMenu([.conversation, .questions], stream, labels)
            Button { choose(.docker, stream) } label: {
                chip(.docker, labels: labels, active: row.tool == .docker)
            }
            .accessibilityLabel("Docker")
            .accessibilityIdentifier("bollard.\(row.id).docker")
            toolMenu([.docs, .files, .git], stream, labels)
            toolMenu([.tests, .review], stream, labels)
            Button { stream.wrappedValue.showsInfo = !row.infoVisible(wide: wide) } label: {
                Image(systemName: "sidebar.right")
                    .frame(minWidth: 44, minHeight: 44)
                    .foregroundStyle(row.infoVisible(wide: wide) ? Color.accentColor : .secondary)
            }
            .accessibilityLabel(row.infoVisible(wide: wide) ? "Hide stream info" : "Show stream info")
        }
        .font(.caption.weight(.medium))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func choose(_ tool: StreamTool, _ stream: Binding<Stream>) {
        stream.wrappedValue.tool = tool
        if tool == .questions { focus(stream.wrappedValue.id) }
    }

    private func toolMenu(_ options: [StreamTool], _ stream: Binding<Stream>, _ labels: Bool) -> some View {
        let current = stream.wrappedValue.tool
        let visible = options.contains(current) ? current : options[0]
        return Menu {
            ForEach(options, id: \.self) { option in
                Button { choose(option, stream) } label: {
                    Label(option.rawValue, systemImage: option == current ? "checkmark" : option.icon)
                }
            }
        } label: {
            chip(visible, labels: labels, active: options.contains(current), menu: true)
        }
        .accessibilityLabel(options.map(\.rawValue).joined(separator: ", "))
    }

    private func chip(_ tool: StreamTool, labels: Bool, active: Bool, menu: Bool = false) -> some View {
        HStack(spacing: 4) {
            Image(systemName: tool.icon)
            if labels { Text(verbatim: tool.rawValue) }
            if menu { Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)) }
        }
        .padding(.horizontal, 7)
        .frame(minWidth: 36, minHeight: 28)
        .background(active ? Color.orange.opacity(0.16) : Color.secondary.opacity(0.08),
                    in: RoundedRectangle(cornerRadius: 5))
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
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
        .frame(height: short ? 60 : 82)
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
