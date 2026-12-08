import SwiftUI

public struct BollardToolsBar<ConversationCommands: View>: View {
    let tool: StreamTool
    let tone: BollardConversation.Tone
    let showsInfo: Bool
    let labels: Bool
    let identity: String
    let select: (StreamTool) -> Void
    let toggleInfo: () -> Void
    @ViewBuilder let conversationCommands: () -> ConversationCommands

    public init(tool: StreamTool, showsInfo: Bool, labels: Bool, identity: String, tone: BollardConversation.Tone = .neutral,
                select: @escaping (StreamTool) -> Void, toggleInfo: @escaping () -> Void,
                @ViewBuilder conversationCommands: @escaping () -> ConversationCommands = { EmptyView() }) {
        self.tone = tone
        self.tool = tool
        self.showsInfo = showsInfo
        self.labels = labels
        self.identity = identity
        self.select = select
        self.toggleInfo = toggleInfo
        self.conversationCommands = conversationCommands
    }

    public var body: some View {
        HStack(spacing: 3) {
            Menu {
                ForEach([StreamTool.conversation, .questions], id: \.self) { option in
                    Button { select(option) } label: {
                        Label(LocalizedStringKey(option.rawValue), systemImage: option == tool ? "checkmark" : option.icon)
                    }
                    .accessibilityIdentifier("bollard.\(identity).show.\(option.rawValue)")
                }
                conversationCommands()
            } label: {
                BollardConversationButtonLabel(tone: tone, labels: labels, active: [.conversation, .questions].contains(tool),
                                               showsQuestions: tool == .questions)
            }
            .accessibilityIdentifier("bollard.\(identity).conversation")
            Button { select(.docker) } label: {
                chip(.docker, labels: labels, active: tool == .docker)
            }
            .accessibilityLabel("Docker")
            .accessibilityIdentifier("bollard.\(identity).docker")
            toolMenu([.docs, .files, .git], labels)
            toolMenu([.tests, .review], labels)
            Button(action: toggleInfo) {
                Image(systemName: "sidebar.right")
                    .frame(minWidth: 44, minHeight: 44)
                    .foregroundStyle(showsInfo ? Color.accentColor : .secondary)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("bollard.\(identity).info")
            .accessibilityLabel(showsInfo ? "Hide stream info" : "Show stream info")
        }
        .font(.caption.weight(.medium))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func toolMenu(_ options: [StreamTool], _ labels: Bool) -> some View {
        let current = tool
        let visible = options.contains(current) ? current : options[0]
        return Menu {
            ForEach(options, id: \.self) { option in
                Button { select(option) } label: {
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

}

public struct BollardConversationButtonLabel: View {
    let tone: BollardConversation.Tone
    let labels: Bool
    let active: Bool

    let showsQuestions: Bool

    public init(tone: BollardConversation.Tone, labels: Bool, active: Bool, showsQuestions: Bool = false) {
        self.tone = tone
        self.labels = labels
        self.active = active
        self.showsQuestions = showsQuestions
    }

    public var body: some View {
        let color: Color = switch tone {
        case .ready: .green
        case .attention: .orange
        case .failure: .red
        case .neutral: .secondary
        }
        let icon = switch tone {
        case .ready: "checkmark.bubble"
        case .attention: "exclamationmark.bubble.fill"
        case .failure: "exclamationmark.triangle"
        case .neutral: "bubble.left"
        }
        HStack(spacing: 4) {
            Image(systemName: icon)
            if labels { Text(showsQuestions ? "Questions" : "Conversation") }
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.primary)
        .padding(.horizontal, 7).frame(minWidth: 36, minHeight: 28)
        .background(color.opacity(tone == .neutral && !active ? 0.08 : 0.23), in: RoundedRectangle(cornerRadius: 5))
        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Conversation, Questions")
        .accessibilityValue(value)
    }

    private var value: Text {
        switch tone {
        case .ready: Text("Ready")
        case .attention: Text("Needs you")
        case .failure: Text("Error")
        case .neutral: Text("")
        }
    }
}

/// The accordion gives each expanded stream its own bounded rectangle, including its toolbar.
public struct BollardInspectorLayout<Content: View, Inspector: View>: View {
    let isPresented: Bool
    @ViewBuilder let content: () -> Content
    @ViewBuilder let inspector: () -> Inspector
    @Environment(\.bollardCompactInfo) private var compact
    @Environment(\.bollardRailInsets) private var railInsets

    public init(isPresented: Bool, @ViewBuilder content: @escaping () -> Content,
                @ViewBuilder inspector: @escaping () -> Inspector) {
        self.isPresented = isPresented
        self.content = content
        self.inspector = inspector
    }

    public var body: some View {
        GeometryReader { bounds in
            let available = bounds.size.width
            let beside = !compact && available >= 560
            let width = beside ? min(250, available / 3) : min(available, 280, max(176, available * 0.82))
            content()
                .frame(width: isPresented && beside ? available - width : available, height: bounds.size.height)
                .clipped()
                .contentShape(.interaction, Rectangle())
                .frame(width: available, alignment: .leading)
                .overlay(alignment: .topTrailing) {
                    if isPresented {
                        inspector()
                            .frame(width: width, height: compact ? nil : bounds.size.height, alignment: .topLeading)
                            .background(.background, ignoresSafeAreaEdges: [])
                            .overlay(alignment: .leading) { HStack(spacing: 0) { Divider() } }
                            .clipped()
                            .contentShape(.interaction, Rectangle())
                            .frame(maxHeight: compact ? min(bounds.size.height, max(88, bounds.size.height * 0.6)) : nil,
                                   alignment: .top)
                            .clipped()
                    }
                }
        }
        .environment(\.bollardRailInsets, isPresented ? EdgeInsets() : railInsets)
        .padding(isPresented ? railInsets : EdgeInsets())
    }
}

/// Base point size at the default Dynamic Type setting.
public enum BollardInfoTextSize {
    public static let key = "bollard.info.textSize"
    public static let range = 8...24
    public static let defaultPoints = 12

    public static func clamped(_ points: Int) -> Int {
        min(max(points, range.lowerBound), range.upperBound)
    }
}

public extension EnvironmentValues {
    @Entry var bollardInfoDetailFont: Font = .caption
    @Entry var bollardCompactInfo = false
}

/// Apply to readings and their Settings preview. Toolbar buttons keep their system sizing.
public struct BollardInfoTypography: ViewModifier {
    @AppStorage(BollardInfoTextSize.key) private var basePoints = BollardInfoTextSize.defaultPoints
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    public init() {}

    public func body(content: Content) -> some View {
        let points = CGFloat(BollardInfoTextSize.clamped(basePoints))
        content
            .font(.system(size: points * textScale))
            .environment(\.bollardInfoDetailFont, .system(size: max(8, points - 1) * textScale))
    }
}

/// Common navigation for the sample and live stream inspectors.
public struct BollardInfoPane<Content: View>: View {
    @Binding var section: StreamInfo
    @Environment(\.bollardCompactInfo) private var compact
    @State private var contentHeight: CGFloat?
    let close: () -> Void
    @ViewBuilder let content: () -> Content

    public init(section: Binding<StreamInfo>, close: @escaping () -> Void,
                @ViewBuilder content: @escaping () -> Content) {
        _section = section
        self.close = close
        self.content = content
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    sectionButtons
                    ScrollView(.horizontal) { sectionButtons }
                        .scrollIndicators(.hidden)
                }
                Spacer(minLength: 0)
                Button(action: close) { Image(systemName: "xmark").frame(width: 44, height: 44) }
                    .accessibilityLabel("Close stream info")
            }
            .frame(height: 44)
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.plain)
            Divider()
            ScrollView {
                content()
                    .modifier(BollardInfoTypography())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, compact ? 2 : 6)
                    .padding(.leading, 10).padding(.trailing, 4)
                    .onGeometryChange(for: CGFloat?.self) { [compact] bounds in
                        compact ? ceil(bounds.size.height) : nil
                    } action: { contentHeight = $0 }
            }
            .frame(maxHeight: compact ? contentHeight : nil)
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: compact ? nil : .infinity, alignment: .topLeading)
        .background(.regularMaterial, ignoresSafeAreaEdges: [])
        .accessibilityElement(children: .contain)
    }

    private var sectionButtons: some View {
        HStack(spacing: 0) {
            ForEach(StreamInfo.allCases, id: \.self) { item in
                Button { section = item } label: {
                    Label(LocalizedStringKey(item.rawValue), systemImage: item.icon)
                        .labelStyle(.iconOnly)
                        .frame(width: 34, height: 30)
                        .background(section == item ? Color.accentColor.opacity(0.2) : .clear,
                                    in: RoundedRectangle(cornerRadius: 5))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityAddTraits(section == item ? .isSelected : [])
                .accessibilityIdentifier("bollard.info.\(item.rawValue)")
            }
        }
        .fixedSize()
    }
}
