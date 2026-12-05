import SwiftUI

public struct BollardDashboardView: View {
    @State private var dashboard = Dashboard()
    @FocusState private var composer: Stream.ID?

    public init() {}

    public var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Bollard").font(.title2.bold())
                Spacer()
                Menu {
                    Button(dashboard.connected ? "Simulate disconnect" : "Reconnect demo") {
                        dashboard.connected.toggle()
                    }
                } label: {
                    Label(dashboard.connected ? "Demo online" : "Demo offline",
                          systemImage: dashboard.connected ? "wifi" : "wifi.slash")
                }
                .accessibilityIdentifier("bollard.connection")
            }
            streamPane($dashboard.marketing)
            streamPane($dashboard.work)
        }
        .padding(10)
    }

    private func streamPane(_ stream: Binding<Stream>) -> some View {
        let row = stream.wrappedValue
        let selected = dashboard.selected == row.id
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                dashboard.selected = row.id
                composer = row.id
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: row.title).font(.headline)
                        Text(verbatim: row.branch).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if row.question != nil {
                        Label("Needs you", systemImage: "exclamationmark.bubble")
                            .font(.subheadline.bold()).foregroundStyle(.orange)
                    } else {
                        Label("Idle", systemImage: "moon").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier(row.id == .work ? "bollard.work" : "bollard.marketing")
            .buttonStyle(.plain)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(row.messages) { message in
                        Text(verbatim: message.text)
                            .frame(maxWidth: .infinity, alignment: message.isReply ? .trailing : .leading)
                            .id(message.id)
                    }
                }
                .scrollTargetLayout()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .scrollPosition(id: stream.scrollAnchor)
            .scrollDismissesKeyboard(.interactively)
            if let question = row.question {
                Text(verbatim: question).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }
            if selected {
                HStack {
                    TextField(row.question == nil ? "Message" : "Answer here", text: stream.draft)
                        .accessibilityIdentifier("bollard.composer")
                        .textFieldStyle(.roundedBorder)
                        .focused($composer, equals: row.id)
                        .onSubmit { stream.wrappedValue.submit(connected: dashboard.connected) }
                    Button {
                        stream.wrappedValue.submit(connected: dashboard.connected)
                    } label: {
                        Image(systemName: "arrow.up.circle.fill").font(.title2)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityIdentifier("bollard.send")
                    .accessibilityLabel("Send demo reply")
                    .disabled(!dashboard.connected || !row.canSubmit)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.background, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(selected ? Color.accentColor : Color.secondary.opacity(0.35))
                .allowsHitTesting(false)
        }
    }
}

#Preview { BollardDashboardView() }
