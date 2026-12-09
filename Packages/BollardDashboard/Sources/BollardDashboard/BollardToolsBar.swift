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

/// The pane shares the output area's bounds. The caller owns the stream toolbar and composer.
public struct BollardInspectorLayout<Content: View, Inspector: View>: View {
    let isPresented: Bool
    @ViewBuilder let content: () -> Content
    @ViewBuilder let inspector: () -> Inspector
    @Environment(\.bollardCompactInfo) private var compact
    @Environment(\.bollardRailInsets) private var railInsets
    @Environment(\.layoutDirection) private var direction
    @Environment(\.bollardSafeBottom) private var safeBottom
    @SceneStorage private var sideWidth: Double
    @SceneStorage private var overlayWidth: Double
    @SceneStorage private var overlayHeight: Double
    @GestureState private var widthDrag: CGFloat?
    @GestureState private var heightDrag: CGFloat?
    @State private var naturalHeight: CGFloat?

    public init(isPresented: Bool, streamKey: String = "default", @ViewBuilder content: @escaping () -> Content,
                @ViewBuilder inspector: @escaping () -> Inspector) {
        self.isPresented = isPresented
        self.content = content
        self.inspector = inspector
        let key = "bollard.info.size." + streamKey
        _sideWidth = SceneStorage(wrappedValue: 0, key + ".sideWidth")
        _overlayWidth = SceneStorage(wrappedValue: 0, key + ".overlayWidth")
        _overlayHeight = SceneStorage(wrappedValue: 0, key + ".overlayHeight")
    }

    public var body: some View {
        GeometryReader { bounds in
            let available = bounds.size.width
            let beside = !compact && available >= 560
            let widthSetting = beside ? $sideWidth : $overlayWidth
            let horizontal = InspectorDimension(extent: available, minimum: 144,
                maximum: max(144, available - (beside ? 220 : 24)),
                automatic: beside ? min(250, available / 3) : min(280, max(176, available * 0.82)),
                fraction: widthSetting.wrappedValue)
            let width = horizontal.length(drag: widthDrag)
            let reachable = (safeBottom ?? .infinity) - bounds.frame(in: .global).minY
            let fullHeight = beside ? bounds.size.height : min(bounds.size.height, max(0, reachable))
            let heightLimit = compact ? min(fullHeight, max(88, fullHeight * 0.6)) : fullHeight
            let autoHeight = compact ? min(naturalHeight ?? heightLimit, heightLimit) : fullHeight
            let vertical = InspectorDimension(extent: fullHeight, minimum: 88, maximum: fullHeight,
                automatic: autoHeight, fraction: beside ? 0 : overlayHeight)
            let height = vertical.length(drag: heightDrag)
            let fitsContent = compact && overlayHeight == 0 && heightDrag == nil
            ZStack(alignment: .topTrailing) {
                content()
                    .frame(width: isPresented && beside ? available - width : available, height: bounds.size.height)
                    .clipped()
                    .contentShape(.interaction, InspectorChatHitArea(covered: isPresented && !beside
                        ? CGSize(width: width, height: height) : .zero, direction: direction), eoFill: true)
                    .frame(width: available, alignment: .leading)
                if isPresented {
                    inspector()
                        .frame(width: width, height: fitsContent ? nil : height, alignment: .topLeading)
                        .onGeometryChange(for: CGFloat?.self) { proxy in
                            fitsContent ? proxy.size.height : nil
                        } action: { if let value = $0 { naturalHeight = value } }
                        .background(.background, ignoresSafeAreaEdges: [])
                        .overlay(alignment: .leading) { HStack(spacing: 0) { Divider() }.allowsHitTesting(false) }
                        .frame(maxHeight: fitsContent ? heightLimit : nil, alignment: .top)
                        .clipped()
                        .overlay(alignment: .topLeading) {
                            handle(.horizontal, dimension: horizontal, setting: widthSetting)
                                .offset(y: max(0, (height - 44) / 2))
                        }
                        .overlay(alignment: .top) {
                            if !beside {
                                handle(.vertical, dimension: vertical, setting: $overlayHeight)
                                    .offset(y: max(0, height - 44))
                            }
                        }
                        .zIndex(1)
                }
            }
            .clipped()
        }
        .environment(\.bollardRailInsets, isPresented ? EdgeInsets() : railInsets)
        .padding(isPresented ? railInsets : EdgeInsets())
    }

    private func handle(_ axis: Axis, dimension: InspectorDimension, setting: Binding<Double>) -> some View {
        let horizontal = axis == .horizontal
        let delta = horizontal ? $widthDrag : $heightDrag
        let sign: CGFloat = horizontal && direction == .leftToRight ? -1 : 1
        let translation: (CGSize) -> CGFloat = { sign * (horizontal ? $0.width : $0.height) }
        let save: (CGFloat) -> Void = { offset in setting.wrappedValue = dimension.fraction(after: offset) }
        return Capsule().fill(.secondary)
            .frame(width: horizontal ? 4 : 28, height: horizontal ? 28 : 4)
            .frame(width: horizontal ? 22 : 44, height: 44)
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
                .updating(delta) { value, draft, _ in draft = translation(value.translation) }
                .onEnded { save(translation($0.translation)) })
            .onTapGesture(count: 2) { setting.wrappedValue = 0 }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(horizontal ? Text("Information pane width") : Text("Information pane height"))
            .accessibilityValue(Text(dimension.fraction(after: 0), format: .percent.precision(.fractionLength(0))))
            .accessibilityAdjustableAction { adjustment in
                switch adjustment {
                case .increment: save(24)
                case .decrement: save(-24)
                @unknown default: break
                }
            }
            .accessibilityAction(named: Text("Reset to automatic size")) { setting.wrappedValue = 0 }
            .accessibilityIdentifier(horizontal ? "bollard.info.resizeWidth" : "bollard.info.resizeHeight")
    }
}

/// Drawing is edge-to-edge. A covered composer, scroll view or toolbar must
/// leave its part of the overlay to the inspector's own controls.
private struct InspectorChatHitArea: Shape {
    let covered: CGSize
    let direction: LayoutDirection

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        if covered != .zero {
            path.addRect(CGRect(x: direction == .leftToRight ? rect.maxX - covered.width : rect.minX,
                                y: rect.minY, width: covered.width, height: covered.height))
        }
        return path
    }
}

/// Only the completed drag is stored. A fraction adapts when the accordion rotates or splits.
struct InspectorDimension {
    let extent: CGFloat
    let minimum: CGFloat
    let maximum: CGFloat
    let automatic: CGFloat
    let fraction: Double

    func length(drag: CGFloat?) -> CGFloat {
        let upper = min(maximum, extent)
        let base = fraction > 0 ? min(upper, max(minimum, fraction * extent)) : min(automatic, upper)
        guard let drag else { return base }
        return min(upper, max(minimum, base + drag))
    }

    func fraction(after drag: CGFloat) -> Double {
        extent > 0 ? length(drag: drag) / extent : 0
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
    @Entry var foldedReadingScale: CGFloat = 1
    @Entry var bollardInfoDetailFont: Font = .caption
    @Entry var bollardCompactInfo = false
}

/// Apply to readings and their Settings preview. Toolbar buttons keep their system sizing.
public struct BollardInfoTypography: ViewModifier {
    private let pointOffset: Int
    @AppStorage(BollardInfoTextSize.key) private var basePoints = BollardInfoTextSize.defaultPoints
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1
    @Environment(\.foldedReadingScale) private var foldedScale

    public init(pointOffset: Int = 0) { self.pointOffset = pointOffset }

    public func body(content: Content) -> some View {
        let points = CGFloat(BollardInfoTextSize.clamped(basePoints + pointOffset))
        let scale = textScale * foldedScale
        content
            .font(.system(size: points * scale))
            .environment(\.bollardInfoDetailFont, .system(size: max(8, points - 1) * scale))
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
                Button(action: close) {
                    Image(systemName: "xmark").frame(width: 44, height: 44).contentShape(Rectangle())
                }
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
